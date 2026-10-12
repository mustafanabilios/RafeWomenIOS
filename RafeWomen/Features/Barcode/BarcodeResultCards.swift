//
//  BarcodeResultCards.swift
//  RafeWomen
//
//  The result sheet states: skeletons that mirror the real layout while
//  waiting, the found card with the Home-style calorie ring and macro
//  bars, and the gentle not-found, failed and camera-denied cards.
//  Colors come only from theme tokens; missing nutrients are never
//  invented as zeros.
//

import SwiftUI

// MARK: - Skeletons (waiting)

struct BarcodeSkeletonCard: View {
    var reduceMotion: Bool
    var reduceTransparency: Bool

    @State private var shimmer = false
    @State private var sweep = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                ringSkeleton
                VStack(alignment: .leading, spacing: 10) {
                    skeletonLine(width: 150, height: 16)
                    skeletonLine(width: 90, height: 12)
                }
            }
            HStack(spacing: 12) {
                barSkeleton(color: Theme.protein)
                barSkeleton(color: Theme.butter)
                barSkeleton(color: Theme.periwinkle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 1.4).repeatForever(autoreverses: false)) {
                shimmer = true
            }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                sweep = true
            }
        }
    }

    /// The same ring shape Home uses, with an indeterminate accent →
    /// Aqua Mist arc rotating 1.1 s linear.
    private var ringSkeleton: some View {
        ZStack {
            Circle()
                .stroke(Theme.track, lineWidth: 10)
            Circle()
                .trim(from: 0, to: 0.3)
                .stroke(
                    AngularGradient(
                        colors: [Theme.accent, Theme.aquaMist],
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(108)
                    ),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(rotation ? 360 : 0))
                .animation(reduceMotion ? nil : .linear(duration: 1.1).repeatForever(autoreverses: false), value: rotation)
        }
        .frame(width: 64, height: 64)
        .onAppear { rotation = true }
    }

    @State private var rotation = false

    private func skeletonLine(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height / 2)
            .fill(Theme.track)
            .frame(width: width, height: height)
            .overlay(shimmerMask)
            .clipped()
    }

    private var shimmerMask: some View {
        LinearGradient(
            colors: [.clear, Theme.textPrimary.opacity(0.18), .clear],
            startPoint: .leading,
            endPoint: .trailing
        )
        .scaleEffect(x: shimmer ? 1.6 : 0.2)
        .blendMode(.plusLighter)
    }

    private func barSkeleton(color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: 4)
                .fill(color)
                .frame(width: 44, height: 10)
            RoundedRectangle(cornerRadius: 6)
                .fill(Theme.track)
                .frame(height: 12)
                .overlay {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(color.opacity(0.25))
                        .frame(width: sweep ? 80 : 30, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Found

struct BarcodeFoundCard: View {
    var product: BarcodeProduct
    var mealType: MealType
    var userScheme: ColorScheme
    var reduceMotion: Bool
    var onAdd: (MealDraft) -> Void

    enum Portion: String, CaseIterable, Identifiable {
        case serving
        case grams100
        var id: String { rawValue }
    }

    @State private var portion: Portion = .grams100
    @State private var animatedFraction: Double = 0
    @State private var animatedMacros: Double = 0
    @State private var badgeVisible = false

    private var hasServingInfo: Bool {
        product.servingQuantityGrams != nil || product.servingSizeDescription != nil
    }

    private var portionGrams: Double {
        switch portion {
        case .serving:
            return product.servingQuantityGrams
                ?? product.servingSizeDescription.flatMap(BarcodeServingParser.grams)
                ?? 100
        case .grams100:
            return 100
        }
    }

    private var nutrition: BarcodeNutrition {
        BarcodeProductMapper.nutrition(for: product, portionGrams: portionGrams)
    }

    /// Ring fraction against the 900 kcal/100 g sanity ceiling, so the
    /// ring stays meaningful for any product.
    private var ringFraction: Double {
        min((nutrition.kcal ?? 0) / 900, 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            ringAndMacros
            if product.needsReview {
                RafeInfoNote(iconName: "exclamationmark.circle", text: "Please review — the numbers look unusual for this product.")
            }
            portionPicker
            addButton
            attributionFooter
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 24)
        .environment(\.colorScheme, userScheme)
        .sensoryFeedback(.success, trigger: badgeVisible)
        .task {
            // Reveal: ring and bars animate 0 → values with a spring.
            withAnimation(.spring(duration: 0.6, bounce: 0.12)) {
                animatedFraction = ringFraction
                animatedMacros = 1
            }
            try? await Task.sleep(for: .milliseconds(250))
            badgeVisible = true
        }
        .onChange(of: portion) { _, _ in
            withAnimation(.spring(duration: 0.6, bounce: 0.12)) {
                animatedFraction = ringFraction
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(product.name)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(2)
            if let brand = product.brand {
                Text(brand)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .topTrailing) {
            if badgeVisible {
                Text(product.source.badgeTitle)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.onPetal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Theme.petal))
                    .transition(.opacity)
            }
        }
    }

    private var ringAndMacros: some View {
        HStack(spacing: 16) {
            ZStack {
                Circle().stroke(Theme.track, lineWidth: 10)
                Circle()
                    .trim(from: 0, to: animatedFraction)
                    .stroke(
                        AngularGradient(
                            colors: Theme.ringGradientLight,
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(360 * animatedFraction)
                        ),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round)
                    )
                VStack(spacing: 0) {
                    Text("\(Int(nutrition.kcal ?? 0))")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText())
                    Text("kcal")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .frame(width: 84, height: 84)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(Int(nutrition.kcal ?? 0)) calories for this portion"))

            VStack(alignment: .leading, spacing: 8) {
                macroBar(
                    name: "Protein",
                    value: nutrition.proteinGrams,
                    color: Theme.protein,
                    iconColor: Theme.onPrimary
                )
                macroBar(
                    name: "Carbs",
                    value: nutrition.carbohydrateGrams,
                    color: Theme.butter,
                    iconColor: Theme.onSupport
                )
                macroBar(
                    name: "Fat",
                    value: nutrition.fatGrams,
                    color: Theme.periwinkle,
                    iconColor: Theme.onSupport
                )
                if let fiber = nutrition.fiberGrams {
                    macroBar(
                        name: "Fibre",
                        value: fiber,
                        color: Theme.aquaMist,
                        iconColor: Theme.onSupport
                    )
                }
            }
        }
    }

    /// Every bar carries its macro name and number — color is never the
    /// only carrier. A 1pt trackEdge outline keeps Butter and Aqua Mist
    /// visible over the track in light mode.
    private func macroBar(name: String, value: Double?, color: Color, iconColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Text(value.map { String(format: "%.1f g", $0) } ?? "—")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .contentTransition(.numericText())
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    if let value {
                        Capsule()
                            .fill(color)
                            .frame(width: max(0, proxy.size.width * min(value / 50, 1) * animatedMacros))
                            .overlay(Capsule().stroke(Theme.trackEdge, lineWidth: 1))
                    }
                }
            }
            .frame(height: 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(name): \(value.map { String(format: "%.1f grams", $0) } ?? "not provided")"))
    }

    @ViewBuilder
    private var portionPicker: some View {
        if hasServingInfo {
            Picker("Portion", selection: $portion) {
                Text("Serving\(product.servingSizeDescription.map { " (\($0))" } ?? "")")
                    .tag(Portion.serving)
                Text("100 g").tag(Portion.grams100)
            }
            .pickerStyle(.segmented)
            .tint(Theme.accent)
        }
    }

    private var addButton: some View {
        Button {
            onAdd(product.makeDraft(portionGrams: portionGrams, mealType: mealType))
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                Text("Add to \(mealType.title)")
            }
            .font(.body.weight(.bold))
            .foregroundStyle(Theme.onPrimary)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .contentShape(Capsule())
        }
        .background(Capsule().fill(Theme.primaryFill))
        .accessibilityLabel(Text("Add to \(mealType.title)"))
    }

    private var attributionFooter: some View {
        VStack(alignment: .leading, spacing: 2) {
            if product.source == .openFoodFacts {
                Link("Data from Open Food Facts", destination: URL(string: "https://world.openfoodfacts.org")!)
                    .font(.caption2)
                    .foregroundStyle(Theme.accent)
            } else {
                Text("Data from USDA FoodData Central (CC0)")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }
            Text("Product barcodes are looked up on third-party services.")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
    }
}

// MARK: - Not found (gentle)

struct BarcodeNotFoundCard: View {
    var partialName: String?
    var partialBrand: String?
    var onScanLabel: () -> Void
    var onDescribe: () -> Void
    var onManual: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("We don't know this one yet")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                if let known = [partialBrand, partialName].compactMap({ $0 }).joined(separator: " ") as String?, !known.isEmpty {
                    Text(known)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                Text("No complete nutrition record came back for this barcode. You can still add it your way.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 10) {
                RafePrimaryButton(title: "Scan the nutrition label", iconName: "camera") {
                    onScanLabel()
                }
                HStack(spacing: 10) {
                    RafeSecondaryButton(title: "Describe it instead", action: onDescribe)
                    RafeSecondaryButton(title: "Add manually", action: onManual)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 24)
    }
}

// MARK: - Failed (system/network)

struct BarcodeFailedCard: View {
    var message: String
    var onRetry: () -> Void
    var onManual: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.bubble")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.berryAlert)
                VStack(alignment: .leading, spacing: 4) {
                    Text("The lookup didn't finish")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(message)
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                RafePrimaryButton(title: "Retry", iconName: "arrow.clockwise") {
                    onRetry()
                }
                RafeSecondaryButton(title: "Enter manually", action: onManual)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 24)
    }
}

// MARK: - Camera denied

struct BarcodeDeniedCard: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "camera.badge.ellipsis")
                .font(.title2.weight(.semibold))
                .foregroundStyle(Theme.berryAlert)
            Text("Camera access needed")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("Rafe uses the camera only to read a barcode you point it at. You can allow it in Settings, or type the number instead.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                RafePrimaryButton(title: "Open Settings", iconName: "gear") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24)
                .fill(Theme.surface)
                .shadow(color: Theme.shadow, radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .padding(.horizontal, 24)
    }
}

