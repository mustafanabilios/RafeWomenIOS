//
//  AddMealSheet.swift
//  RafeWomen
//
//  The Add Meal action. Four input methods (Describe, Camera, Scan,
//  Saved Meals) all converge into one Meal Review screen before
//  anything is saved. Permissions are requested only at the point of
//  use, with a clear purpose explanation.
//

import SwiftUI

struct AddMealSheet: View {

    private enum Route: Hashable {
        case describe
        case camera
        case scan
        case savedMeals
        case review(MealDraft)
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @State private var path: [Route] = []
    @State private var deniedPermission: DeniedPermission?

    private let analysisService: AIService = AIServiceFactory.makeDefault()

    var body: some View {
        NavigationStack(path: $path) {
            methodPicker
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .describe:
                        DescribeMealView(service: analysisService) { draft in
                            path.append(.review(draft))
                        }
                    case .camera:
                        CameraCaptureView(service: analysisService) { draft in
                            path.append(.review(draft))
                        }
                    case .scan:
                        ScanPhotoView(service: analysisService) { draft in
                            path.append(.review(draft))
                        }
                    case .savedMeals:
                        SavedMealsView { draft in
                            path.append(.review(draft))
                        }
                    case .review(let draft):
                        MealReviewView(initialDraft: draft) {
                            dismiss()
                        }
                    }
                }
        }
        .alert(alertTitle, isPresented: Binding(
            get: { deniedPermission != nil },
            set: { isPresented in if !isPresented { deniedPermission = nil } }
        )) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    // MARK: - Method picker

    private var methodPicker: some View {
        VStack(spacing: RafeSpacing.l) {
            RafeBottomSheetHeader(
                title: "Add a meal",
                subtitle: "Describe, capture or scan — every meal is reviewed with you before it's saved.",
                onClose: { dismiss() }
            )

            VStack(spacing: RafeSpacing.m) {
                AddMethodCard(
                    title: "Describe",
                    subtitle: "Type what you ate in your own words.",
                    iconName: "text.bubble"
                ) {
                    path.append(.describe)
                }

                AddMethodCard(
                    title: "Camera",
                    subtitle: "Snap your plate for a quick estimate.",
                    iconName: "camera"
                ) {
                    openCamera()
                }

                AddMethodCard(
                    title: "Scan",
                    subtitle: "Scan a label or photo from your library.",
                    iconName: "barcode.viewfinder"
                ) {
                    openPhotoLibrary()
                }

                AddMethodCard(
                    title: "Saved meals",
                    subtitle: "Reuse meals you log often.",
                    iconName: "bookmark"
                ) {
                    path.append(.savedMeals)
                }
            }
            .padding(.horizontal, RafeSpacing.l)

            RafeInfoNote(
                iconName: "lock.shield",
                text: "To estimate your meal, your words or photo are sent to the AI analyzer and used only for that estimate. Your photo stays on this device and nothing is stored about you."
            )

            Spacer(minLength: 0)
        }
        .padding(.top, RafeSpacing.s)
        .frame(maxWidth: .infinity)
        .background(RafeColor.background.ignoresSafeArea())
    }

    // MARK: - Permission-gated entry points

    private func openCamera() {
        Task {
            if await PermissionService.requestCameraAccess() {
                path.append(.camera)
            } else {
                deniedPermission = .camera
            }
        }
    }

    private func openPhotoLibrary() {
        Task {
            if await PermissionService.requestPhotoLibraryAccess() {
                path.append(.scan)
            } else {
                deniedPermission = .photoLibrary
            }
        }
    }

    private enum DeniedPermission {
        case camera
        case photoLibrary
    }

    private var alertTitle: String {
        deniedPermission == .camera ? "Camera access needed" : "Photo library access needed"
    }

    private var alertMessage: String {
        switch deniedPermission {
        case .camera:
            return "Rafe uses the camera only to estimate a meal you choose to photograph. You can allow it in Settings."
        case .photoLibrary:
            return "Rafe reads a photo only when you pick one to estimate a meal. You can allow it in Settings."
        case nil:
            return ""
        }
    }
}

// MARK: - Method card

private struct AddMethodCard: View {
    let title: String
    let subtitle: String
    let iconName: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: RafeSpacing.m) {
                Image(systemName: iconName)
                    .font(.title3)
                    .foregroundStyle(RafeColor.coral)
                    .frame(width: 44, height: 44)
                    .background(RafeColor.coralSoft)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.rafeCardTitle)
                        .foregroundStyle(RafeColor.textPrimary)
                    Text(subtitle)
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: RafeSpacing.s)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(RafeColor.border)
            }
            .rafeCard()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isButton)
    }
}

#Preview {
    AddMealSheet()
        .modelContainer(for: Meal.self, inMemory: true)
}
