import SwiftUI

struct SettlementSheet: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.dependencies) private var dependencies
    let settlement: Settlement
    @State private var printStatus: String?
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "banknote.fill").font(.system(size: 18)).foregroundColor(.posPrimary)
                Text("Settlement").font(PosTypography.screenTitle).foregroundColor(.posTextPrimary)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(PosTypography.labelBold).foregroundColor(.posTextSecondary)
                        .frame(width: 30, height: 30).background(Color.posBgLight).clipShape(Circle())
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain)
                .accessibilityLabel(Text(LocalizedStringKey("Close")))
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text").font(PosTypography.label).foregroundColor(.posPrimary)
                    Text("Preview").font(PosTypography.bodyBold).foregroundColor(.posPrimary)
                    Spacer()
                }.padding(12).background(Color.posAccentSoft)
                ScrollView {
                    Text(PrintUtils.buildSettlementDialogText(settlement))
                        .font(.system(size: 14, design: .monospaced)).foregroundColor(.posTextPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
                }
            }
            .background(Color.posSurface).clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.posDivider, lineWidth: 1))
            .frame(maxHeight: .infinity)
            if let s = printStatus { Text(s).font(PosTypography.label).foregroundColor(.posTextSecondary) }
            HStack(spacing: 8) {
                Button("Print") { printSettlement() }.buttonStyle(PosButtonStyle(filled: true))
                Button("Close") { dismiss() }.buttonStyle(PosButtonStyle(filled: false))
            }
        }
        .padding(16).background(Color.posBgLight).frame(minWidth: 560, minHeight: 440)
    }
    private func printSettlement() {
        printStatus = L10n.t("Printing...")
        dependencies.printer.print(PrintUtils.buildSettlementPrintText(settlement)) { result in
            DispatchQueue.main.async {
                switch result {
                case .success: printStatus = L10n.t("Print sent to printer")
                case .failure(let e): printStatus = L10n.t("Print failed: %@", e.localizedDescription)
                }
            }
        }
    }
}