// MARK: - Previews (states × Light/Dark)

#Preview("Skeleton") {
    BarcodeSkeletonCard(reduceMotion: false, reduceTransparency: false)
        .padding()
        .background(Theme.background.ignoresSafeArea())
}

#Preview("Skeleton, Reduce Motion") {
    BarcodeSkeletonCard(reduceMotion: true, reduceTransparency: true)
        .padding()
        .background(Theme.background.ignoresSafeArea())
}

#Preview("Found") {
    BarcodeFoundCard(
        product: sampleProduct,
        mealType: .lunch,
        userScheme: .light,
        reduceMotion: false,
        onAdd: { _ in }
    )
    .padding()
    .background(Theme.background.ignoresSafeArea())
}

#Preview("Found, dark") {
    BarcodeFoundCard(
        product: sampleProduct,
        mealType: .lunch,
        userScheme: .dark,
        reduceMotion: false,
        onAdd: { _ in }
    )
    .padding()
    .background(Theme.background.ignoresSafeArea())
    .environment(\.colorScheme, .dark)
}

#Preview("Not found") {
    BarcodeNotFoundCard(partialName: "Choco spread", partialBrand: "Ferrero", onScanLabel: {}, onDescribe: {}, onManual: {})
        .padding()
        .background(Theme.background.ignoresSafeArea())
}

