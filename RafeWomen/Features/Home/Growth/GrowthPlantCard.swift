//
//  GrowthPlantCard.swift
//  RafeWomen
//
//  What the plant opens: when it was planted, the first meal's name, the
//  age, and one Share button that renders a 9:16 story image. No calories,
//  no macros, no weight — this card is only about the plant.
//

import SwiftUI
import UIKit

struct GrowthPlantCard: View {
    let plantedAt: Date
    let firstMealTitle: String
    let ageText: String
    let stage: GrowthPlantStage
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    @State private var shareImage: UIImage?
    @State private var appeared = false

    private var plantedText: String {
        "Planted " + plantedAt.formatted(.dateTime.month(.abbreviated).day())
    }

    private var trimmedTitle: String {
        firstMealTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ZStack {
            Theme.scrim
                .opacity(0.62)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)

            card
                .padding(.horizontal, 26)
                .scaleEffect(appeared || reduceMotion ? 1 : 0.94)
                .opacity(appeared || reduceMotion ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            shareImage = renderShareImage()
            guard !reduceMotion else { return }
            withAnimation(.rafeSpring) { appeared = true }
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("Your plant")
                    .font(.themeSans(.caption, weight: .semibold))
                    .tracking(2.2)
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.accent)
                Spacer(minLength: 8)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.surfaceInset))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Close"))
            }

            Text(plantedText)
                .font(.themeSerif(size: 24, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .padding(.top, 8)

            GrowthPlantArtwork(stage: stage)
                .frame(width: 92, height: 142)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)

            if !trimmedTitle.isEmpty {
                Text("Your first meal:")
                    .font(.rafeFootnote)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 8)
                Text(trimmedTitle)
                    .font(.rafeBody.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }

            Text(ageText)
                .font(.rafeFootnote.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .padding(.top, 10)

            shareButton
                .padding(.top, 18)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 22, y: 10)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Theme.hairline.opacity(0.7), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var shareButton: some View {
        if let shareImage {
            ShareLink(
                item: Image(uiImage: shareImage),
                preview: SharePreview(plantedText, image: Image(uiImage: shareImage))
            ) {
                shareLabel
            }
        } else {
            shareLabel
                .opacity(0.5)
                .accessibilityHidden(true)
        }
    }

    private var shareLabel: some View {
        Text("Share")
            .font(.rafeHeadline)
            .foregroundStyle(Theme.onPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Theme.accent, in: Capsule())
    }

    @MainActor
    private func renderShareImage() -> UIImage? {
        let content = GrowthPlantShareCard(plantedAt: plantedAt, stage: stage)
            .environment(\.colorScheme, colorScheme)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 1
        renderer.isOpaque = true
        renderer.proposedSize = ProposedViewSize(
            width: GrowthPlantShareCard.size.width,
            height: GrowthPlantShareCard.size.height
        )
        return renderer.uiImage
    }
}

// MARK: - Share image

/// The 9:16 story image: the wordmark, the plant on its hill, the planted
/// date. Nothing about intake or weight ever appears here.
struct GrowthPlantShareCard: View {
    let plantedAt: Date
    let stage: GrowthPlantStage

    static let size = CGSize(width: 1080, height: 1920)

    var body: some View {
        ZStack(alignment: .topLeading) {
            Theme.background

            Ellipse()
                .fill(Theme.accent.opacity(0.12))
                .frame(width: 1560, height: 560)
                .position(x: Self.size.width / 2, y: 1955)

            Ellipse()
                .fill(Theme.accent.opacity(0.06))
                .frame(width: 1160, height: 360)
                .position(x: Self.size.width * 0.58, y: 1925)

            GrowthPlantArtwork(stage: stage)
                .frame(width: 560, height: 861)
                .position(x: Self.size.width / 2 + 20, y: 1364)

            Text("Rafe")
                .font(.themeSerif(size: 64, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .position(x: Self.size.width / 2, y: 214)

            Text("Planted " + plantedAt.formatted(.dateTime.month(.abbreviated).day()))
                .font(.themeSerif(size: 40))
                .foregroundStyle(Theme.textPrimary.opacity(0.74))
                .position(x: Self.size.width / 2, y: 1774)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
    }
}

// MARK: - Previews

#Preview("Plant card") {
    GrowthPlantCard(
        plantedAt: Calendar.current.date(byAdding: .day, value: -380, to: .now) ?? .now,
        firstMealTitle: "Greek yogurt, honey and walnuts",
        ageText: "1 year old",
        stage: .tree,
        onClose: {}
    )
    .background(Theme.background)
}

#Preview("Plant card, seed") {
    GrowthPlantCard(
        plantedAt: .now,
        firstMealTitle: "شوربة عدس",
        ageText: "Just planted",
        stage: .seed,
        onClose: {}
    )
    .background(Theme.background)
}

#Preview("Share image") {
    GrowthPlantShareCard(
        plantedAt: Calendar.current.date(byAdding: .day, value: -380, to: .now) ?? .now,
        stage: .tree
    )
    .scaleEffect(0.28)
    .frame(width: 320, height: 540)
    .background(Theme.background)
}
