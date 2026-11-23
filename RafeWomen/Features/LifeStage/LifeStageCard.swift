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
    @Environment(\.scenePhase) private var scenePhase

    @State private var cycleSettings = CycleSettingsRecord()
    @State private var pregnancySettings = PregnancySettingsRecord()
    @State private var nursingSettings = NursingSettingsRecord()
    @State private var editingSheet: EditingSheet?
    @State private var showingStageSwitch = false
    @State private var showingEstimatesInfo = false
    @State private var draftDate = Date.now
    @State private var pendingReminderKind: ReminderKind?
    @State private var reminderPromptPresented = false
    @State private var reminderPromptAccepted = false
    @State private var notificationDeniedPresented = false
    @State private var healthImportPromptPresented = false
    @State private var healthDeniedPresented = false

    private enum ReminderKind {
        case cycle, pregnancyTips, nursingWater
    }

    private let healthImportPromptKey = "rafe.health.cycle.importPrompted"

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
                syncRemindersForStage()
            }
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
            .onReceive(NotificationCenter.default.publisher(for: .lifeStageDataDidChange)) { _ in
                syncRemindersForStage()
                syncLatestPeriodToHealthIfEnabled()
            }
            .onChange(of: profile?.activeLifeStage) { oldValue, newValue in
                reloadSettings()
                if oldValue != newValue {
                    // A stage change cancels every family, then the new
                    // stage schedules what it needs. Nothing is deleted.
                    LifeStageReminderScheduler.cancelAll()
                }
                syncRemindersForStage()
            }
            .onChange(of: stage) { _, _ in
                reloadSettings()
                syncRemindersForStage()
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
            .onChange(of: scenePhase) { _, newPhase in
                // Foreground refresh keeps the daily water-skip rule and
                // the cycle date honest after midnight, time zone or DST
                // changes.
                if newPhase == .active {
                    syncRemindersForStage()
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                syncRemindersForStage()
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
                syncRemindersForStage()
            }
            // Prompts and notices are Rafe bottom sheets
            // (DesignSystem/RafeSheet.swift), not centered alerts. Swiping
            // one down does what its cancel button did.
            .rafeSheet(isPresented: $reminderPromptPresented, onDismiss: {
                // Runs after the sheet is gone, so the iOS permission
                // prompt and a possible "turned off" sheet can follow.
                if reminderPromptAccepted {
                    reminderPromptAccepted = false
                    Task { await confirmReminderAfterPrompt() }
                } else {
                    revertPendingReminder()
                }
            }) {
                RafeSheetCard(
                    title: Text("Enable gentle reminders?"),
                    icon: { RafeSheetSymbol(systemName: "bell") }
                ) {
                    RafeSheetMessage(Text("Rafe can send soft check-ins like \u{201C}Your Rafe check-in\u{201D}. They never mention dates, weeks or any health detail."))
                } actions: {
                    Button("Enable") {
                        reminderPromptAccepted = true
                        reminderPromptPresented = false
                    }
                    .buttonStyle(RafeSheetPrimaryButtonStyle())
                    Button("Not now") {
                        reminderPromptPresented = false
                    }
                    .buttonStyle(RafeSheetSecondaryButtonStyle())
                }
            }
            .rafeSheet(isPresented: $notificationDeniedPresented) {
                RafeSheetCard(
                    title: Text("Reminders are turned off in Settings"),
                    icon: { RafeSheetSymbol(systemName: "bell.slash") }
                ) {
                    RafeSheetMessage(Text("Everything still works in the app. You can turn the reminders on later in iOS Settings."))
                } actions: {
                    Button("Open Settings") {
                        notificationDeniedPresented = false
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .buttonStyle(RafeSheetPrimaryButtonStyle())
                    Button("OK") {
                        notificationDeniedPresented = false
                    }
                    .buttonStyle(RafeSheetSecondaryButtonStyle())
                }
            }
            .rafeSheet(isPresented: $healthImportPromptPresented) {
                RafeSheetCard(
                    title: Text("Import past periods from Health?"),
                    icon: { RafeSheetSymbol(systemName: "heart.text.square") }
                ) {
                    RafeSheetMessage(Text("Rafe will copy the period start dates it finds in Health into your history here."))
                } actions: {
                    Button("Import") {
                        healthImportPromptPresented = false
                        Task { await importPeriodHistoryFromHealth() }
                    }
                    .buttonStyle(RafeSheetPrimaryButtonStyle())
                    Button("Skip") {
                        healthImportPromptPresented = false
                    }
                    .buttonStyle(RafeSheetSecondaryButtonStyle())
                }
            }
            .rafeSheet(isPresented: $healthDeniedPresented) {
                RafeSheetCard(
                    title: Text("Health sync is not enabled"),
                    icon: { RafeSheetSymbol(systemName: "heart.slash") }
                ) {
                    RafeSheetMessage(Text("Access was not granted. You can change it later in the Health app under Sharing → Apps."))
                } actions: {
                    Button("OK") {
                        healthDeniedPresented = false
                    }
                    .buttonStyle(RafeSheetPrimaryButtonStyle())
                }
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
                set: { newValue in cycleRemindersChanged(newValue) }
            ))
            if FeatureFlags.healthSyncEnabled {
                Toggle("Sync with Apple Health", isOn: Binding(
                    get: { cycleSettings.healthSyncOn },
                    set: { newValue in cycleHealthSyncChanged(newValue) }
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
                set: { newValue in pregnancyTipsChanged(newValue) }
            ))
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
                set: { newValue in nursingRemindersChanged(newValue) }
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
        // Water-goal changes reshape the reminder window.
        NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)
    }

    // MARK: - Scheduling refresh

    private func syncRemindersForStage() {
        switch stage {
        case .cycle:
            rescheduleCycleReminder()
        case .pregnant:
            if pregnancySettings.weeklyTipsOn {
                LifeStageReminderScheduler.reschedulePregnancy()
            } else {
                // While pregnant the weekly tips are the only family.
                LifeStageReminderScheduler.cancelAll()
            }
        case .breastfeeding:
            rescheduleNursingReminders()
        case .normal:
            LifeStageReminderScheduler.cancelAll()
        }
    }

    /// One notification the day before the estimated next period start.
    private func rescheduleCycleReminder() {
        guard stage == .cycle, cycleSettings.remindersOn,
              let last = repository.periodLogs().last?.startDate else {
            LifeStageReminderScheduler.rescheduleCycle(dayBeforeNextPeriod: nil)
            return
        }
        let next = Calendar.current.date(
            byAdding: .day,
            value: cycleSettings.typicalCycleLength,
            to: Calendar.current.startOfDay(for: last)
        )
        LifeStageReminderScheduler.rescheduleCycle(dayBeforeNextPeriod: next)
    }

    /// Two gentle water reminders per day; today is skipped when the
    /// water goal was already reached.
    private func rescheduleNursingReminders() {
        guard stage == .breastfeeding, nursingSettings.remindersOn else {
            LifeStageReminderScheduler.cancelAll()
            return
        }
        let waterRepository = WaterRepository(modelContext: modelContext)
        let glasses = Int((
            waterRepository.totalMilliliters(on: .now)
            / LifeStageClinicalConfig.Nursing.waterGlassMilliliters
        ).rounded(.down))
        let goalReached = glasses >= nursingSettings.waterGoalGlasses
        LifeStageReminderScheduler.rescheduleNursing(waterGoalReachedToday: goalReached)
    }

    // MARK: - Apple Health (cycle)

    private func cycleHealthSyncChanged(_ newValue: Bool) {
        guard newValue else {
            var updated = cycleSettings
            updated.healthSyncOn = false
            saveCycle(updated)
            return
        }
        Task {
            let granted = await CycleHealthSync().requestAuthorization()
            await MainActor.run {
                if granted {
                    var updated = cycleSettings
                    updated.healthSyncOn = true
                    saveCycle(updated)
                    // One-time history import choice, remembered.
                    if !UserDefaults.standard.bool(forKey: healthImportPromptKey) {
                        UserDefaults.standard.set(true, forKey: healthImportPromptKey)
                        healthImportPromptPresented = true
                    }
                } else {
                    cycleSettings.healthSyncOn = false
                    healthDeniedPresented = true
                }
            }
        }
    }

    /// Writes the most recent logged period to Health, only when the
    /// sync toggle is on. Fire-and-forget: a failure leaves both sides
    /// unchanged.
    private func syncLatestPeriodToHealthIfEnabled() {
        guard stage == .cycle, cycleSettings.healthSyncOn,
              let last = repository.periodLogs().last else { return }
        let start = Calendar.current.startOfDay(for: last.startDate)
        let days = cycleSettings.typicalPeriodLength
        Task {
            try? await CycleHealthSync().writePeriod(start: start, days: days)
        }
    }

    private func importPeriodHistoryFromHealth() async {
        let starts = await CycleHealthSync().readPeriodStarts()
        let existing = Set(repository.periodLogs().map {
            Calendar.current.startOfDay(for: $0.startDate)
        })
        var added = 0
        for start in starts {
            let day = Calendar.current.startOfDay(for: start)
            guard !existing.contains(day) else { continue }
            repository.logPeriodStart(on: day, source: "health")
            added += 1
        }
        guard added > 0 else { return }
        await MainActor.run {
            NotificationCenter.default.post(name: .lifeStageDataDidChange, object: nil)
            rescheduleCycleReminder()
        }
    }

    private func reloadSettings() {
        cycleSettings = repository.cycleSettings()
        pregnancySettings = repository.pregnancySettings()
        nursingSettings = repository.nursingSettings()
    }

    // MARK: - Reminders & health (Part 7)

    /// Toggles route through here: the in-app explanation comes before
    /// the system prompt, a denial turns the toggle back off and offers
    /// the Settings shortcut, and a commit schedules the real family.
    private func cycleRemindersChanged(_ newValue: Bool) {
        handleReminderToggle(newValue, kind: .cycle)
    }

    private func pregnancyTipsChanged(_ newValue: Bool) {
        handleReminderToggle(newValue, kind: .pregnancyTips)
    }

    private func nursingRemindersChanged(_ newValue: Bool) {
        handleReminderToggle(newValue, kind: .nursingWater)
    }

    private func handleReminderToggle(_ newValue: Bool, kind: ReminderKind) {
        guard newValue else {
            commitReminder(kind, turningOn: false)
            return
        }
        Task {
            let status = await ReminderScheduler.authorizationStatus()
            await MainActor.run {
                switch status {
                case .denied:
                    notificationDeniedPresented = true
                case .notDetermined:
                    pendingReminderKind = kind
                    reminderPromptPresented = true
                default:
                    commitReminder(kind, turningOn: true)
                }
            }
        }
    }

    private func confirmReminderAfterPrompt() async {
        guard let kind = pendingReminderKind else { return }
        let granted = await ReminderScheduler.requestAuthorization()
        await MainActor.run {
            if granted {
                commitReminder(kind, turningOn: true)
            } else {
                pendingReminderKind = nil
                notificationDeniedPresented = true
            }
        }
    }

    private func revertPendingReminder() {
        pendingReminderKind = nil
    }

    private func commitReminder(_ kind: ReminderKind, turningOn: Bool) {
        switch kind {
        case .cycle:
            var updated = cycleSettings
            updated.remindersOn = turningOn
            saveCycle(updated)
            rescheduleCycleReminder()
        case .pregnancyTips:
            var updated = pregnancySettings
            updated.weeklyTipsOn = turningOn
            savePregnancy(updated)
            if turningOn {
                LifeStageReminderScheduler.reschedulePregnancy()
            } else {
                // While pregnant the weekly tips are the only family.
                LifeStageReminderScheduler.cancelAll()
            }
        case .nursingWater:
            var updated = nursingSettings
            updated.remindersOn = turningOn
            saveNursing(updated)
            rescheduleNursingReminders()
        }
        pendingReminderKind = nil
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