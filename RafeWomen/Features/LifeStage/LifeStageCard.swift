//
//  LifeStageCard.swift
//  RafeWomen
//
//  The reusable shell for the life-stage mini-app cards (Parts 3-5
//  fill the bodies): a surface card with a per-card settings menu,
//  date edit sheets, and the change-stage escape hatch that reuses
//  the app's existing stage-switch flow. Settings write through
//  LifeStageRepository; nothing here deletes user data.
//

import SwiftUI
import SwiftData

/// Posted when the card's menu edits period logs or cycle settings, so
/// bodies reading the same repository recalculate live.
extension Notification.Name {
    static let lifeStageDataDidChange = Notification.Name("RafeWomen.lifeStageDataDidChange")
    /// A body asks the shell to open its due-date edit sheet (pregnancy).
    static let lifeStageRequestDueDateEdit = Notification.Name("RafeWomen.lifeStageRequestDueDateEdit")
    /// A body asks the shell to open the existing stage chooser.
    static let lifeStageRequestStageSwitch = Notification.Name("RafeWomen.lifeStageRequestStageSwitch")
    /// A body asks the shell to open the baby birth-date edit sheet (nursing).
    static let lifeStageRequestBirthDateEdit = Notification.Name("RafeWomen.lifeStageRequestBirthDateEdit")
}

struct LifeStageCard<Content: View>: View {

    let stage: LifeStage
    let profile: WomanProfile?
    @ViewBuilder var content: () -> Content

    enum EditingSheet: String, Identifiable {
        case lastPeriodDate
        case dueDate
        case babyBirthDate
        var id: String { rawValue }
    }

    @Environment(\.modelContext) private var modelContext

    @State private var cycleSettings = CycleSettingsRecord()
    @State private var pregnancySettings = PregnancySettingsRecord()
    @State private var nursingSettings = NursingSettingsRecord()
    @State private var editingSheet: EditingSheet?
    @State private var showingStageSwitch = false
    @State private var showingEstimatesInfo = false
    @State private var draftDate = Date.now

