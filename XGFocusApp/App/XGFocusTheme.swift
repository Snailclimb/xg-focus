import AppKit
import SwiftUI

// MARK: - Dynamic color helper

extension Color {
    /// 适配浅色/深色的动态色。在 SwiftUI `preferredColorScheme` 与 AppKit
    /// `NSWindow/NSPopover.appearance` 的共同作用下，渲染时按当前外观选取对应值。
    static func dynamic(light: Color, dark: Color) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [
                .darkAqua,
                .vibrantDark,
                .accessibilityHighContrastDarkAqua,
                .accessibilityHighContrastVibrantDark
            ]) != nil
            return NSColor(isDark ? dark : light)
        })
    }
}

// MARK: - Font scale

@MainActor
enum AppFont {
    /// 由 `AppCoordinator` 在设置变化与启动时同步。所有字号经 `font(_:)` 乘以此系数。
    static var scale: CGFloat = 1.0

    /// 按当前缩放系数生成字体。小于 11pt 的小字施加 9pt 下限，避免紧凑档下糊掉。
    static func font(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let scaled = size < 11 ? max(9, size * scale) : size * scale
        return .system(size: scaled, weight: weight, design: design)
    }
}

// MARK: - Accent palette

@MainActor
enum AppPalette {
    /// 由 `AppCoordinator` 同步；`XGFocusTheme.teal/tomato` 读取此值。
    static var current: AccentPalette = .eyeCare

    /// 主强调色（眼休/休息/完成/进度）。
    static func teal(for palette: AccentPalette) -> Color {
        switch palette {
        case .eyeCare:
            return Color(red: 45 / 255, green: 181 / 255, blue: 172 / 255)
        case .ocean:
            return Color(red: 48 / 255, green: 128 / 255, blue: 235 / 255)
        case .forest:
            return Color(red: 88 / 255, green: 174 / 255, blue: 92 / 255)
        case .violet:
            return Color(red: 149 / 255, green: 97 / 255, blue: 226 / 255)
        }
    }

    /// 专注/番茄强调色，保持暖色，与 `teal` 形成冷暖对比。
    static func tomato(for palette: AccentPalette) -> Color {
        switch palette {
        case .eyeCare:
            return Color(red: 224 / 255, green: 90 / 255, blue: 58 / 255)
        case .ocean:
            return Color(red: 255 / 255, green: 120 / 255, blue: 73 / 255)
        case .forest:
            return Color(red: 214 / 255, green: 69 / 255, blue: 65 / 255)
        case .violet:
            return Color(red: 235 / 255, green: 68 / 255, blue: 128 / 255)
        }
    }
}

// MARK: - Density

struct DensityMetrics {
    let cornerRadius: CGFloat
    let contentPadding: CGFloat
    let sectionSpacing: CGFloat
}

@MainActor
enum AppDensityProfile {
    /// 由 `AppCoordinator` 同步；影响卡片圆角、内边距、区块间距等关键视觉密度。
    static var current: AppDensity = .standard

    static var metrics: DensityMetrics {
        switch current {
        case .compact:
            return DensityMetrics(cornerRadius: 8, contentPadding: 20, sectionSpacing: 16)
        case .standard:
            return DensityMetrics(cornerRadius: 10, contentPadding: 24, sectionSpacing: 20)
        case .comfortable:
            return DensityMetrics(cornerRadius: 12, contentPadding: 28, sectionSpacing: 24)
        }
    }
}

// MARK: - Appearance mode helpers

@MainActor
enum Appearance {
    /// SwiftUI 层外观。`.system` 显式解析当前系统外观（而非返回 nil），
    /// 这样系统切换时配合 KVO 重设能真正触发 SwiftUI 重算。
    static func resolvedColorScheme(_ mode: AppearanceMode) -> ColorScheme? {
        switch mode {
        case .system: return systemIsDark() ? .dark : .light
        case .light: return .light
        case .dark: return .dark
        }
    }

