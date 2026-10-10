//
//  ScanPhotoView.swift
//  RafeWomen
//
//  Photo Library entry for the Add Meal flow. The user picks a photo
//  (a plate or a label), it is analyzed locally into an editable draft
//  and handed to the single review screen. Nothing is uploaded.
//

import SwiftUI
import PhotosUI

struct ScanPhotoView: View {

    let service: AIService
    var onAnalyzed: (MealDraft) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var pickerItem: PhotosPickerItem?
    @State private var isAnalyzing = false
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: RafeSpacing.l) {
            RafeSectionHeader(
                title: "Scan from your library",
                subtitle: "Pick a photo of your plate or a label and review the estimate."
            )

            if isAnalyzing {
                HStack(spacing: RafeSpacing.s) {
                    ProgressView()
                        .tint(RafeColor.coral)
                    Text("Estimating your meal…")
                        .font(.rafeSubheadline)
                        .foregroundStyle(RafeColor.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if let errorText {
                RafeInfoNote(iconName: "exclamationmark.triangle", text: errorText)
            }

            PhotosPicker(
                selection: $pickerItem,
                matching: .images
            ) {
                VStack(spacing: RafeSpacing.s) {
                    Image(systemName: "photo.on.rectangle.angled")
                        .font(.largeTitle.weight(.light))
                        .foregroundStyle(RafeColor.coral)
                    Text("Choose from Photo Library")
                        .font(.rafeHeadline)
                        .foregroundStyle(RafeColor.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, RafeSpacing.xl)
                .background(RafeColor.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                        .stroke(style: StrokeStyle(lineWidth: 1.5, dash: [6]))
                        .foregroundStyle(RafeColor.border)
                )
                .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
            }
            .disabled(isAnalyzing)

            RafeInfoNote(
                iconName: "lock.shield",
                text: "The photo stays on this device. It is used only to estimate this meal."
            )

            Spacer(minLength: 0)
        }
        .padding(.horizontal, RafeSpacing.l)
        .padding(.top, RafeSpacing.m)
        .padding(.bottom, RafeSpacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(RafeColor.background.ignoresSafeArea())
        .onChange(of: pickerItem) { _, newValue in
            guard let newValue, !isAnalyzing else { return }
            analyze(item: newValue)
        }
        .navigationTitle("Scan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back") { dismiss() }
                    .foregroundStyle(RafeColor.textSecondary)
            }
        }
    }

    private func analyze(item: PhotosPickerItem) {
        isAnalyzing = true
        errorText = nil
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    errorText = "That photo couldn't be read. Try another one."
                    isAnalyzing = false
                    return
                }
                let result = try await service.analyzeMealImage(data)
                onAnalyzed(MealDraft(analysis: result, source: .barcode))
            } catch {
                errorText = "That didn't work. Try another photo or add the numbers yourself."
                isAnalyzing = false
            }
        }
    }
}

#Preview {
    NavigationStack {
        ScanPhotoView(service: MockAIService()) { _ in }
    }
}
