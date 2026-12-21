import SwiftUI
import AppKit

/// Warm, paper-like palette with a terracotta accent, in the spirit of Claude's interface.
enum Theme {
    static let accent = Color(hex: 0xD97757)
    static let accentPressed = Color(hex: 0xC6613F)
    static let accentSoft = dyn(light: 0xF6E3DA, dark: 0x4A3128)

    static let background = dyn(light: 0xFAF9F5, dark: 0x262624)
    static let sidebar = dyn(light: 0xF0EEE6, dark: 0x1F1E1D)
    static let card = dyn(light: 0xFFFFFF, dark: 0x30302E)
    static let cardHover = dyn(light: 0xF5F3EC, dark: 0x383835)
    static let border = dyn(light: 0xE3DFD3, dark: 0x45443F)
    static let text = dyn(light: 0x1F1E1D, dark: 0xF0EEE6)
    static let secondary = dyn(light: 0x6E6B62, dark: 0xA6A398)
    static let tertiary = dyn(light: 0x9C988C, dark: 0x77746B)
    static let success = dyn(light: 0x4F7A4A, dark: 0x8DBB85)
    static let danger = dyn(light: 0xB5442E, dark: 0xE58A73)
    static let track = dyn(light: 0xEAE6DB, dark: 0x3C3B37)

    static func title(_ size: CGFloat = 22) -> Font { .system(size: size, weight: .semibold, design: .serif) }
    static let section = Font.system(size: 11, weight: .semibold)

    private static func dyn(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { app in
            app.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(hex: dark) : NSColor(hex: light)
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
}

// MARK: - Buttons

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(configuration.isPressed ? Theme.accentPressed : Theme.accent))
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(configuration.isPressed ? Theme.cardHover : Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.border))
            .opacity(enabled ? 1 : 0.45)
            .contentShape(Rectangle())
    }
}

// MARK: - Building blocks

struct Card<Content: View>: View {
    let title: String
    var icon: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 11, weight: .semibold)) }
                Text(title.uppercased()).font(Theme.section).tracking(0.6)
            }
            .foregroundStyle(Theme.secondary)
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.border))
    }
}

/// Segmented control drawn in the app's palette.
struct Segmented<T: Hashable>: View {
    let options: [T]
    @Binding var selection: T
    let label: (T) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { o in
                let on = o == selection
                Text(label(o))
                    .font(.system(size: 12, weight: on ? .semibold : .regular))
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(on ? Theme.text : Theme.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(on ? Theme.card : .clear)
                        .shadow(color: .black.opacity(on ? 0.08 : 0), radius: 1, y: 1))
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { selection = o } }
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.track))
    }
}

/// Selectable row with a radio indicator.
struct OptionRow: View {
    let title: String
    var subtitle: String?
    var badge: String?
    var trailing: String?
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().strokeBorder(selected ? Theme.accent : Theme.tertiary, lineWidth: 1.5)
                    if selected { Circle().fill(Theme.accent).padding(4) }
                }
                .frame(width: 16, height: 16)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                        if let badge {
                            Text(badge).font(.system(size: 9.5, weight: .bold))
                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                .foregroundStyle(Theme.accent)
                                .background(Capsule().fill(Theme.accentSoft))
                        }
                    }
                    if let subtitle {
                        Text(subtitle).font(.system(size: 11.5)).foregroundStyle(Theme.secondary)
                    }
                }
                Spacer(minLength: 4)
                if let trailing {
                    Text(trailing).font(.system(size: 11).monospacedDigit()).foregroundStyle(Theme.tertiary)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(selected ? Theme.accentSoft.opacity(0.55) : (hover ? Theme.cardHover : .clear)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(selected ? Theme.accent.opacity(0.6) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct LabeledSlider: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step: Int = 1
    var format: (Int) -> String = { "\($0)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 12.5)).foregroundStyle(Theme.text)
                Spacer()
                Text(format(value)).font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Theme.accent)
            }
            Slider(value: Binding(get: { Double(value) }, set: { value = Int($0.rounded()) }),
                   in: Double(range.lowerBound)...Double(range.upperBound), step: Double(step))
                .tint(Theme.accent)
                .controlSize(.small)
        }
    }
}

struct ThemedToggle: View {
    let title: String
    var subtitle: String?
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5)).foregroundStyle(Theme.text)
                if let subtitle { Text(subtitle).font(.system(size: 11)).foregroundStyle(Theme.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .tint(Theme.accent)
    }
}

/// Thin progress bar in the accent color.
struct Bar: View {
    let value: Double
    var height: CGFloat = 4
    var color: Color = Theme.accent

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule().fill(color).frame(width: max(height, g.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.2), value: value)
    }
}

/// The app icon when bundled (.app), the drawn mark otherwise (swift run).
struct AppMark: View {
    var size: CGFloat = 36
    private static let icon: NSImage? = Bundle.main.image(forResource: "AppIcon")
    var body: some View {
        if let icon = Self.icon {
            Image(nsImage: icon).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            LogoMark(size: size * 0.85).frame(width: size, height: size)
        }
    }
}

/// App mark: terracotta tile with sound bars.
struct LogoMark: View {
    var size: CGFloat = 34
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).fill(Theme.accent)
            HStack(alignment: .center, spacing: size * 0.07) {
                ForEach([0.30, 0.62, 0.95, 0.55, 0.78, 0.38], id: \.self) { h in
                    Capsule().fill(.white).frame(width: size * 0.075, height: size * 0.62 * h)
                }
            }
        }
        .frame(width: size, height: size)
    }
}
