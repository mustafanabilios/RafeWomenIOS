//
//  NutritionLabelFormView.swift
//  RafeWomen
//
//  The editable numbers behind a label — typed by hand or read by OCR.
//  Nothing is saved here without the user pressing "Save & review", and the
//  photographed label never leaves the device.
//

import SwiftUI
import SwiftData
import UIKit

struct NutritionLabelFormView: View {
    let code: String
    var initialName: String = ""
    var initialBrand: String = ""
    var parsed: ParsedNutritionLabel = ParsedNutritionLabel()
    /// In-memory only: shown so the user can compare, never stored.
    var labelImage: UIImage? = nil
    var mealType: MealType = MealDraft.guessedMealType()
    var onReview: ((MealDraft) -> Void)? = nil
    var onAdd: ((ScannedFood) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.rafeStage) private var stage
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var gk = Gatekeeper.shared

    @State private var name = ""
    @State private var brand = ""
    @State private var basis: ParsedNutritionLabel.Basis = .per100g
    @State private var servingGramsText = ""
    @State private var kcalText = ""
    @State private var proteinText = ""
    @State private var carbsText = ""
    @State private var fatText = ""
    @State private var fiberText = ""
    @State private var portionText = ""
    @State private var keepInPantry = false
    @State private var didLoad = false
    @State private var contentHeight: CGFloat = 0
    @State private var bottomInset: CGFloat = 0

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Capsule().fill(Color.rafeTrack).frame(width: 44, height: 5)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 12)
                header
                if labelImage != nil { thumbnail }
                nameFields
                basisPicker
                numberFields
                portionField
                pantryToggle
                // Phase 2: an opt-in "Share with Open Food Facts" toggle
                // belongs here, once contributions go through a small server
                // proxy (writes need an app-level OFF account, which cannot
                // ship inside the app).
                saveButton
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 26)
        }
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            guard height > 200 else { return }
            contentHeight = height
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .presentationDetents(sheetDetents)
        .presentationBackground(Color.rafeSurf)
        .onAppear(perform: loadInitialValues)
    }

    // MARK: - Pieces

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Its numbers, in your words.")
                .font(.themeSerif(size: 20, weight: .semibold))
                .foregroundStyle(Color.rafeStroke)
            Text("Type what the label says — Rafe remembers it by its code.")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var thumbnail: some View {
        HStack(spacing: 12) {
            if let labelImage {
                Image(uiImage: labelImage)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("The nutrition label you photographed")
            }
            Text("Compare with the photo as you type.")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var nameFields: some View {
        VStack(spacing: 10) {
            fieldRow("Product name", text: $name, keyboard: .default, key: nil)
            fieldRow("Brand (optional)", text: $brand, keyboard: .default, key: nil)
        }
    }

    private var basisPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Values are per", selection: $basis) {
                Text("100 g").tag(ParsedNutritionLabel.Basis.per100g)
                Text("serving").tag(ParsedNutritionLabel.Basis.perServing)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("These values are per")

            if basis == .perServing {
                fieldRow("Serving size (g)", text: $servingGramsText, keyboard: .decimalPad, key: "serving")
            }
        }
    }

    private var numberFields: some View {
        VStack(spacing: 10) {
            fieldRow("Energy (kcal)", text: $kcalText, keyboard: .decimalPad, key: "kcal")
            fieldRow("Protein (g)", text: $proteinText, keyboard: .decimalPad, key: "protein")
            fieldRow("Carbohydrate (g)", text: $carbsText, keyboard: .decimalPad, key: "carbs")
            fieldRow("Fat (g)", text: $fatText, keyboard: .decimalPad, key: "fat")
            fieldRow("Fibre (g, optional)", text: $fiberText, keyboard: .decimalPad, key: "fiber")
        }
    }

    private var portionField: some View {
        VStack(alignment: .leading, spacing: 6) {
            fieldRow("How much did you have? (g)", text: $portionText, keyboard: .decimalPad, key: "portion")
        }
    }

    private var pantryToggle: some View {
        Toggle(isOn: $keepInPantry) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Keep in my Pantry")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                Text("Saved meals live beside your logged plates.")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
        }
        .tint(Color.rafeBrand)
        .accessibilityLabel("Keep in my Pantry")
    }

    private var saveButton: some View {
        VStack(spacing: 6) {
            Button(action: save) {
                Text("Save & review").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Capsule().fill(Color.rafeBrand))
                    .opacity(validationMessage == nil ? 1 : 0.45)
            }
            .buttonStyle(.plain)
            .disabled(validationMessage != nil)
            .accessibilityLabel("Save and review this product")

            if let validationMessage {
                Text(validationMessage)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 6)
    }

    // MARK: - Field row

    private func fieldRow(
        _ title: String,
        text: Binding<String>,
        keyboard: UIKeyboardType,
        key: String?
    ) -> some View {
        let flagged = key.map { parsed.lowConfidence.contains($0) } ?? false
        return VStack(alignment: .leading, spacing: 3) {
            TextField(title, text: text)
                .keyboardType(keyboard)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Color.rafeStroke)
                .padding(13)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.rafeOat))
                .overlay {
                    if flagged {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.rafeBrand.opacity(0.55), lineWidth: 1.4)
                    }
                }
                .accessibilityLabel(title)
            if flagged {
                Text("double-check this one")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.rafeBrand)
                    .padding(.leading, 4)
            }
        }
    }

    // MARK: - Values

    private var servingGramsValue: Double? {
        let cleaned = servingGramsText.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value > 0 else { return nil }
        return value
    }

    private var portionValue: Double? {
        let cleaned = portionText.replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value > 0 else { return nil }
        return min(value, 5000)
    }

    private func number(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }

    private var displayName: String {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBrand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBrand.isEmpty, !trimmedName.localizedCaseInsensitiveContains(trimmedBrand) else {
            return trimmedName
        }
        return "\(trimmedName) · \(trimmedBrand)"
    }

    /// Everything converted to per-100 g, so the record matches the library.
    private var per100: (kcal: Double, protein: Double, carbs: Double, fat: Double, fiber: Double?)? {
        guard let kcal = number(kcalText),
              let protein = number(proteinText),
              let carbs = number(carbsText),
              let fat = number(fatText) else { return nil }
        let fiber = number(fiberText)
        var factor = 1.0
        if basis == .perServing {
            guard let grams = servingGramsValue else { return nil }
            factor = 100 / grams
        }
        let scaled = BarcodeQuality.sanitized(BarcodeNutrition(
            kcal: kcal * factor,
            proteinGrams: protein * factor,
            carbohydrateGrams: carbs * factor,
            fatGrams: fat * factor,
            fiberGrams: fiber.map { $0 * factor }
        ))
        guard let cleanKcal = scaled.kcal,
              let cleanProtein = scaled.proteinGrams,
              let cleanCarbs = scaled.carbohydrateGrams,
              let cleanFat = scaled.fatGrams else { return nil }
        return (cleanKcal, cleanProtein, cleanCarbs, cleanFat, scaled.fiberGrams)
    }

    private var validationMessage: String? {
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Give this product a name."
        }
        if basis == .perServing, servingGramsValue == nil {
            return "Add the serving size in grams."
        }
        if per100 == nil {
            return "Add energy, protein, carbohydrate and fat."
        }
        if portionValue == nil {
            return "Add how much you had, in grams."
        }
        return nil
    }

    private var sheetDetents: Set<PresentationDetent> {
        let needed = max(contentHeight + bottomInset, 380)
        return needed > (stage.sheetHeightLimit ?? .greatestFiniteMagnitude) ? [.large] : [.height(needed)]
    }

    // MARK: - Initial values

    private func loadInitialValues() {
        guard !didLoad else { return }
        didLoad = true
        name = initialName
        brand = initialBrand
        basis = parsed.basis
        servingGramsText = Self.text(parsed.servingGrams)
        kcalText = Self.text(parsed.kcal)
        proteinText = Self.text(parsed.protein)
        carbsText = Self.text(parsed.carbs)
        fatText = Self.text(parsed.fat)
        fiberText = Self.text(parsed.fiber)
        portionText = Self.text(parsed.servingGrams ?? 100)
        // Off by default: the product is already remembered by its code, and
        // a Pantry save would spend one of the free saved-meal slots.
        keepInPantry = false
    }

    private static func text(_ value: Double?) -> String {
        guard let value else { return "" }
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded()
            ? String(Int(rounded))
            : String(rounded)
    }

    // MARK: - Save

    private func save() {
        guard let per100,
              let grams = portionValue,
              validationMessage == nil else { return }

        let remembered = BarcodeMemory.Meal(
            name: displayName,
            kcalPer100: per100.kcal,
            p: per100.protein,
            c: per100.carbs,
            f: per100.fat,
            grams: grams,
            unit: measure.rawValue
        )
        BarcodeLookupService.shared.saveUserProduct(remembered, rawCode: code)

        let draft = makeDraft(per100: per100, grams: grams)
        if keepInPantry {
            do {
                try MealRepository(modelContext: modelContext).saveToPantry(draft)
            } catch {
                // A pantry miss never blocks the review the user asked for.
            }
        }

        if let onReview {
            onReview(draft)
        } else if let onAdd {
            let factor = grams / 100
            onAdd(ScannedFood(
                name: displayName,
                kcal: per100.kcal * factor,
                protein: per100.protein * factor,
                carbs: per100.carbs * factor,
                fat: per100.fat * factor,
                amount: grams,
                measure: measure
            ))
        }
        dismiss()
    }

    private var measure: FoodMeasure { parsed.isLiquid ? .milliliters : .grams }

    private func makeDraft(
        per100: (kcal: Double, protein: Double, carbs: Double, fat: Double, fiber: Double?),
        grams: Double
    ) -> MealDraft {
        let factor = grams / 100
        let item = FoodItem(
            name: displayName,
            portionDescription: "\(Int(grams.rounded())) \(measure.rawValue)",
            calories: per100.kcal * factor,
            proteinGrams: per100.protein * factor,
            carbohydrateGrams: per100.carbs * factor,
            fatGrams: per100.fat * factor,
            fiberGrams: per100.fiber.map { $0 * factor }
        )
        let analysis = MealAnalysisResult(
            title: displayName,
            calories: item.calories,
            proteinGrams: item.proteinGrams,
            carbohydrateGrams: item.carbohydrateGrams,
            fatGrams: item.fatGrams,
            fiberGrams: item.fiberGrams,
            summary: "Read from the nutrition label on your device. Please review before saving.",
            status: .notAnalyzed,
            items: [item]
        )
        var draft = MealDraft(analysis: analysis, source: .barcode)
        draft.mealType = mealType
        draft.barcodeCode = code
        draft.barcodeGrams = grams
        return draft
    }
}
