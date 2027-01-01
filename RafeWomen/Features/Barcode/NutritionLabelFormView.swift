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
                photo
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
            Text(parsed.isEmpty ? "What does the label say?" : "Is this what the label says?")
                .font(.themeSerif(size: 21, weight: .semibold))
                .foregroundStyle(Color.rafeStroke)
            Text(code.isEmpty ? "Rafe counts it from these numbers."
                 : "Rafe remembers this pack by its code.")
                .font(.themeSans(size: 14, weight: .medium))
                .foregroundStyle(Color.rafeSub)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Wide enough to read: this sheet is where she compares.
    @ViewBuilder
    private var photo: some View {
        if let labelImage {
            Image(uiImage: labelImage)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 230)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityLabel("The nutrition label Rafe read")
        }
    }

    private var nameFields: some View {
        VStack(spacing: 0) {
            wordsRow("Name", placeholder: "Packaged food", text: $name)
            separator
            wordsRow("Brand", placeholder: "Optional", text: $brand)
        }
        .background(rowsBackground)
    }

    private var basisPicker: some View {
        VStack(spacing: 10) {
            Picker("These numbers are for", selection: $basis) {
                Text("Per 100 \(measure.rawValue)").tag(ParsedNutritionLabel.Basis.per100g)
                Text("Per serving").tag(ParsedNutritionLabel.Basis.perServing)
            }
            .pickerStyle(.segmented)
            .accessibilityLabel("These numbers are for")

            if basis == .perServing {
                numberRow("One serving is", unit: measure.rawValue, text: $servingGramsText, key: "serving")
                    .background(rowsBackground)
            }
        }
    }

    private var numberFields: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                numberRow("Calories", unit: "kcal", text: $kcalText, key: "kcal")
                separator
                numberRow("Protein", unit: "g", text: $proteinText, key: "protein")
                separator
                numberRow("Carbs", unit: "g", text: $carbsText, key: "carbs")
                separator
                numberRow("Fat", unit: "g", text: $fatText, key: "fat")
                separator
                numberRow("Fibre", unit: "g", text: $fiberText, key: "fiber", placeholder: "optional")
            }
            .background(rowsBackground)
            if let sumNote {
                Text(sumNote)
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }

    /// Protein and carbs are 4 kcal a gram and fat is 9. When the calories say
    /// something else, one of the numbers is probably off.
    private var sumNote: String? {
        guard let kcal = number(kcalText), let protein = number(proteinText),
              let carbs = number(carbsText), let fat = number(fatText) else { return nil }
        let typed = ParsedNutritionLabel(kcal: kcal, protein: protein, carbs: carbs, fat: fat, fiber: number(fiberText))
        if NutritionLabelParser.addsUp(typed) { return nil }
        let counted = Int((4 * protein + 4 * carbs + 9 * fat).rounded())
        return "Protein, carbs and fat come to about \(counted) kcal. One of these may be off."
    }

    private var portionField: some View {
        numberRow("You had", unit: measure.rawValue, text: $portionText, key: "portion")
            .background(rowsBackground)
    }

    private var pantryToggle: some View {
        Toggle(isOn: $keepInPantry) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Keep in my Pantry")
                    .font(.themeSans(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                Text("Saved meals live beside your logged plates.")
                    .font(.themeSans(size: 13, weight: .medium))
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
                    .font(.themeSans(size: 17, weight: .bold))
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
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.top, 6)
    }

    // MARK: - Rows

    private var rowsBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.rafeOat)
    }

    private var separator: some View {
        Rectangle().fill(Color.rafeTrack).frame(height: 1).padding(.leading, 14)
    }

    private func wordsRow(_ title: String, placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.themeSans(size: 16, weight: .semibold))
                .foregroundStyle(Color.rafeStroke)
            TextField(placeholder, text: text)
                .font(.themeSans(size: 16, weight: .medium))
                .foregroundStyle(Color.rafeStroke)
                .multilineTextAlignment(.trailing)
                .accessibilityLabel(title)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
    }

    /// Its name stays beside the number, so each one can be checked at a glance.
    private func numberRow(_ title: String, unit: String, text: Binding<String>, key: String,
                           placeholder: String = "0") -> some View {
        let note = note(for: key)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.themeSans(size: 16, weight: .semibold))
                    .foregroundStyle(Color.rafeStroke)
                if let note {
                    Text(note)
                        .font(.themeSans(size: 13, weight: .semibold))
                        .foregroundStyle(Color.rafeBrand)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            TextField(placeholder, text: text)
                .keyboardType(.decimalPad)
                .font(.themeSans(size: 18, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Color.rafeStroke)
                .multilineTextAlignment(.trailing)
                .frame(minWidth: 70, maxWidth: 110, minHeight: 48)
                .accessibilityLabel(note.map { "\(title), \($0)" } ?? title)
            Text(unit)
                .font(.themeSans(size: 14, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
                .frame(minWidth: 32, alignment: .leading)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 2)
    }

    /// Only for the numbers that came from the camera and weren't clear.
    private func note(for key: String) -> String? {
        if parsed.workedOut == key { return "worked out, not read" }
        return parsed.lowConfidence.contains(key) ? "hard to read" : nil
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
        let typedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = typedName.isEmpty ? "Packaged food" : typedName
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
        if basis == .perServing, servingGramsValue == nil { return "Add how much one serving is." }
        if per100 == nil { return "Add the calories, protein, carbs and fat." }
        if portionValue == nil { return "Add how much you had." }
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
        if !code.isEmpty { BarcodeLookupService.shared.saveUserProduct(remembered, rawCode: code) }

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
        draft.barcodeCode = code.isEmpty ? nil : code
        draft.barcodeGrams = grams
        return draft
    }
}