    /// 读取当前系统外观是否为深色。`.system` 模式据此显式解析为 light/dark，
    /// 避免依赖 `appearance = nil` 的隐式跟随（NSPopover / NSPanel 上不可靠）。
    static func systemIsDark() -> Bool {
        NSApp.effectiveAppearance.bestMatch(from: [
            .darkAqua,
            .vibrantDark,
            .accessibilityHighContrastDarkAqua,
            .accessibilityHighContrastVibrantDark
        ]) != nil
    }

    static func nsAppearance(_ mode: AppearanceMode) -> NSAppearance? {
        switch mode {
        case .system: return systemIsDark() ? NSAppearance(named: .darkAqua) : NSAppearance(named: .aqua)
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    /// 同步 NSWindow 的 appearance 与背景色，使标题栏等原生 chrome 与 SwiftUI 内容一致。
    static func apply(_ mode: AppearanceMode, toWindow window: NSWindow) {
        window.appearance = nsAppearance(mode)
        window.backgroundColor = backgroundColor(mode)
    }

    /// 同步 NSPopover 的 appearance，使箭头/边框与内容一致。
    static func apply(_ mode: AppearanceMode, toPopover popover: NSPopover) {
        popover.appearance = nsAppearance(mode)
    }

    static func backgroundColor(_ mode: AppearanceMode) -> NSColor {
        switch mode {
        case .system:
            return .windowBackgroundColor
        case .light:
            return NSColor(srgbRed: 246 / 255, green: 246 / 255, blue: 248 / 255, alpha: 1)
        case .dark:
            return NSColor(srgbRed: 28 / 255, green: 28 / 255, blue: 30 / 255, alpha: 1)
        }
    }
}

// MARK: - Theme colors

@MainActor
enum XGFocusTheme {
    /// 强调色随 `AppPalette.current` 变化；引用处无需改动。
    static var teal: Color { AppPalette.teal(for: AppPalette.current) }
    static var tomato: Color { AppPalette.tomato(for: AppPalette.current) }

    // Chart colors are deliberately brighter than the small labels drawn on a surface.
    static var tealInk: Color {
        switch AppPalette.current {
        case .eyeCare: .ink(0x086D66, 0x6DDCCE)
        case .ocean: .ink(0x1D589F, 0x85BBFF)
        case .forest: .ink(0x336A35, 0x96DA90)
        case .violet: .ink(0x7043A6, 0xCEACFF)
        }
    }

    static var tomatoInk: Color {
        switch AppPalette.current {
        case .eyeCare: .ink(0xC14223, 0xFF9C7F)
        case .ocean: .ink(0xA53F12, 0xFFAC7B)
        case .forest: .ink(0xB33235, 0xFF9498)
        case .violet: .ink(0xAB225F, 0xFF96C1)
        }
    }

    static let panelBackground = Color.ink(0xF8F9F7, 0x151A1B)
    static let settingsBackground = Color.ink(0xF3F5F3, 0x171B1D)
    static let cardBackground = Color.ink(0xFFFFFF, 0x212729)
    static let primaryText = Color.ink(0x1C2928, 0xF1F6F4)
    static let secondaryText = Color.ink(0x586664, 0xB1BFBD)
    static let border = Color.dynamic(light: Color.black.opacity(0.105), dark: Color.white.opacity(0.14))
    static let controlFill = Color.dynamic(light: Color.black.opacity(0.05), dark: Color.white.opacity(0.075))
    static let onAccent = Color.ink(0xFFFFFF, 0x13201E)
}

private extension Color {
    static func ink(_ light: Int, _ dark: Int) -> Color {
        func rgb(_ hex: Int) -> Color {
            Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
        }
        return .dynamic(light: rgb(light), dark: rgb(dark))
    }
}

// MARK: - Button styles

struct PrimaryPanelButtonStyle: ButtonStyle {
    let accent: Color
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        configuration.label
            .font(AppFont.font(13, weight: .semibold))
            .foregroundStyle(XGFocusTheme.onAccent)
            .padding(.vertical, 9)
            .background(accent)
            .overlay(Color.black.opacity(configuration.isPressed ? 0.16 : hovered ? 0.06 : 0))
            .clipShape(shape)
            .contentShape(.focusEffect, shape)
            .contentShape(shape)
            .onHover { hovered = $0 }
    }
}

struct SecondaryPanelButtonStyle: ButtonStyle {
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        configuration.label
            .font(AppFont.font(12, weight: .medium))
            .foregroundStyle(XGFocusTheme.primaryText)
            .padding(.vertical, 8)
            .padding(.horizontal, 10)
            .background(XGFocusTheme.cardBackground)
            .overlay(XGFocusTheme.primaryText.opacity(configuration.isPressed ? 0.11 : hovered ? 0.05 : 0))
            .clipShape(shape)
            .contentShape(.focusEffect, shape)
            .contentShape(shape)
            .overlay(shape.strokeBorder(XGFocusTheme.border, lineWidth: 0.75))
            .onHover { hovered = $0 }
    }
}

