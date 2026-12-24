//
//  DescribeMealView.swift
//  RafeWomen
//
//  Free-text meal entry. The description is analyzed into an editable
//  draft and always lands on the review screen before saving.
//

import SwiftUI

struct DescribeMealView: View {

    let service: AIService
    var onAnalyzed: (MealDraft) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var description = ""
    @State private var isAnalyzing = false
    @State private var errorText: String?
    @State private var showAIConsent = false

    var body: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.l) {
            RafeSectionHeader(
                title: "Describe your meal",
                subtitle: "Any language, any slang — \"a plate of chicken with pita and a soda\" is plenty."
            )

            TextEditor(text: $description)
                .font(.rafeBody)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 150)
                .padding(RafeSpacing.m)
                .background(RafeColor.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius)
                        .stroke(RafeColor.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: RafeSpacing.cardCornerRadius))
                .overlay(alignment: .topLeading) {
                    if description.isEmpty {
                        Text("What did you have?")
                            .font(.rafeBody)
                            .foregroundStyle(RafeColor.textSecondary.opacity(0.6))
                            .padding(.horizontal, RafeSpacing.m + 4)
                            .padding(.vertical, RafeSpacing.m + 8)
                            .allowsHitTesting(false)
                    }
                }
                .disabled(isAnalyzing)

            if isAnalyzing {
                MealAnalyzingView(headline: "Reading your description…")
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else if let errorText {
                RafeInfoNote(iconName: "exclamationmark.triangle", text: errorText)
            }

            Spacer(minLength: 0)

            RafePrimaryButton(title: "Analyze", iconName: "sparkles") {
                analyze()
            }
            .disabled(isTrimmedEmpty)
        }
        .padding(.horizontal, RafeSpacing.l)
        .padding(.top, RafeSpacing.m)
        .padding(.bottom, RafeSpacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(RafeColor.background.ignoresSafeArea())
        .navigationTitle("Describe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Back") { dismiss() }
                    .foregroundStyle(RafeColor.textSecondary)
            }
        }
        .rafePageSheet(isPresented: $showAIConsent) {
            AIConsentSheet(onAllow: { analyze() })
        }
    }

    private var isTrimmedEmpty: Bool {
        description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func analyze() {
        guard AIConsent.granted else {
            showAIConsent = true
            return
        }
        isAnalyzing = true
        errorText = nil
        Task {
            do {
                let result = try await service.analyzeMealText(description)
                onAnalyzed(MealDraft(analysis: result, source: .text))
            } catch {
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
        DescribeMealView(service: MockAIService()) { _ in }
    }
}