    private var repository: LifeStageRepository {
        PersistentLifeStageRepository(modelContext: modelContext)
    }

    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(Theme.surface)
            )
            .overlay(alignment: .topTrailing) {
                settingsMenu
            }
            .shadow(color: Theme.shadow, radius: 28, y: 8)
            .onAppear {
                reloadSettings()
            }
            .onChange(of: stage) { _, _ in reloadSettings() }
            .onChange(of: profile?.activeLifeStage) { _, _ in reloadSettings() }
            .onReceive(NotificationCenter.default.publisher(for: .lifeStageRequestDueDateEdit)) { _ in
                guard stage == .pregnant else { return }
                editingSheet = .dueDate
            }
            .onReceive(NotificationCenter.default.publisher(for: .lifeStageRequestStageSwitch)) { _ in
                guard stage == .pregnant || stage == .breastfeeding || stage == .cycle else { return }
                showingStageSwitch = true
            }
            .onReceive(NotificationCenter.default.publisher(for: .lifeStageRequestBirthDateEdit)) { _ in
                guard stage == .breastfeeding else { return }
                editingSheet = .babyBirthDate
            }
            .sheet(item: $editingSheet) { sheet in
                dateEditSheet(sheet)
                    .presentationDetents([.medium])
            }
            .sheet(isPresented: $showingStageSwitch) {
                if let profile {
                    StageSwitchFlow(profile: profile)
                }
            }
            .sheet(isPresented: $showingEstimatesInfo) {
                estimatesInfoSheet
            }
    }

    // MARK: - Settings menu

    private var settingsMenu: some View {
        Menu {
            menuContent
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 34, height: 34)
                .background(Theme.surfaceInset, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Card settings"))
    }

    @ViewBuilder
    private var menuContent: some View {
        switch stage {
        case .normal:
            EmptyView()
        case .cycle:
            cycleMenuItems
        case .pregnant:
            pregnancyMenuItems
        case .breastfeeding:
            nursingMenuItems
        }
    }

    private var cycleMenuItems: some View {
        Group {
            Button {
                editingSheet = .lastPeriodDate
            } label: {
                Label("Edit last period date", systemImage: "calendar")
            }
            Picker(
                "Cycle length · \(cycleSettings.typicalCycleLength) days",
                selection: Binding(
                    get: { cycleSettings.typicalCycleLength },
                    set: { newValue in
                        var updated = cycleSettings
                        updated.typicalCycleLength = newValue
                        saveCycle(updated)
                    }
                )
            ) {
                ForEach(21...45, id: \.self) { Text("\($0) days") }
            }
            Picker(
                "Period length · \(cycleSettings.typicalPeriodLength) days",
                selection: Binding(
                    get: { cycleSettings.typicalPeriodLength },
                    set: { newValue in
                        var updated = cycleSettings
                        updated.typicalPeriodLength = newValue
                        saveCycle(updated)
                    }
                )
            ) {
                ForEach(2...10, id: \.self) { Text("\($0) days") }
            }
            Toggle("Reminders", isOn: Binding(
                get: { cycleSettings.remindersOn },
                set: { newValue in
                    var updated = cycleSettings
                    updated.remindersOn = newValue
                    saveCycle(updated)
                }
            ))
            if FeatureFlags.healthSyncEnabled {
                Toggle("Sync with Apple Health", isOn: Binding(
                    get: { cycleSettings.healthSyncOn },
                    set: { newValue in
                        var updated = cycleSettings
                        updated.healthSyncOn = newValue
                        saveCycle(updated)
                    }
                ))
            }
            Divider()
            aboutEstimatesButton
            changeStageButton
        }
    }

    private var pregnancyMenuItems: some View {
        Group {
            Button {
                editingSheet = .dueDate
            } label: {
                Label(dueDateMenuTitle, systemImage: "calendar")
            }
            Toggle("Weekly tips", isOn: Binding(
                get: { pregnancySettings.weeklyTipsOn },
                set: { newValue in
                    var updated = pregnancySettings
                    updated.weeklyTipsOn = newValue
                    savePregnancy(updated)
                }
            ))
            if FeatureFlags.healthSyncEnabled {
                Toggle("Sync with Apple Health", isOn: Binding(
                    get: { pregnancySettings.healthSyncOn },
                    set: { newValue in
                        var updated = pregnancySettings
                        updated.healthSyncOn = newValue
                        savePregnancy(updated)
                    }
                ))
            }
            Divider()
            aboutEstimatesButton
            changeStageButton
        }
    }

    private var nursingMenuItems: some View {
        Group {
            Button {
                editingSheet = .babyBirthDate
            } label: {
                Label(birthDateMenuTitle, systemImage: "calendar")
            }
            Picker(
                "Water goal · \(nursingSettings.waterGoalGlasses) glasses",
                selection: Binding(
                    get: { nursingSettings.waterGoalGlasses },
                    set: { newValue in
                        var updated = nursingSettings
                        updated.waterGoalGlasses = newValue
                        saveNursing(updated)
                    }
                )
            ) {
                ForEach(4...16, id: \.self) { Text("\($0) glasses") }
            }
            Toggle("Reminders", isOn: Binding(
                get: { nursingSettings.remindersOn },
                set: { newValue in
                    var updated = nursingSettings
                    updated.remindersOn = newValue
                    saveNursing(updated)
                }
            ))
            Divider()
            aboutEstimatesButton
            changeStageButton
        }
    }

    /// One "About these estimates" entry at the end of every card menu.
    private var aboutEstimatesButton: some View {
        Button {
            showingEstimatesInfo = true
        } label: {
            Label(LifeStageClinicalConfig.Estimates.title, systemImage: "info.circle")
        }
    }

    private var dueDateMenuTitle: String {
        guard let dueDate = pregnancySettings.dueDate else {
            return "Edit due date"
        }
        return "Edit due date · \(shortDayString(dueDate))"
    }

    private var birthDateMenuTitle: String {
        guard let birthDate = nursingSettings.babyBirthDate else {
            return "Edit baby's birth date"
        }
        return "Edit baby's birth date · \(shortDayString(birthDate))"
    }

    private var changeStageButton: some View {
        Button {
            showingStageSwitch = true
        } label: {
            Label("Change life stage", systemImage: "heart")
        }
    }

    // MARK: - Settings writes

    private func saveCycle(_ record: CycleSettingsRecord) {
        repository.saveCycleSettings(record)
        cycleSettings = repository.cycleSettings()
        NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)
    }

    private func savePregnancy(_ record: PregnancySettingsRecord) {
        repository.savePregnancySettings(record)
        pregnancySettings = repository.pregnancySettings()
    }

    private func saveNursing(_ record: NursingSettingsRecord) {
        repository.saveNursingSettings(record)
        nursingSettings = repository.nursingSettings()
    }

    private func reloadSettings() {
        cycleSettings = repository.cycleSettings()
        pregnancySettings = repository.pregnancySettings()
        nursingSettings = repository.nursingSettings()
    }

    // MARK: - Date edit sheets

    @ViewBuilder
    private func dateEditSheet(_ sheet: EditingSheet) -> some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: sheetTitle(sheet),
                subtitle: sheetSubtitle(sheet),
                onClose: { editingSheet = nil }
            )

            VStack(alignment: .leading, spacing: RafeSpacing.m) {
                DatePicker(
                    sheetFieldTitle(sheet),
                    selection: $draftDate,
                    in: dateRange(sheet),
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .tint(Theme.accent)

                RafeInfoNote(
                    iconName: "leaf",
                    text: sheetNote(sheet)
                )
            }
            .padding(.horizontal, RafeSpacing.l)

            Spacer(minLength: 0)

            RafePrimaryButton(title: "Save") {
                saveDraftDate(sheet)
            }
            .padding(.horizontal, RafeSpacing.l)

            Button {
                editingSheet = nil
            } label: {
                Text("Cancel")
                    .font(.rafeSubheadline.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.bottom, RafeSpacing.l)
        }
        .onAppear {
            seedDraftDate(sheet)
        }
    }

    private func sheetTitle(_ sheet: EditingSheet) -> String {
        switch sheet {
        case .lastPeriodDate: return "When did your last period start?"
        case .dueDate: return "When is your due date?"
        case .babyBirthDate: return "When was your baby born?"
        }
    }

    private func sheetSubtitle(_ sheet: EditingSheet) -> String {
        switch sheet {
        case .lastPeriodDate: return "Rafe uses this day as the start of your current cycle."
        case .dueDate: return "Your week and trimester are estimated from this date."
        case .babyBirthDate: return "Nursing guidance follows your baby's age."
        }
    }

    private func sheetFieldTitle(_ sheet: EditingSheet) -> String {
        switch sheet {
        case .lastPeriodDate: return "Last period start"
        case .dueDate: return "Due date"
        case .babyBirthDate: return "Birth date"
        }
    }

    private func sheetNote(_ sheet: EditingSheet) -> String {
        switch sheet {
        case .lastPeriodDate:
            return "Everything here stays an educational estimate, not medical advice."
        case .dueDate:
            return "Week counts are typical averages; every pregnancy is different."
        case .babyBirthDate:
            return "Feeding guidance is a gentle, conservative estimate."
        }
    }

    private func dateRange(_ sheet: EditingSheet) -> ClosedRange<Date> {
        switch sheet {
        case .lastPeriodDate, .babyBirthDate:
            return Date.distantPast...Date.now
        case .dueDate:
            return PregnancyEngine.validDueDateRange(now: .now)
        }
    }

    private func seedDraftDate(_ sheet: EditingSheet) {
        switch sheet {
        case .lastPeriodDate:
            draftDate = repository.periodLogs().last?.startDate ?? Date.now
        case .dueDate:
            draftDate = pregnancySettings.dueDate ?? Date.now
        case .babyBirthDate:
            draftDate = nursingSettings.babyBirthDate ?? Date.now
        }
    }

    private func saveDraftDate(_ sheet: EditingSheet) {
        let day = Calendar.current.startOfDay(for: draftDate)
        switch sheet {
        case .lastPeriodDate:
            // "Edit last period date" moves the most recent start to the
            // newly chosen day; nothing else is touched.
            if let last = repository.periodLogs().last {
                repository.deletePeriodLog(id: last.id)
            }
            repository.logPeriodStart(on: day)
            NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)
        case .dueDate:
            var updated = pregnancySettings
            updated.dueDate = day
            savePregnancy(updated)
            // Keep the profile's week in step so the calculator, pill
            // and Insights all follow the same real date.
            syncProfilePregnancyWeek(dueDate: day)
        case .babyBirthDate:
            var updated = nursingSettings
            updated.babyBirthDate = day
            saveNursing(updated)
            syncProfileBabyAge(birthDate: day)
        }
        editingSheet = nil
    }

    private func syncProfilePregnancyWeek(dueDate: Date) {
        guard let profile else { return }
        profile.pregnancyWeek = PregnancyEngine.snapshot(now: .now, dueDate: dueDate).week
        try? ProfileRepository(modelContext: modelContext).updateProfile(profile)
    }

    private func syncProfileBabyAge(birthDate: Date) {
        guard let profile else { return }
        let days = Calendar.current.dateComponents([.day], from: birthDate, to: .now).day ?? 0
        profile.babyAgeMonths = max(0, Int((Double(days) / 30.44).rounded()))
        try? ProfileRepository(modelContext: modelContext).updateProfile(profile)
    }

    private func shortDayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: date)
    }

    // MARK: - About these estimates

    private var estimatesInfoSheet: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(LifeStageClinicalConfig.Estimates.title)
                    .font(.homeSerif(.title2, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(LifeStageClinicalConfig.Estimates.body)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 22)
            .padding(.top, 30)
            .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: 0)

            RafePrimaryButton(title: "Done") {
                showingEstimatesInfo = false
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
    }
}

// MARK: - Container

/// Switches the shell on the stage. The cycle body gets a view model
/// over the real persistent repository; Parts 4 and 5 follow the same
/// pattern for pregnancy and nursing.
struct LifeStageCardContainer: View {
    let stage: LifeStage
    let profile: WomanProfile?
    var now: Date = .now

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        switch stage {
        case .normal:
            EmptyView()
        case .cycle:
            LifeStageCard(stage: .cycle, profile: profile) {
                CycleCardBody(model: CycleCardViewModel(
                    repository: PersistentLifeStageRepository(modelContext: modelContext),
                    now: now
                ))
            }
        case .pregnant:
            LifeStageCard(stage: .pregnant, profile: profile) {
                PregnancyCardBody(model: PregnancyCardViewModel(
                    repository: PersistentLifeStageRepository(modelContext: modelContext),
                    now: now
                ))
            }
        case .breastfeeding:
            LifeStageCard(stage: .breastfeeding, profile: profile) {
                NursingCardBody(model: NursingCardViewModel(
                    repository: PersistentLifeStageRepository(modelContext: modelContext),
                    waterRepository: WaterRepository(modelContext: modelContext),
                    now: now
                ))
            }
        }
    }
}