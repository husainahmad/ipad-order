import SwiftUI
import UIKit

enum PosWindowMetrics {
    /// Bounds of the active app window, which is smaller than the screen in Split View / Slide Over.
    static var bounds: CGRect {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
        return (windows.first(where: \.isKeyWindow) ?? windows.first)?.bounds ?? UIScreen.main.bounds
    }
}

enum PosTopBarButtonRole {
    case normal
    case highlighted
    case destructive
}

struct PosTopBarButton: View {
    let title: String?
    let icon: String
    var role: PosTopBarButtonRole = .normal
    var accessibilityLabel: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(PosTypography.captionBold)
                if let title {
                    Text(LocalizedStringKey(title))
                        .font(PosTypography.topBarButton)
                        .lineLimit(1)
                }
            }
            .foregroundColor(foreground)
            .padding(.horizontal, title == nil ? 0 : 12)
            .frame(width: title == nil ? 36 : nil, height: 36)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(LocalizedStringKey(accessibilityLabel ?? title ?? icon)))
    }

    private var foreground: Color {
        switch role {
        case .normal: return .white
        case .highlighted: return .posPrimary
        case .destructive: return .white
        }
    }

    private var background: Color {
        switch role {
        case .normal: return Color.white.opacity(0.16)
        case .highlighted: return .white
        case .destructive: return Color.posStatusVoid.opacity(0.75)
        }
    }
}

/// Shared top app bar for both QUICK_ORDER and TABLE_ORDER flows.
struct PosTopBar<Trailing: View>: View {
    let icon: String?
    let title: String
    let subtitle: String?
    let onLeadingTap: (() -> Void)?
    let trailing: Trailing

    init(icon: String? = nil,
         title: String,
         subtitle: String? = nil,
         onLeadingTap: (() -> Void)? = nil,
         @ViewBuilder trailing: () -> Trailing) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle
        self.onLeadingTap = onLeadingTap
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(PosTypography.topBarTitle)
                    .foregroundColor(.white)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(PosTypography.topBarSubtitle)
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .background(Color.posPrimaryGradient)
    }

    @ViewBuilder
    private var leading: some View {
        if let onLeadingTap {
            Button(action: onLeadingTap) {
                Image(systemName: icon ?? "chevron.left")
                    .font(PosTypography.cardTitleBold)
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(LocalizedStringKey("Back")))
        } else if let icon {
            Image(systemName: icon)
                .font(PosTypography.sectionTitle)
                .foregroundColor(.white)
                .frame(width: 28, height: 36)
                .accessibilityHidden(true)
        }
    }
}

extension PosTopBar where Trailing == EmptyView {
    init(icon: String? = nil,
         title: String,
         subtitle: String? = nil,
         onLeadingTap: (() -> Void)? = nil) {
        self.init(icon: icon, title: title, subtitle: subtitle, onLeadingTap: onLeadingTap) {
            EmptyView()
        }
    }
}

struct PosErrorBanner: View {
    let message: String
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.posStatusVoid)
            Text(message)
                .font(PosTypography.captionMedium)
                .foregroundColor(.posStatusVoid)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onDismiss {
                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(PosTypography.microBold)
                        .foregroundColor(.posStatusVoid)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(LocalizedStringKey("Dismiss")))
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(Color.posStatusVoid.opacity(0.08))
    }
}

struct PosEmptyState: View {
    let icon: String
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundColor(.posTextSecondary.opacity(0.6))
            Text(LocalizedStringKey(title))
                .font(PosTypography.cardTitle)
                .foregroundColor(.posTextPrimary)
                .multilineTextAlignment(.center)
            if let message, !message.isEmpty {
                Text(LocalizedStringKey(message))
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
    }
}

struct PosLoadingState: View {
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .scaleEffect(1.2)
                .tint(.posAccent)
            Text(LocalizedStringKey("Loading..."))
                .font(PosTypography.caption)
                .foregroundColor(.posTextSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
