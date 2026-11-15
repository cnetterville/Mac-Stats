//
//  LiquidGlassSupport.swift
//  Mac Stats
//
//  Card/toolbar/button styling for the main window, following Apple's Liquid
//  Glass guidance: glass is the control/navigation layer floating above
//  content, never the content itself.
//   - Window backgrounds, cards, rows and header strips are standard
//     materials (flat), not glass.
//   - Glass is used only for interactive controls: `.buttonStyle(.glass)`
//     buttons (GlassButton) and the selected-category pill.
//   - Glass is never nested inside other glass.
//

import SwiftUI

// MARK: - Material palette (kept for source compatibility across the app)

enum LiquidGlassMaterial {
    case ultraThin, thin, regular, thick, ultraThick
    case sidebar, menu, popover, headerView, sheet

    /// The standard material for this role.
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

// MARK: - Card surface modifier (flat material; content layer)

struct LiquidGlassModifier: ViewModifier {
    let material: LiquidGlassMaterial
    let cornerRadius: CGFloat
    let borderWidth: CGFloat
    let borderOpacity: Double

    init(
        material: LiquidGlassMaterial = .regular,
        cornerRadius: CGFloat = 12,
        borderWidth: CGFloat = 0.5,
        borderOpacity: Double = 0.06
    ) {
        self.material = material
        self.cornerRadius = cornerRadius
        self.borderWidth = borderWidth
        self.borderOpacity = borderOpacity
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(material.flatMaterial, in: shape)
            .overlay(shape.stroke(Color.primary.opacity(borderOpacity), lineWidth: borderWidth))
    }
}

// MARK: - View Extensions

extension View {
    /// Flat material surface for cards and rows (content layer, not glass).
    func liquidGlass(
        material: LiquidGlassMaterial = .regular,
        cornerRadius: CGFloat = 12,
        borderWidth: CGFloat = 0.5,
        borderOpacity: Double = 0.06
    ) -> some View {
        modifier(LiquidGlassModifier(
            material: material,
            cornerRadius: cornerRadius,
            borderWidth: borderWidth,
            borderOpacity: borderOpacity
        ))
    }

    /// Standard window background.
    func liquidGlassWindow(material: LiquidGlassMaterial = .sidebar) -> some View {
        background(Color(nsColor: .windowBackgroundColor).ignoresSafeArea())
    }

    /// Header strip: a plain material bar. The buttons inside it carry the glass.
    func toolbarStrip(material: LiquidGlassMaterial = .headerView) -> some View {
        padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(material.flatMaterial)
    }
}

// MARK: - Enhanced Card View with real Liquid Glass

struct EnhancedCardView<Content: View>: View {
    let content: () -> Content
    let material: LiquidGlassMaterial
    let padding: CGFloat
    let cornerRadius: CGFloat

    init(
        material: LiquidGlassMaterial = LiquidGlassTheme.cardMaterial,
        padding: CGFloat = 16,
        cornerRadius: CGFloat = LiquidGlassTheme.cardCornerRadius,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.content = content
        self.material = material
        self.padding = padding
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        content()
            .padding(padding)
            .modifier(LiquidGlassModifier(material: material, cornerRadius: cornerRadius))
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
                .foregroundStyle(color)
                .font(.title2)

            Text(title)
                .font(.headline)
                .fontWeight(.semibold)
                .foregroundStyle(.primary)

            if showBadge && !badgeText.isEmpty {
                Text(badgeText)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(color.opacity(0.2), in: Capsule())
                    .foregroundStyle(color)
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
                        .foregroundStyle(color)
                        .font(.title3)

                    Spacer()

                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(value)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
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
                    .foregroundStyle(.secondary)

                Spacer()

                Text(value)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(valueColor)
            }

            if showSeparator {
                Divider()
                    .opacity(0.5)
            }
        }
    }
}

// MARK: - Glass Progress View
// Plain track/fill, not glass: progress bars are content.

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
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(color)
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
}
