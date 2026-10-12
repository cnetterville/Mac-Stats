//
//  CardView.swift
//  Mac Stats
//
//  Created by AI Assistant on 8/29/25.
//

import SwiftUI

// MARK: - Info Row
struct InfoRowView: View {
    let label: String
    let value: String
    let valueColor: Color

    init(label: String, value: String, valueColor: Color = .primary) {
        self.label = label
        self.value = value
        self.valueColor = valueColor
    }

    var body: some View {
        GlassInfoRowView(label: label, value: value, valueColor: valueColor)
    }
}