struct QuietButtonStyle: ButtonStyle {
    var tint: Color = .clear
    var rest: Double = 0.1
    @State private var hovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        configuration.label
            .background(tint.opacity(rest), in: shape)
            .background((rest == 0 ? tint : XGFocusTheme.primaryText).opacity(configuration.isPressed ? 0.16 : hovered ? 0.08 : 0), in: shape)
            .contentShape(shape)
            .contentShape(.focusEffect, shape)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
            .onHover { hovered = $0 }
    }
}

/// The arc represents elapsed time. Both the menu and full screen view use
/// the reducer's progress, with no secondary timer or animation clock.
struct TimerDial: View {
    let progress: Double
    var marker: Double? = nil
    let tint: Color
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let strong = contrast == .increased
        let scaleColor = XGFocusTheme.secondaryText
        let surface = XGFocusTheme.panelBackground
        let eye = XGFocusTheme.teal
        Canvas { context, size in
            let radius = min(size.width / 2 - 6, size.height / 1.62 - 6)
            let center = CGPoint(x: size.width / 2, y: radius + 6)
            func angle(_ fraction: Double) -> Angle { .degrees(142 + 256 * fraction) }
            func point(_ fraction: Double, inset: CGFloat = 0) -> CGPoint {
                let a = angle(fraction).radians
                let distance = radius - inset
                return CGPoint(x: center.x + cos(a) * distance, y: center.y + sin(a) * distance)
            }
            func arc(_ fraction: Double, color: Color) {
                var line = Path()
                line.addArc(center: center, radius: radius, startAngle: angle(0), endAngle: angle(fraction), clockwise: false)
                context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            }
            func bead(_ fraction: Double, color: Color, outline: Color) {
                let p = point(fraction)
                let dot = Path(ellipseIn: CGRect(x: p.x - 4.5, y: p.y - 4.5, width: 9, height: 9))
                context.fill(dot, with: .color(color))
                context.stroke(dot, with: .color(outline), lineWidth: 2)
            }
            arc(1, color: tint.opacity(strong ? 0.26 : 0.15))
            if progress > 0 { arc(progress, color: tint) }
            for index in 0...48 {
                let fraction = Double(index) / 48
                let major = index.isMultiple(of: 6)
                var tick = Path()
                tick.move(to: point(fraction, inset: 10))
                tick.addLine(to: point(fraction, inset: major ? 16 : 13))
                let color = fraction <= progress ? tint : scaleColor.opacity(major ? 0.56 : 0.33)
                context.stroke(tick, with: .color(color), style: StrokeStyle(lineWidth: major ? 1.6 : 1, lineCap: .round))
            }
            bead(progress, color: surface, outline: tint)
            if let marker { bead(marker, color: eye, outline: surface) }
        }
        .accessibilityHidden(true)
    }
}
