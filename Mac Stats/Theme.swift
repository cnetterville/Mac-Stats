//
//  Theme.swift
//  Mac Stats
//
//  Shared design tokens for the menu bar dropdown: corner radii, spacing,
//  type sizes, and the one card background. Style rules:
//   - Cards use the system quaternary fill; glass is reserved for
//     controls: the tab selector and footer actions (see MenuBarDropdownView).
//   - Saturated green/orange/red mean status. Identity colors (e.g. network)
//     use hues that never appear in the status scale.
//   - Icons are flat fills, not gradients; no drop shadows on content.
//

import SwiftUI

enum Theme {
    enum Radius {
        static let card: CGFloat = 12
        static let control: CGFloat = 8
        static let small: CGFloat = 4
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
    }

    /// Point sizes for the dropdown's text and SF Symbols. 11pt is the floor for
    /// text; `caption` and `label` share it and differ by weight and colour.
    enum FontSize {
        static let caption: CGFloat = 11
        static let label: CGFloat = 11
        static let body: CGFloat = 12
        static let headline: CGFloat = 13
    }

    enum Identity {
        static let network = Color.cyan
    }
}

struct CardBackground: View {
    var body: some View {
        RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous)
            .fill(.quaternary)
    }
}
