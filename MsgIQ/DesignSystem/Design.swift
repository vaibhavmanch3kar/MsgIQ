import SwiftUI
import MsgIQCore

/// MsgIQ's own look: an ink-blue and mint palette with one warm accent for
/// warnings, glass cards on iOS 26 and soft materials before it.
enum Theme {
    static let accent = Color(red: 0.24, green: 0.36, blue: 0.96)
    static let mint = Color(red: 0.10, green: 0.72, blue: 0.62)
    static let amber = Color(red: 0.96, green: 0.62, blue: 0.10)
    static let danger = Color(red: 0.88, green: 0.22, blue: 0.26)
    static let violet = Color(red: 0.55, green: 0.36, blue: 0.94)

    static var brand: LinearGradient {
        LinearGradient(colors: [accent, mint], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func color(for category: MessageCategory) -> Color {
        switch category {
        case .personal: return accent
        case .transaction: return mint
        case .promotion: return violet
        case .otp: return amber
        }
    }

    static func symbol(for category: MessageCategory) -> String {
        switch category {
        case .personal: return "person.2.fill"
        case .transaction: return "indianrupeesign.circle.fill"
        case .promotion: return "tag.fill"
        case .otp: return "key.fill"
        }
    }

    static func title(for category: MessageCategory) -> String {
        switch category {
        case .personal: return L("Personal")
        case .transaction: return L("Transactions")
        case .promotion: return L("Promotions")
        case .otp: return L("OTP")
        }
    }

    static func color(for risk: Int) -> Color {
        switch risk {
        case 3: return danger
        case 2: return amber
        default: return .secondary
        }
    }

    static func color(for expense: ExpenseCategory) -> Color {
        let palette: [Color] = [accent, mint, violet, amber, .pink, .teal, .orange, .indigo, .brown, .cyan, .green, .purple, .red, .blue, .gray, .mint, .secondary]
        let index = ExpenseCategory.allCases.firstIndex(of: expense) ?? 0
        return palette[index % palette.count]
    }
}

extension View {
    /// A card that is Liquid Glass on iOS 26 and a soft material on iOS 18.
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 20) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            self.background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }

    /// A plain filled card for content that must stay easy to read.
    func solidCard(cornerRadius: CGFloat = 18) -> some View {
        self.background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(.white)
            .background(Theme.brand, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(Theme.accent)
            .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The round badge beside a conversation: initials for people, a symbol for businesses.
struct Avatar: View {
    let title: String
    let senderKey: String
    let category: MessageCategory
    var size: CGFloat = 44

    private var isBusiness: Bool { !senderKey.hasPrefix("tel:") && category != .personal }

    private var initials: String {
        let words = title.split(separator: " ").prefix(2)
        let letters = words.compactMap { $0.first }.filter { $0.isLetter }
        return letters.isEmpty ? "#" : String(letters).uppercased()
    }

    private var tint: Color {
        let palette: [Color] = [Theme.accent, Theme.mint, Theme.violet, Theme.amber, .pink, .teal, .indigo, .orange]
        var hash = 0
        for scalar in senderKey.unicodeScalars { hash = (hash &* 31 &+ Int(scalar.value)) & 0xFFFF }
        return palette[hash % palette.count]
    }

    var body: some View {
        ZStack {
            Circle().fill(tint.opacity(0.18))
            if isBusiness {
                Image(systemName: Theme.symbol(for: category)).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(tint)
            } else {
                Text(initials).font(.system(size: size * 0.36, weight: .semibold, design: .rounded)).foregroundStyle(tint)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct RiskBadge: View {
    let risk: Int
    var body: some View {
        if risk >= 2 {
            Label(risk == 3 ? "High risk" : "Be careful", systemImage: "exclamationmark.shield.fill")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .foregroundStyle(.white)
                .background(Theme.color(for: risk), in: Capsule())
                .accessibilityLabel(risk == 3 ? "High scam risk" : "Possible scam")
        }
    }
}

/// An original empty-state picture drawn from layered shapes and symbols.
struct EmptyState: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(Theme.accent.opacity(0.08)).frame(width: 150, height: 150)
                Circle().fill(Theme.mint.opacity(0.12)).frame(width: 96, height: 96).offset(x: 34, y: -26)
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.brand).frame(width: 84, height: 84).rotationEffect(.degrees(-8))
                Image(systemName: symbol).font(.system(size: 38, weight: .semibold)).foregroundStyle(.white)
            }
            .accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold)).multilineTextAlignment(.center)
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(PrimaryButtonStyle()).frame(maxWidth: 280).padding(.top, 4)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}

struct Chip: View {
    let title: String
    var symbol: String?
    var count: Int = 0
    let selected: Bool
    var tint: Color = Theme.accent

    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.caption) }
            Text(title).font(.subheadline.weight(.semibold))
            if count > 0 {
                Text(count > 99 ? "99+" : "\(count)")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(selected ? Color.white.opacity(0.28) : tint.opacity(0.18), in: Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .background(selected ? AnyShapeStyle(tint) : AnyShapeStyle(Color(.secondarySystemFill)), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count > 0 ? "\(title), \(count) unread" : title)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.headline).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
    }
}

/// A small message that slides up from the bottom for a couple of seconds.
struct ToastView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .glassCard(cornerRadius: 22)
            .padding(.bottom, 70)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityAddTraits(.isStaticText)
    }
}

/// The MsgIQ mark: a speech bubble with a spark, drawn in code.
struct BrandMark: View {
    var size: CGFloat = 96
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous).fill(Theme.brand)
            Image(systemName: "bubble.left.fill").font(.system(size: size * 0.5)).foregroundStyle(.white)
            Image(systemName: "sparkle").font(.system(size: size * 0.22, weight: .bold)).foregroundStyle(Theme.accent).offset(y: -size * 0.03)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("MsgIQ")
    }
}

func openDestination(_ url: String) {
    guard let target = URL(string: url) else { return }
    UIApplication.shared.open(target)
}
