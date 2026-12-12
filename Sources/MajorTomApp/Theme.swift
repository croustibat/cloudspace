import MajorTomCore
import SwiftUI

/// CloudSpace's night-sky look: dark only, glass cards, big rounded numbers.
enum Sky {
    static let mint = Color(hex: 0x7CF2B4)
    static let cyan = Color(hex: 0x5CD6FF)
    static let amber = Color(hex: 0xFFB547)
    static let coral = Color(hex: 0xFF8A8A)
    static let violet = Color(hex: 0xC9B6FF)
    static let ink = Color(hex: 0x0B0F2E)
    static let text = Color(hex: 0xF4F5FF)
    /// Secondary text; keeps 4.5:1 or better on every part of the background.
    static let subtext = Color(hex: 0xAEB3E0)

    static func number(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// "0 bytes" rather than "0 B": nothing left reads as a result, not a unit.
    static func size(_ bytes: Int64) -> String { bytes <= 0 ? "0 bytes" : ByteFormat.string(bytes) }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

struct SkyBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x0A0E2A), Color(hex: 0x151848), Color(hex: 0x261D5C)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Sky.cyan.opacity(0.16), .clear], center: UnitPoint(x: 0.8, y: 0.05),
                           startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Color(hex: 0x9B7BFF).opacity(0.24), .clear], center: UnitPoint(x: 0.1, y: 0.97),
                           startRadius: 0, endRadius: 620)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// A frosted card on the sky.
    func glassCard(padding: CGFloat = 24, radius: CGFloat = 24) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.11)))
    }
}

/// The quiet full-width button cards end with.
struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Sky.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(.white.opacity(configuration.isPressed ? 0.16 : 0.10), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.16)))
    }
}

/// A gradient tile with a dark glyph, as in the sidebar.
struct GlyphTile: View {
    let systemImage: String
    let colors: [Color]
    var size: CGFloat = 30

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
            .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: size, height: size)
            .overlay(Image(systemName: systemImage).font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(Sky.ink))
            .accessibilityHidden(true)
    }
}

struct LegendRow: View {
    let color: Color
    let label: String
    let bytes: Int64

    var body: some View {
        HStack(spacing: 9) {
            Circle().fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(label).foregroundStyle(Sky.text.opacity(0.85)).lineLimit(1)
            Spacer(minLength: 8)
            Text(Sky.size(bytes)).fontWeight(.semibold).monospacedDigit()
        }
    }
}

/// The one bright call to action on a screen.
struct BrightButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(Sky.ink)
            .padding(.horizontal, 22)
            .padding(.vertical, 13)
            .background(LinearGradient(colors: [Sky.cyan, Sky.mint], startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.4)
    }
}

extension Tier {
    /// The tier's colour on the sky.
    var sky: Color {
        switch self {
        case .safe: Sky.mint
        case .costsTime: Sky.amber
        case .review: Sky.coral
        }
    }

    /// What happens after a clean, in a word or two.
    var fate: String {
        switch self {
        case .safe: "Safe"
        case .costsTime: "Rebuilds"
        case .review: "Check first"
        }
    }
}

/// A filter pill (categories on Clean, kinds on Move).
struct FilterChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.white.opacity(selected ? 0.16 : 0.05), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(selected ? 0.22 : 0.08)))
                .foregroundStyle(selected ? Sky.text : Sky.subtext)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
