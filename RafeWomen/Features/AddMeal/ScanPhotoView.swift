//
//  ScanPhotoView.swift
//  RafeWomen
//
//  Photo Library entry for the Add Meal flow. With consent, the selected
//  photo is sent to Google's Gemini AI service for an estimate, then
//  handed to the single review screen as an editable draft.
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
    @State private var showAIConsent = false
    /// Light poll so the busy-hour notice tracks real conditions
    /// during a long analysis.
    @State private var busyPoll = 0
    private let busyPollTimer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    private var busyNoticeText: String? {
        guard isAnalyzing, service.isBusyHour else { return nil }
        return "The analyzer is busy right now — racing every model with extra patience for the fastest answer."
    }

    var body: some View {
        VStack(spacing: RafeSpacing.l) {
            RafeSectionHeader(
                title: "Scan from your library",
                subtitle: "Pick a photo of your plate or a label and review the estimate."
            )

            if isAnalyzing {
                MealAnalyzingView(headline: "Estimating your meal…", busyNotice: busyNoticeText, photoProgress: true)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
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
                        .foregroundStyle(Theme.accent)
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
                text: "The photo you choose is sent to Google's Gemini AI service only to estimate this meal."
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
        .onReceive(busyPollTimer) { _ in
            if isAnalyzing { busyPoll += 1 }
        }
        .rafePageSheet(isPresented: $showAIConsent, onDismiss: {
            if !AIConsent.granted { pickerItem = nil }
        }) {
            AIConsentSheet(onAllow: {
                if let pickerItem { analyze(item: pickerItem) }
            })
        }
        .navigationTitle("Scan")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back") { dismiss() }
                    .foregroundStyle(RafeColor.textSecondary)
            }
        }
    }

    private func analyze(item: PhotosPickerItem) {
        guard AIConsent.granted else {
            showAIConsent = true
            return
        }
        isAnalyzing = true
        RafeFeedback.haptic(.soft(0.7))
        errorText = nil
        Task {
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    errorText = "That photo couldn't be read. Try another one."
                    RafeFeedback.haptic(.warning)
                    isAnalyzing = false
                    return
                }
                let result = try await service.analyzeMealImage(data)
                RafeFeedback.haptic(.success)
                onAnalyzed(MealDraft(analysis: result, source: .barcode))
            } catch {
                RafeFeedback.haptic(.warning)
                withAnimation(.smooth(duration: 0.25)) {
                    errorText = error.localizedDescription
                }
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
