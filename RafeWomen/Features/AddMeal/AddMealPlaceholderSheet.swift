//
//  AddMealPlaceholderSheet.swift
//  RafeWomen
//
//  Placeholder for the Add Meal sheet. All input methods (Describe,
//  Camera, Scan, Saved Meals) will converge into one review screen in
//  their own feature; this shell already shows the four entry points.
//

import SwiftUI

struct AddMealPlaceholderSheet: View {

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: RafeSpacing.l) {
            RafeBottomSheetHeader(
                title: "Add a meal",
                subtitle: "Describe, capture or scan — every meal is reviewed with you before it's saved.",
                onClose: { dismiss() }
            )

            VStack(spacing: RafeSpacing.m) {
                AddMethodRow(
                    title: "Describe",
                    subtitle: "Type what you ate in your own words.",
                    iconName: "text.bubble"
                )
                AddMethodRow(
                    title: "Camera",
                    subtitle: "Snap your plate for a quick estimate.",
                    iconName: "camera"
                )
                AddMethodRow(
                    title: "Scan",
                    subtitle: "Scan a label or barcode from your library.",
                    iconName: "barcode.viewfinder"
                )
                AddMethodRow(
                    title: "Saved meals",
                    subtitle: "Reuse meals you log often.",
                    iconName: "bookmark"
                )
            }
            .padding(.horizontal, RafeSpacing.l)

            RafeInfoNote(
                iconName: "sparkles",
                text: "Meal logging arrives with the next update. Photos you take will stay on this device."
            )

            Spacer(minLength: 0)
        }
        .padding(.top, RafeSpacing.s)
        .frame(maxWidth: .infinity)
        .background(RafeColor.background.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }
}

private struct AddMethodRow: View {
    let title: String
    let subtitle: String
    let iconName: String

    var body: some View {
        HStack(spacing: RafeSpacing.m) {
            Image(systemName: iconName)
                .font(.title3)
                .foregroundStyle(RafeColor.textSecondary)
                .frame(width: 44, height: 44)
                .background(RafeColor.sageSoft)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
                Text(subtitle)
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
            }

            Spacer(minLength: 0)
        }
        .rafeCard()
        .opacity(0.75)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    AddMealPlaceholderSheet()
}
