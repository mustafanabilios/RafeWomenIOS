//
//  ProfileView.swift
//  RafeWomen
//
//  The real Profile tab: body data, activity and goal editing, life-stage
//  switching with re-run contextual questions, clinician target override
//  management, the target explanation, the educational-estimate
//  disclaimer and local data management. Every change persists through
//  the repository, which stamps updatedAt so Home and Insights refresh
//  immediately.
//

import SwiftUI
import SwiftData
import AuthenticationServices

struct ProfileLegacyView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(AuthService.self) private var authService
    @StateObject private var settingsData = RafeOnboardingData()

    @Query private var profiles: [WomanProfile]

    @Query(sort: [SortDescriptor(\WeightEntry.loggedAt)])
    private var weightEntries: [WeightEntry]

    @State private var target: DailyTarget?
    @State private var isStageSwitchPresented = false
    @State private var isBodyDataEditPresented = false
    @State private var isWeightLogPresented = false
    @State private var isActivityGoalEditPresented = false
    @State private var isClinicianTargetPresented = false
    @State private var isExplanationPresented = false
    @State private var isDeleteConfirmPresented = false
    @State private var isDeleteLifeStageConfirmPresented = false
    @State private var isRemindersPresented = false

    private var profile: WomanProfile? {
        profiles.max { $0.updatedAt < $1.updatedAt }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: RafeSpacing.l) {
                RafeSectionHeader(
                    title: "Profile",
                    subtitle: "Your body data, life stage and preferences live here."
                )

                if let profile {
                    stageCard(profile)
                    bodyDataCard(profile)
                    weightTrendCard
                    activityGoalCard(profile)
                    remindersCard
                    accountCard
                    targetCard(profile)
                    clinicianCard(profile)
                    PremiumStatusCard()
                    disclaimerCard
                    dataCard
                } else {
                    RafeEmptyState(
                        iconName: "person",
                        title: "Your profile",
                        message: "Complete onboarding to create your profile."
                    )
                }
            }
            .padding(.horizontal, RafeSpacing.l)
            .padding(.top, RafeSpacing.m)
            .padding(.bottom, 130)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RafeColor.background.ignoresSafeArea())
        .task(id: profile?.updatedAt) {
            refreshTarget(for: profile)
        }
        .sheet(isPresented: $isStageSwitchPresented) {
            if let profile {
                StageSwitchFlow(profile: profile)
            }
        }
        .sheet(isPresented: $isBodyDataEditPresented) {
            if let profile {
                BodyDataEditSheet(profile: profile)
            }
        }
        .sheet(isPresented: $isWeightLogPresented) {
            if let profile {
                WeightLogSheet(profile: profile)
            }
        }
        .sheet(isPresented: $isActivityGoalEditPresented) {
            if let profile {
                ActivityGoalEditSheet(profile: profile)
            }
        }
        .sheet(isPresented: $isClinicianTargetPresented) {
            if let profile {
                ClinicianTargetEditSheet(profile: profile)
            }
        }
        .sheet(isPresented: $isRemindersPresented) {
            RemindersView()
        }
        .sheet(isPresented: $isExplanationPresented) {
            TargetExplanationDetailView(explanation: target?.explanation ?? "")
        }
        .confirmationDialog(
            "Delete all local data?",
            isPresented: $isDeleteConfirmPresented,
            titleVisibility: .visible
        ) {
            Button("Delete everything", role: .destructive) {
                deleteAllData()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently removes your profile, meals, saved meals, water entries, targets and stored photos from this device.")
        }
        .confirmationDialog(
            "Delete life-stage data?",
            isPresented: $isDeleteLifeStageConfirmPresented,
            titleVisibility: .visible
        ) {
            Button("Delete life-stage data", role: .destructive) {
                deleteLifeStageData()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes your period history, due date, baby's birth date, the stage settings and daily flags, and switches the stage back to normal. Your meals, water and body data stay.")
        }
    }

    // MARK: - Stage

    private func stageCard(_ profile: WomanProfile) -> some View {
        VStack(spacing: RafeSpacing.m) {
            RafeStageCard(
                title: profile.activeLifeStage.title,
                subtitle: stageDetail(for: profile),
                iconName: profile.activeLifeStage.iconName,
                accent: profile.activeLifeStage.accentColor,
                accentSoft: profile.activeLifeStage.accentSoftColor
            )

            RafeSecondaryButton(
                title: "Switch life stage",
                iconName: "arrow.2.squarepath"
            ) {
                isStageSwitchPresented = true
            }
        }
    }

    private func stageDetail(for profile: WomanProfile) -> String {
        switch profile.activeLifeStage {
        case .normal:
            return profile.activeLifeStage.shortDescription
        case .cycle:
            var parts: [String] = []
            if let length = profile.cycleLengthDays {
                parts.append("Cycle length \(length) days")
            }
            if let start = profile.lastPeriodStartDate {
                parts.append("Last period \(start.formatted(date: .abbreviated, time: .omitted))")
            }
            return parts.isEmpty
                ? profile.activeLifeStage.shortDescription
                : parts.joined(separator: " · ")
        case .pregnant:
            return profile.pregnancyWeek.map { "Week \($0). \(profile.activeLifeStage.shortDescription)" }
                ?? profile.activeLifeStage.shortDescription
        case .breastfeeding:
            let mode = profile.breastfeedingMode.map { $0.title.lowercased() } ?? "combination feeding"
            let baby = profile.babyAgeMonths.map { ", baby \($0) months" } ?? ""
            return "Feeding \(mode)\(baby)."
        }
    }

    // MARK: - Body data

    private func bodyDataCard(_ profile: WomanProfile) -> some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            cardHeader("Body data", editAction: { isBodyDataEditPresented = true })

            settingRow(iconName: "calendar", label: "Age", value: "\(profile.age) years")
            settingRow(
                iconName: "ruler",
                label: "Height",
                value: "\(decimal(profile.heightCentimeters)) cm"
            )
            settingRow(
                iconName: "scalemass",
                label: "Weight",
                value: "\(decimal(profile.currentWeightKilograms)) kg"
            )

            Button {
                isWeightLogPresented = true
            } label: {
                Label("Log weight", systemImage: "plus")
                    .font(.rafeFootnote.weight(.semibold))
                    .foregroundStyle(RafeColor.coral)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, RafeSpacing.s)
                    .background(RafeColor.coralSoft)
                    .clipShape(Capsule())
            }
        }
        .rafeCard()
        .accessibilityHint(Text("Opens a quick weight check-in"))
    }

    // MARK: - Weight trend

    private var weightTrendCard: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Weight trend")
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
                Spacer()
                if let delta = trendDeltaText {
                    Text(delta)
                        .font(.rafeFootnote.weight(.semibold))
                        .foregroundStyle(RafeColor.sage)
                        .monospacedDigit()
                }
            }

            if let latest = weightEntries.last {
                settingRow(
                    iconName: "scalemass",
                    label: "Latest",
                    value: "\(decimal(latest.weightKilograms)) kg · " +
                        latest.loggedAt.formatted(date: .abbreviated, time: .omitted)
                )
                WeightSparkline(values: weightEntries.suffix(12).map(\.weightKilograms))
            } else {
                Text("Log your first weight to start your trend.")
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
            }

            Text("Rafe quietly uses your latest weight to refresh your daily target. Small fluctuations are normal — trends matter more than single readings, and this stays an educational estimate, never medical advice.")
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .rafeCard()
    }

    /// Change between the two most recent entries, framed gently.
    private var trendDeltaText: String? {
        guard weightEntries.count >= 2,
              let latest = weightEntries.last,
              let previous = weightEntries.dropLast().last else { return nil }
        let change = latest.weightKilograms - previous.weightKilograms
        if abs(change) < 0.15 { return "Steady" }
        let arrow = change > 0 ? "↑" : "↓"
        return "\(arrow) \(abs(change).formatted(.number.precision(.fractionLength(1)))) kg"
    }

    // MARK: - Activity & goal

    private func activityGoalCard(_ profile: WomanProfile) -> some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            cardHeader("Preferences", editAction: { isActivityGoalEditPresented = true })

            settingRow(
                iconName: "figure.walk",
                label: "Activity",
                value: profile.activityLevel.title
            )
            settingRow(
                iconName: "target",
                label: "Goal",
                value: profile.nutritionGoal.title
            )
        }
        .rafeCard()
    }

    // MARK: - Reminders

    private var remindersCard: some View {
        Button {
            isRemindersPresented = true
        } label: {
            HStack(spacing: RafeSpacing.m) {
                Image(systemName: "bell")
                    .font(.title3)
                    .foregroundStyle(RafeColor.coral)
                    .frame(width: 44, height: 44)
                    .background(RafeColor.coralSoft)
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Meal reminders")
                        .font(.rafeCardTitle)
                        .foregroundStyle(RafeColor.textPrimary)
                    Text("Gentle nudges to log your meals, on your schedule.")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: RafeSpacing.s)

                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(RafeColor.textSecondary)
            }
        }
        .buttonStyle(.plain)
        .rafeCard()
        .accessibilityHint(Text("Opens the reminders screen"))
    }

    // MARK: - Account & iCloud sync

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            Text("Account")
                .font(.rafeCardTitle)
                .foregroundStyle(RafeColor.textPrimary)

            if let session = authService.session {
                HStack(spacing: RafeSpacing.m) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 40))
                        .foregroundStyle(RafeColor.sage)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.displayName)
                            .font(.rafeHeadline)
                            .foregroundStyle(RafeColor.textPrimary)
                        Text(session.email ?? "Apple ID")
                            .font(.rafeFootnote)
                            .foregroundStyle(RafeColor.textSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Spacer(minLength: 0)
                }

                syncRow

                RafeSecondaryButton(
                    title: "Sign out",
                    iconName: "rectangle.portrait.and.arrow.right"
                ) {
                    authService.signOut()
                }
            } else {
                Text("Sign in with Apple to keep your settings, meals and preferences in sync across your devices through iCloud.")
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    signInApple { userID in
                        settingsData.appleID = userID
                        settingsData.persist()
                    }
                } label: {
                    Label("Sign in with Apple", systemImage: "apple.logo")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.black))
                }
                .buttonStyle(.plain)
            }
        }
        .rafeCard()
    }

    private var syncRow: some View {
        HStack(spacing: RafeSpacing.m) {
            Image(systemName: "icloud")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSyncOn ? .green : RafeColor.textSecondary)
                .frame(width: 34, height: 34)
                .background(RafeColor.sageSoft)
                .clipShape(Circle())

            Text("iCloud sync")
                .font(.rafeFootnote.weight(.semibold))
                .foregroundStyle(RafeColor.textPrimary)

            Spacer()

            Text(syncStatusText)
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private var isSyncOn: Bool {
        ModelContainerFactory.isCloudSyncActive && authService.isICloudAvailable == true
    }

    private var syncStatusText: String {
        guard ModelContainerFactory.isCloudSyncActive else {
            return "Unavailable on this device"
        }
        switch authService.isICloudAvailable {
        case .some(true): return "On"
        case .some(false): return "Sign in to iCloud in Settings"
        case .none: return "Checking…"
        }
    }

    // MARK: - Daily target

    private func targetCard(_ profile: WomanProfile) -> some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Daily target")
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
                Spacer()
                Button {
                    isExplanationPresented = true
                } label: {
                    HStack(spacing: RafeSpacing.xs) {
                        Image(systemName: "question.circle")
                        Text("How it's calculated")
                    }
                    .font(.rafeFootnote.weight(.semibold))
                    .foregroundStyle(RafeColor.sage)
                }
                .disabled(target == nil)
            }

            if let target {
                HStack(alignment: .firstTextBaseline, spacing: RafeSpacing.s) {
                    Text("\(Int(target.estimatedCalories.rounded()).formatted())")
                        .font(.system(.largeTitle, design: .serif).weight(.bold))
                        .foregroundStyle(RafeColor.coral)
                        .monospacedDigit()
                    VStack(alignment: .leading, spacing: 2) {
                        Text("kcal per day")
                            .font(.rafeFootnote)
                            .foregroundStyle(RafeColor.textSecondary)
                        Text(
                            "P \(Int(target.proteinTargetGrams.rounded())) g · " +
                            "C \(Int(target.carbohydrateTargetGrams.rounded())) g · " +
                            "F \(Int(target.fatTargetGrams.rounded())) g"
                        )
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                        .monospacedDigit()
                    }
                }
            } else {
                Text("Your target appears once today's calculation is ready.")
                    .font(.rafeSubheadline)
                    .foregroundStyle(RafeColor.textSecondary)
            }
        }
        .rafeCard()
    }

    // MARK: - Clinician target

    private func clinicianCard(_ profile: WomanProfile) -> some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            HStack(alignment: .firstTextBaseline) {
                Text("Clinician's target")
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
                Spacer()
                Button(profile.clinicianProvidedTarget == nil ? "Add" : "Edit") {
                    isClinicianTargetPresented = true
                }
                .font(.rafeFootnote.weight(.semibold))
                .foregroundStyle(RafeColor.coral)
            }

            if let clinicianTarget = profile.clinicianProvidedTarget {
                settingRow(
                    iconName: "cross.case",
                    label: "Provided target",
                    value: "\(Int(clinicianTarget.rounded())) kcal"
                )
                Text("Rafe uses this number exactly. It takes precedence over the educational estimate.")
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button(role: .destructive) {
                    profile.clinicianProvidedTarget = nil
                    persist(profile)
                } label: {
                    Text("Remove clinician target")
                        .font(.rafeFootnote.weight(.semibold))
                        .foregroundStyle(RafeColor.coral)
                }
            } else {
                Text("Not set. If your doctor, midwife or dietitian gave you a calorie target, Rafe will honor it exactly.")
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .rafeCard()
    }

    // MARK: - Disclaimer

    private var disclaimerCard: some View {
        HStack(alignment: .top, spacing: RafeSpacing.m) {
            Image(systemName: "cross.case")
                .font(.title3)
                .foregroundStyle(RafeColor.coral)
                .frame(width: 44, height: 44)
                .background(RafeColor.coralSoft)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text("Educational estimate")
                    .font(.rafeCardTitle)
                    .foregroundStyle(RafeColor.textPrimary)
                Text("Rafe gives educational nutrition estimates, never medical advice. Targets are gentle by design — never aggressive during pregnancy or breastfeeding — and your clinician's guidance always comes first.")
                    .font(.rafeFootnote)
                    .foregroundStyle(RafeColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .rafeCard()
        .accessibilityElement(children: .combine)
    }

    // MARK: - Data management

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            Text("Your data")
                .font(.rafeCardTitle)
                .foregroundStyle(RafeColor.textPrimary)

            Text(dataCopy)
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                isDeleteLifeStageConfirmPresented = true
            } label: {
                Label("Delete life-stage data", systemImage: "heart.slash")
                    .font(.rafeHeadline)
                    .foregroundStyle(RafeColor.coral)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, RafeSpacing.m)
                    .background(RafeColor.coralSoft)
                    .clipShape(Capsule())
            }
            Button {
                isDeleteConfirmPresented = true
            } label: {
                Label("Delete all local data", systemImage: "trash")
                    .font(.rafeHeadline)
                    .foregroundStyle(RafeColor.coral)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, RafeSpacing.m)
                    .background(RafeColor.coralSoft)
                    .clipShape(Capsule())
            }
        }
        .rafeCard()
    }

    // MARK: - Small building blocks

    private func cardHeader(_ title: String, editAction: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.rafeCardTitle)
                .foregroundStyle(RafeColor.textPrimary)
            Spacer()
            Button("Edit", action: editAction)
                .font(.rafeFootnote.weight(.semibold))
                .foregroundStyle(RafeColor.coral)
        }
    }

    private func settingRow(iconName: String, label: String, value: String) -> some View {
        HStack(spacing: RafeSpacing.m) {
            Image(systemName: iconName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(RafeColor.sage)
                .frame(width: 34, height: 34)
                .background(RafeColor.sageSoft)
                .clipShape(Circle())

            Text(label)
                .font(.rafeFootnote.weight(.semibold))
                .foregroundStyle(RafeColor.textPrimary)

            Spacer()

            Text(value)
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func decimal(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }

    /// Copy for the data card, reflecting the actual sync state.
    private var dataCopy: String {
        if authService.isSignedIn, ModelContainerFactory.isCloudSyncActive {
            return "Your profile, meals, reminders and preferences sync privately through your personal iCloud account. Your data is never shared with anyone else."
        }
        return "Everything is stored locally on this device. Sign in with Apple above to sync your data privately through iCloud."
    }

    // MARK: - Actions

    private func persist(_ profile: WomanProfile) {
        do {
            try ProfileRepository(modelContext: modelContext).updateProfile(profile)
            refreshTarget(for: profile)
        } catch {
            // The UI keeps the last good state; nothing is half-saved.
        }
    }

    /// Recomputes and persists today's target so Home and Insights pick
    /// up the change immediately; the repository's updatedAt stamp also
    /// triggers their own recalculation.
    private func refreshTarget(for profile: WomanProfile?) {
        guard let profile else { return }
        let calculated = VersionedNutritionCalculator()
            .calculateTarget(for: profile.makeSnapshot(), date: .now)
        do {
            try DailyTargetRepository(modelContext: modelContext).save(calculated)
        } catch {
            // The estimate still displays even if persistence failed.
        }
        target = calculated
    }

    /// Removes only the cycle, pregnancy and nursing records (logs,
    /// settings, daily flags and their reminders), then returns the
    /// stage to normal. Meals, water and body data stay untouched.
    private func deleteLifeStageData() {
        do {
            try modelContext.delete(model: PeriodLog.self)
            try modelContext.delete(model: CycleSettings.self)
            try modelContext.delete(model: PregnancySettings.self)
            try modelContext.delete(model: NursingSettings.self)
            try modelContext.delete(model: DailyFlag.self)
            try modelContext.save()
        } catch {
            // Deletion failures leave data intact; the user can retry.
        }
        LifeStageReminderScheduler.cancelAll()
        NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)
        if let profile {
            profile.activeLifeStage = .normal
            profile.cycleLengthDays = nil
            profile.lastPeriodStartDate = nil
            profile.pregnancyWeek = nil
            profile.babyAgeMonths = nil
            profile.breastfeedingMode = nil
            persist(profile)
        }
    }

    private func deleteAllData() {
        do {
            try MealRepository(modelContext: modelContext).deleteAllMeals()
            try WaterRepository(modelContext: modelContext).deleteAllWaterLogs()
            try DailyTargetRepository(modelContext: modelContext).deleteAllTargets()
            try ProfileRepository(modelContext: modelContext).deleteAllProfiles()
            try modelContext.delete(model: WeightEntry.self)
        } catch {
            // Deletion failures leave data intact; the user can retry.
        }
        ImageStorageService().deleteAll()
    }
}

// MARK: - Weight sparkline

/// A simple line trend of recent weight entries — deliberately quiet:
/// one sage line, a coral dot on the latest reading, no axes or numbers.
private struct WeightSparkline: View {

    let values: [Double]

    var body: some View {
        GeometryReader { proxy in
            let points = Self.points(values: values, size: proxy.size)

            ZStack(alignment: .topLeading) {
                Self.linePath(points: points)
                    .stroke(
                        RafeColor.sage,
                        style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                    )

                if let first = points.first, points.count > 1 {
                    Circle()
                        .stroke(RafeColor.sage, lineWidth: 1.5)
                        .frame(width: 8, height: 8)
                        .position(first)
                }

                if let last = points.last {
                    Circle()
                        .fill(RafeColor.coral)
                        .frame(width: 8, height: 8)
                        .position(last)
                }
            }
        }
        .frame(height: 64)
        .accessibilityLabel(Text("Weight trend across your recent entries"))
    }

    private static func linePath(points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        return path
    }

    private static func points(values: [Double], size: CGSize) -> [CGPoint] {
        guard !values.isEmpty else { return [] }
        let minValue = values.min() ?? 0
        let maxValue = values.max() ?? 0
        let range = max(maxValue - minValue, 0.5)
        let usableHeight = size.height - 12

        return values.enumerated().map { index, value in
            let x: CGFloat = values.count == 1
                ? size.width / 2
                : size.width * CGFloat(Double(index) / Double(values.count - 1))
            let y = 6 + usableHeight * (1 - CGFloat((value - minValue) / range))
            return CGPoint(x: x, y: y)
        }
    }
}

// MARK: - Target explanation detail

/// The transparent calculation explanation stored with today's target.
struct TargetExplanationDetailView: View {

    let explanation: String

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "How your target is calculated",
                subtitle: "An educational estimate, not medical advice.",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: RafeSpacing.m) {
                    Text(explanation)
                        .font(.rafeBody)
                        .foregroundStyle(RafeColor.textPrimary)
                        .lineSpacing(6)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    RafeInfoNote(
                        iconName: "leaf",
                        text: "Rafe never replaces medical advice. A clinician-provided target, if you added one, always takes precedence over this estimate."
                    )
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.hidden)
    }
}

#Preview {
    ProfileLegacyView()
        .modelContainer(try! SampleData.makePreviewContainer())
        .environment(AuthService())
}
