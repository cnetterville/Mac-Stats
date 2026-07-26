//
//  LiquidGlassSupport.swift
//  Mac Stats
//
//  Backs the app's card/toolbar/button theme with Apple's real Liquid Glass
//  APIs (macOS 26+ / Xcode 26 SDK). Every call site elsewhere in the app
//  (EnhancedCardView, GlassButton, .liquidGlass(), etc.) is unchanged — this
//  file is the single place that controls how "glass" actually renders, so
//  updating it here makes the whole app compliant at once.
//
//  Layering rule (this is what makes it *correct*, not just re-skinned):
//  Apple's guidance is explicit that glass must not sample other glass —
//  nesting one .glassEffect() view inside another causes rendering
//  artifacts and doubles the offscreen render cost. So:
//   - Window backgrounds are NOT glass — plain system materials only.
//   - Toolbars/header strips ARE glass (one layer, floating above content).
//   - Cards ARE glass, and every screen wraps its group of cards in a single
//     GlassEffectContainer so multiple cards share one backdrop pass
//     instead of each paying for their own (see TabbedStatsView.swift,
//     CardBasedStatsView.swift, Mac_StatsApp.swift for the container sites).
//   - Small accents nested *inside* a card (icon badges, progress tracks)
//     use plain Material/Color, never another .glassEffect(), to avoid
//     glass-on-glass nesting.
//

import SwiftUI

// MARK: - Material palette (kept for source compatibility across the app)

enum LiquidGlassMaterial {
    case ultraThin, thin, regular, thick, ultraThick
    case sidebar, menu, popover, headerView, sheet

    /// Tint strength used when a material is rendered as real Liquid Glass.
    var glassTintOpacity: Double {
        switch self {
        case .ultraThin: return 0.05
        case .thin: return 0.08
        case .regular: return 0.12
        case .thick: return 0.18
        case .ultraThick: return 0.24
        case .sidebar, .headerView: return 0.10
        case .menu, .popover, .sheet: return 0.14
        }
    }

    /// Flat (non-glass) material, used only for small accents nested inside
    /// something that's already glass, where a second glass layer would be
    /// both visually wrong and technically unsupported.
    var flatMaterial: Material {
        switch self {
        case .ultraThin: return .ultraThinMaterial
        case .thin: return .thinMaterial
        case .regular: return .regularMaterial
        case .thick: return .thickMaterial
        case .ultraThick: return .ultraThickMaterial
        case .sidebar, .menu, .popover, .headerView, .sheet: return .regularMaterial
        }
    }
}

// MARK: - Card glass modifier

struct LiquidGlassModifier: ViewModifier {
    let material: LiquidGlassMaterial
    let cornerRadius: CGFloat
    let shadowRadius: CGFloat
    let shadowOpacity: Double
    let borderWidth: CGFloat
    let borderOpacity: Double
    let interactive: Bool

    init(
        material: LiquidGlassMaterial = .regular,
        cornerRadius: CGFloat = 12,
        shadowRadius: CGFloat = 10,
        shadowOpacity: Double = 0.1,
        borderWidth: CGFloat = 0.5,
        borderOpacity: Double = 0.2,
        interactive: Bool = false
    ) {
        self.material = material
        self.cornerRadius = cornerRadius
        self.shadowRadius = shadowRadius
        self.shadowOpacity = shadowOpacity
        self.borderWidth = borderWidth
        self.borderOpacity = borderOpacity
        self.interactive = interactive
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        var glass = Glass.regular.tint(Color.primary.opacity(material.glassTintOpacity))
        if interactive { glass = glass.interactive() }

        return content
            .glassEffect(glass, in: shape)
            .clipShape(shape)
            .overlay(shape.stroke(Color.primary.opacity(borderOpacity), lineWidth: borderWidth))
            .shadow(color: .black.opacity(shadowOpacity), radius: shadowRadius, x: 0, y: shadowRadius / 3)
    }
}

