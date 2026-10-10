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

    var body: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.l) {
            RafeSectionHeader(
                title: "Describe your meal",
                subtitle: "Write it your way — \"oats with banana and peanut butter\" is plenty."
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
                analyzingRow("Reading your description…")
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
    }

    private var isTrimmedEmpty: Bool {
        description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func analyzingRow(_ text: String) -> some View {
        HStack(spacing: RafeSpacing.s) {
            ProgressView()
                .tint(RafeColor.coral)
            Text(text)
                .font(.rafeSubheadline)
                .foregroundStyle(RafeColor.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func analyze() {
        isAnalyzing = true
        errorText = nil
        Task {
            do {
                let result = try await service.analyzeMealText(description)
                onAnalyzed(MealDraft(analysis: result, source: .text))
            } catch {
                errorText = "That didn't work. Check your description and try again — you can always add the numbers yourself."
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
