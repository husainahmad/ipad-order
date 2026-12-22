import SwiftUI

struct DeviceAddressDialog: View {
    @Binding var isPresented: Bool
    @Environment(\.dependencies) private var dependencies

    @State private var draft = ""
    @State private var serverHost = ""
    @State private var serverPort = ""
    @State private var serverScheme = "http"
    @State private var status = ""
    @State private var statusIsError = false

    var body: some View {
        ZStack {
            if isPresented {
                Color.black.opacity(0.42)
                    .ignoresSafeArea()
                    .onTapGesture { isPresented = false }

                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Device & Server")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.posTextPrimary)
                        Text("Identify this iPad and choose the server it talks to")
                            .font(.system(size: 13))
                            .foregroundColor(.posTextSecondary)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Device Address")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.posTextPrimary)
                        HStack(spacing: 10) {
                            Image(systemName: "iphone")
                                .font(.system(size: 15))
                                .foregroundColor(.posPrimary)
                                .frame(width: 22)
                            TextField("Unique address / IMEI", text: $draft)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .onSubmit { save() }
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .background(Color.posBgLight)
                        .cornerRadius(10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.posDivider, lineWidth: 1)
                        )

                        Text("Stored only on this iPad.")
                            .font(.system(size: 12))
                            .foregroundColor(.posTextSecondary)
                    }

                    Divider()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Server")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.posTextPrimary)
                        HStack(spacing: 10) {
                            Image(systemName: "network")
                                .font(.system(size: 15))
                                .foregroundColor(.posPrimary)
                                .frame(width: 22)
                            TextField("Host (e.g. 127.0.0.2)", text: $serverHost)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .onSubmit { save() }
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .background(Color.posBgLight)
                        .cornerRadius(10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.posDivider, lineWidth: 1)
                        )

                        HStack(spacing: 10) {
                            Image(systemName: "number")
                                .font(.system(size: 15))
                                .foregroundColor(.posPrimary)
                                .frame(width: 22)
                            TextField("Port (default 443)", text: $serverPort)
                                .keyboardType(.numberPad)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .background(Color.posBgLight)
                        .cornerRadius(10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.posDivider, lineWidth: 1)
                        )

                        HStack(spacing: 10) {
                            Image(systemName: "square.stack.2down.fill")
                                .font(.system(size: 14))
                                .foregroundColor(.posTextSecondary)
                            Picker("Scheme", selection: $serverScheme) {
                                Text("HTTP").tag("http")
                                Text("HTTPS").tag("https")
                            }
                            .pickerStyle(.segmented)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 48)
                        .background(Color.posBgLight)
                        .cornerRadius(10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.posDivider, lineWidth: 1)
                        )
                    }

                    if !status.isEmpty {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: statusIsError
                                  ? "exclamationmark.triangle.fill"
                                  : "checkmark.circle.fill")
                            Text(status)
                                .font(.system(size: 13))
                        }
                        .foregroundColor(statusIsError ? .posStatusVoid : .posStatusPaid)
                    }

                    Button {
                        save()
                    } label: {
                        Text("Save")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(PosButtonStyle(filled: true))
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(20)
                .frame(width: min(460, UIScreen.main.bounds.width - 48))
                .background(Color.posSurface)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: Color.black.opacity(0.2), radius: 24, x: 0, y: 10)
                .dismissKeyboardOnTap()
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                .zIndex(10)
            }
        }
        .animation(.easeInOut(duration: 0.18), value: isPresented)
        .onAppear {
            loadFields()
        }
        .onChange(of: isPresented) { presented in
            if presented { loadFields() }
        }
    }

    private func loadFields() {
        draft = dependencies.deviceAddressStore.address
        serverHost = dependencies.appConfig.host
        serverPort = String(dependencies.appConfig.port)
        serverScheme = dependencies.appConfig.scheme
        status = ""
        statusIsError = false
    }

    private func save() {
        let address = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            status = L10n.t("Enter a device address")
            statusIsError = true
            return
        }

        let portText = serverPort.trimmingCharacters(in: .whitespacesAndNewlines)
        let port: Int
        if portText.isEmpty {
            port = serverScheme == "https" ? 443 : 8080
        } else if let parsed = Int(portText), (1...65535).contains(parsed) {
            port = parsed
        } else {
            status = L10n.t("Enter a valid port (1-65535)")
            statusIsError = true
            return
        }

        draft = address
        dependencies.deviceAddressStore.save(address: address)
        dependencies.appConfig.save(host: serverHost, port: port, scheme: serverScheme)
        isPresented = false
    }
}

#Preview {
    DeviceAddressDialog(isPresented: .constant(true))
}