// MARK: - A concrete glass background View (used where a plain `.background(...)`
// needs a real View, e.g. the menu bar dropdown's header strip).

struct LiquidGlassBackground: View {
    let material: LiquidGlassMaterial
    let cornerRadius: CGFloat
    let borderWidth: CGFloat
    let borderOpacity: Double

    init(
        material: LiquidGlassMaterial = .regular,
        cornerRadius: CGFloat = 12,
        borderWidth: CGFloat = 0.5,
        borderOpacity: Double = 0.2
    ) {
        self.material = material
        self.cornerRadius = cornerRadius
        self.borderWidth = borderWidth
        self.borderOpacity = borderOpacity
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        Color.clear
            .glassEffect(.regular.tint(Color.primary.opacity(material.glassTintOpacity)), in: shape)
            .overlay(shape.stroke(Color.primary.opacity(borderOpacity), lineWidth: borderWidth))
    }
}

// MARK: - View Extensions

extension View {
    /// Apply real Liquid Glass card styling.
    func liquidGlass(
        material: LiquidGlassMaterial = .regular,
        cornerRadius: CGFloat = 12,
        shadowRadius: CGFloat = 10,
        shadowOpacity: Double = 0.1,
        borderWidth: CGFloat = 0.5,
        borderOpacity: Double = 0.2
    ) -> some View {
        modifier(LiquidGlassModifier(
            material: material,
            cornerRadius: cornerRadius,
            shadowRadius: shadowRadius,
            shadowOpacity: shadowOpacity,
            borderWidth: borderWidth,
            borderOpacity: borderOpacity
        ))
    }

    /// Standard (non-glass) window background. Liquid Glass is reserved for
    /// floating chrome and content cards that sit above this layer —
    /// stacking a full glass backdrop *behind* glass cards is exactly the
    /// "glass sampling glass" case Apple's docs warn against, so the window
    /// itself deliberately stays a plain system material.
    func liquidGlassWindow(material: LiquidGlassMaterial = .sidebar) -> some View {
        background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
    }

    /// Real Liquid Glass provides its own adaptive contrast/vibrancy, so this
    /// is now a no-op — kept only so existing call sites don't need editing.
    func glassTextVibrancy() -> some View {
        self
    }

    /// A toolbar-style glass strip (header bars, tab strips) — a legitimate
    /// place for glass since it's floating chrome, not a content region.
    func glassToolbar(material: LiquidGlassMaterial = .headerView) -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 12)
            .glassEffect(.regular.tint(Color.primary.opacity(material.glassTintOpacity)), in: Rectangle())
    }
}

// MARK: - Enhanced Card View with real Liquid Glass

struct EnhancedCardView<Content: View>: View {
    let content: () -> Content
    let material: LiquidGlassMaterial
    let padding: CGFloat
    let cornerRadius: CGFloat
    let enableHoverEffect: Bool

    @State private var isHovered = false

    init(
        material: LiquidGlassMaterial = LiquidGlassTheme.cardMaterial,
        padding: CGFloat = 16,
        cornerRadius: CGFloat = LiquidGlassTheme.cardCornerRadius,
        enableHoverEffect: Bool = true,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.content = content
        self.material = material
        self.padding = padding
        self.cornerRadius = cornerRadius
        self.enableHoverEffect = enableHoverEffect
    }

    var body: some View {
        content()
            .padding(padding)
            .modifier(LiquidGlassModifier(
                material: material,
                cornerRadius: cornerRadius,
                shadowRadius: isHovered ? LiquidGlassTheme.shadowRadius * 1.5 : LiquidGlassTheme.shadowRadius,
                shadowOpacity: isHovered ? LiquidGlassTheme.shadowOpacity * 1.5 : LiquidGlassTheme.shadowOpacity,
                interactive: enableHoverEffect
            ))
            .scaleEffect(isHovered && enableHoverEffect ? 1.02 : 1.0)
            .animation(.easeInOut(duration: 0.2), value: isHovered)
            .onHover { hovering in
                if enableHoverEffect {
                    isHovered = hovering
                }
            }
    }
}

