//
//  RafeNumberField.swift
//  RafeWomen
//
//  A numeric text field used across Profile editing and the stage-switch
//  flow: label above, value with a unit suffix, and a hairline underline
//  that turns coral when the current value does not validate.
//

import SwiftUI

struct RafeNumberField: View {
    let label: String
    let unit: String
    var placeholder: String = ""
    @Binding var text: String
    var isValid: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.xs) {
            Text(label)
                .font(.rafeFootnote.weight(.semibold))
                .foregroundStyle(RafeColor.textSecondary)

            HStack(alignment: .firstTextBaseline, spacing: RafeSpacing.xs) {
                TextField(placeholder, text: $text)
                    .keyboardType(.decimalPad)
                    .font(.rafeHeadline)
                    .foregroundStyle(RafeColor.textPrimary)

                Text(unit)
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
            }

            Rectangle()
                .fill(isValid ? RafeColor.border : RafeColor.coral)
                .frame(height: 1.5)
        }
        .padding(RafeSpacing.m)
        .background(RafeColor.surface)
        .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
        .overlay(
            RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                .stroke(isValid ? RafeColor.border : RafeColor.coral, lineWidth: 1)
        )
    }
}