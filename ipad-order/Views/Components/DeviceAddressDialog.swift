import SwiftUI

struct DeviceAddressDialog: View {
    @Binding var isPresented: Bool
    @Environment(\.dependencies) private var dependencies

    @State private var draft = ""
    @State private var status = ""
    @State private var statusIsError = false

    var body: some View {
        ZStack {
            if isPresented {
                Color.black.opacity(0.42)
                    .ignoresSafeArea()
                    .onTapGesture { isPresented = false }

                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Device Address")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.posTextPrimary)
                        Text("Unique address used to identify this iPad")
                            .font(.system(size: 13))
                            .foregroundColor(.posTextSecondary)
                    }

                    VStack(alignment: .leading, spacing: 10) {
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
                        .frame(height: 50)
                        .background(Color.posBgLight)
                        .cornerRadius(10)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(Color.posDivider, lineWidth: 1)
                        )

                        Text("Stored only on this iPad.")
                            .font(.system(size: 12))
                            .foregroundColor(.posTextSecondary)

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
            draft = dependencies.deviceAddressStore.address
        }
        .onChange(of: isPresented) { presented in
            if presented {
                draft = dependencies.deviceAddressStore.address
                status = ""
                statusIsError = false
            }
        }
    }

    private func save() {
        let address = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !address.isEmpty else {
            status = L10n.t("Enter a device address")
            statusIsError = true
            return
        }

        draft = address
        dependencies.deviceAddressStore.save(address: address)
        isPresented = false
    }
}

#Preview {
    DeviceAddressDialog(isPresented: .constant(true))
}