// MARK: - Enhanced Card Header

struct EnhancedCardHeaderView: View {
    let title: String
    let icon: String
    let color: Color
    let showBadge: Bool
    let badgeText: String

    init(
        title: String,
        icon: String,
        color: Color,
        showBadge: Bool = false,
        badgeText: String = ""
    ) {
        self.title = title
        self.icon = icon
        self.color = color
        self.showBadge = showBadge
        self.badgeText = badgeText
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.title2)

            Text(title)
                .font(.headline)
                .fontWeight(.semibold)
                .foregroundColor(.primary)

            if showBadge && !badgeText.isEmpty {
                Text(badgeText)
                    .font(.caption)
                    .fontWeight(.medium)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    // Flat fill, not glass: this badge sits inside a card
                    // that's already a glass layer, and glass can't sample
                    // glass, so a nested .glassEffect() here isn't valid.
                    .background(color.opacity(0.2), in: Capsule())
                    .foregroundColor(color)
            }

            Spacer()
        }
    }
}

// MARK: - Compact Stats Card

struct EnhancedCompactStatsCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    let subtitle: String

    init(
        title: String,
        value: String,
        icon: String,
        color: Color,
        subtitle: String = ""
    ) {
        self.title = title
        self.value = value
        self.icon = icon
        self.color = color
        self.subtitle = subtitle
    }

    var body: some View {
        EnhancedCardView(
            material: .thin,
            padding: 12,
            cornerRadius: 10
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .foregroundColor(color)
                        .font(.title3)

                    Spacer()

                    Text(title)
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(value)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }
}

// MARK: - Glass Info Row

struct GlassInfoRowView: View {
    let label: String
    let value: String
    let valueColor: Color
    let showSeparator: Bool

    init(
        label: String,
        value: String,
        valueColor: Color = .primary,
        showSeparator: Bool = false
    ) {
        self.label = label
        self.value = value
        self.valueColor = valueColor
        self.showSeparator = showSeparator
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(label)
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Spacer()

                Text(value)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundColor(valueColor)
            }

            if showSeparator {
                Divider()
                    .opacity(0.5)
            }
        }
    }
}

// MARK: - Glass Progress View
// Intentionally a plain gradient track/fill, not glass: a thin progress bar
// nested inside a glass card is a decorative accent, and per Apple's
// guidance glass should be reserved for chrome/content containers, not
// applied to every small element inside them.

struct GlassProgressView: View {
    let value: Double
    let total: Double
    let color: Color
    let height: CGFloat
    let showPercentage: Bool

    init(
        value: Double,
        total: Double,
        color: Color = .blue,
        height: CGFloat = 8,
        showPercentage: Bool = false
    ) {
        self.value = value
        self.total = total
        self.color = color
        self.height = height
        self.showPercentage = showPercentage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showPercentage {
                HStack {
                    Spacer()
                    Text("\(Int((value / total) * 100))%")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(color)
                }
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: height / 2)
                        .fill(Color.secondary.opacity(0.2))
                        .frame(height: height)

                    RoundedRectangle(cornerRadius: height / 2)
                        .fill(
                            LinearGradient(
                                gradient: Gradient(colors: [
                                    color.opacity(0.8),
                                    color
                                ]),
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, min(geometry.size.width * (value / total), geometry.size.width)), height: height)
                        .shadow(color: color.opacity(0.3), radius: 2, x: 0, y: 1)
                }
            }
            .frame(height: height)
        }
    }
}

// MARK: - Glass Sparkline View

struct GlassSparklineView: View {
    let data: [Double]
    let lineColor: Color
    let lineWidth: CGFloat
    let fillGradient: Bool

