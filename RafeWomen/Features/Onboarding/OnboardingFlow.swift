//
//  OnboardingFlow.swift
//  RafeWomen
//
//  Container for the onboarding steps. The flow is a simple state
//  machine; navigation state lives in OnboardingModel, separate from
//  the profile answers.
//

import SwiftUI
import SwiftData

struct OnboardingFlow: View {
    @State private var model = OnboardingModel()
    @State private var showSaveError = false

    @Environment(\.modelContext) private var modelContext

    var onComplete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            if model.step != .welcome {
                OnboardingHeader(model: model)
                    .padding(.horizontal, RafeSpacing.l)
                    .padding(.top, RafeSpacing.s)
            }

            ZStack {
                RafeColor.background.ignoresSafeArea()
                stepView
                    .animation(.easeInOut(duration: 0.25), value: model.step)
            }
        }
        .background(RafeColor.background.ignoresSafeArea())
        .alert("Could not save your profile", isPresented: $showSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Please try again in a moment.")
        }
    }

    @ViewBuilder
    private var stepView: some View {
        switch model.step {
        case .welcome:
            WelcomeView(onGetStarted: model.advance)
        case .lifeStage:
            LifeStageStepView(model: model)
        case .bodyData:
            BodyDataStepView(model: model)
        case .activityAndGoal:
            ActivityGoalStepView(model: model)
        case .stageContext:
            StageContextStepView(model: model)
        case .clinicianTarget:
            ClinicianTargetStepView(model: model)
        case .targetExplanation:
            TargetExplanationStepView(model: model, onComplete: complete)
        }
    }

    private func complete() {
        do {
            try model.complete(in: ProfileRepository(modelContext: modelContext))
            onComplete()
        } catch {
            showSaveError = true
        }
    }
}

// MARK: - Header

private struct OnboardingHeader: View {
    let model: OnboardingModel

    var body: some View {
        HStack(spacing: RafeSpacing.m) {
            Button {
                model.back()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(RafeColor.textPrimary)
                    .frame(width: 40, height: 40)
                    .background(RafeColor.surface)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(RafeColor.border, lineWidth: 1))
            }
            .accessibilityLabel(Text("Back"))

            RafeStepProgress(
                completedSteps: model.step.rawValue,
                totalSteps: OnboardingModel.Step.allCases.count - 1
            )
        }
    }
}

// MARK: - Shared step scaffolding

struct OnboardingStepContainer<Content: View, Footer: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var content: () -> Content
    @ViewBuilder var footer: () -> Footer

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: RafeSpacing.l) {
                    RafeSectionHeader(title: title, subtitle: subtitle)
                    content()
                }
                .padding(RafeSpacing.l)
            }
            .scrollBounceBehavior(.basedOnSize)
            footer()
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
        }
    }
}