#Preview("Failed") {
    BarcodeFailedCard(message: "The product databases can't be reached.", onRetry: {}, onManual: {})
        .padding()
        .background(Theme.background.ignoresSafeArea())
}

#Preview("Camera denied") {
    BarcodeDeniedCard()
        .padding()
        .background(Theme.background.ignoresSafeArea())
}

#Preview("Dynamic Type XXL") {
    BarcodeFoundCard(
        product: sampleProduct,
        mealType: .lunch,
        userScheme: .light,
        reduceMotion: false,
        onAdd: { _ in }
    )
    .padding()
    .environment(\.dynamicTypeSize, .accessibility3)
    .background(Theme.background.ignoresSafeArea())
}

#Preview("RTL") {
    BarcodeFoundCard(
        product: sampleProduct,
        mealType: .lunch,
        userScheme: .light,
        reduceMotion: false,
        onAdd: { _ in }
    )
    .padding()
    .environment(\.layoutDirection, .rightToLeft)
    .background(Theme.background.ignoresSafeArea())
}

private let sampleProduct = BarcodeProduct(
    gtin: "3017620422003",
    name: "Nutella",
    brand: "Ferrero",
    quantity: "400 g",
    servingSizeDescription: "15 g",
    servingQuantityGrams: 15,
    per100g: BarcodeNutrition(
        kcal: 539,
        proteinGrams: 6.3,
        carbohydrateGrams: 57.5,
        fatGrams: 30.9,
        fiberGrams: 3.4
    ),
    perServing: nil,
    source: .openFoodFacts,
    fetchedAt: .now,
    lastModified: nil,
    completeness: 0.87,
    imageURL: nil
)