    init(
        data: [Double],
        lineColor: Color = .blue,
        lineWidth: CGFloat = 2,
        fillGradient: Bool = true
    ) {
        self.data = data
        self.lineColor = lineColor
        self.lineWidth = lineWidth
        self.fillGradient = fillGradient
    }

    var body: some View {
        GeometryReader { geometry in
            if !data.isEmpty && data.count > 1 {
                let maxValue = data.max() ?? 1
                let minValue = data.min() ?? 0
                let range = maxValue - minValue
                let adjustedRange = range > 0 ? range : 1

                Path { path in
                    for (index, value) in data.enumerated() {
                        let x = CGFloat(index) / CGFloat(data.count - 1) * geometry.size.width
                        let normalizedValue = range > 0 ? (value - minValue) / adjustedRange : 0.5
                        let y = geometry.size.height - (normalizedValue * geometry.size.height)

                        if index == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(lineColor, lineWidth: lineWidth)
                .shadow(color: lineColor.opacity(0.3), radius: 1, x: 0, y: 1)

                if fillGradient {
                    Path { path in
                        for (index, value) in data.enumerated() {
                            let x = CGFloat(index) / CGFloat(data.count - 1) * geometry.size.width
                            let normalizedValue = range > 0 ? (value - minValue) / adjustedRange : 0.5
                            let y = geometry.size.height - (normalizedValue * geometry.size.height)

                            if index == 0 {
                                path.move(to: CGPoint(x: x, y: geometry.size.height))
                                path.addLine(to: CGPoint(x: x, y: y))
                            } else {
                                path.addLine(to: CGPoint(x: x, y: y))
                            }
                        }
                        path.addLine(to: CGPoint(x: geometry.size.width, y: geometry.size.height))
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            gradient: Gradient(colors: [
                                lineColor.opacity(0.3),
                                lineColor.opacity(0.1),
                                Color.clear
                            ]),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            }
        }
    }
}

// MARK: - Glass-Enhanced Button
// Backed by the real .glass button style: native interactive shimmer/scale/
// bounce feedback on tap, correct concentric shape, no hand-rolled animation.

struct GlassButton<Label: View>: View {
    let action: () -> Void
    let label: () -> Label
    let material: LiquidGlassMaterial
    let isDestructive: Bool

    init(
        action: @escaping () -> Void,
        material: LiquidGlassMaterial = .thin,
        isDestructive: Bool = false,
        @ViewBuilder label: @escaping () -> Label
    ) {
        self.action = action
        self.label = label
        self.material = material
        self.isDestructive = isDestructive
    }

    var body: some View {
        Button(action: action) {
            label()
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
        }
        .buttonStyle(.glass)
        .tint(isDestructive ? .red : nil)
    }
}

// MARK: - Glass Toggle
// Toggle is a standard control and already renders with correct macOS 26
// chrome on its own — no extra glass background needed (and wrapping every
// toggle row in its own glass layer would badly over-use glass on a
// preferences screen with many rows).

struct GlassToggle: View {
    @Binding var isOn: Bool
    let title: String
    let material: LiquidGlassMaterial

    init(_ title: String, isOn: Binding<Bool>, material: LiquidGlassMaterial = .thin) {
        self.title = title
        self._isOn = isOn
        self.material = material
    }

    var body: some View {
        Toggle(title, isOn: $isOn)
            .toggleStyle(.switch)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
    }
}

// MARK: - Glass Theme Configuration

struct LiquidGlassTheme {
    static let cardMaterial: LiquidGlassMaterial = .thin
    static let headerMaterial: LiquidGlassMaterial = .headerView
    static let sidebarMaterial: LiquidGlassMaterial = .sidebar
    static let windowMaterial: LiquidGlassMaterial = .sidebar

    static let defaultCornerRadius: CGFloat = 12
    static let cardCornerRadius: CGFloat = 12
    static let buttonCornerRadius: CGFloat = 8

    static let shadowRadius: CGFloat = 12
    static let shadowOpacity: Double = 0.15
}
