//
//  RemindersView.swift
//  RafeWomen
//
//  Meal-logging reminders: one row per reminder with a toggle and an
//  expandable time picker, plus an add-reminder flow. Notification
//  permission is requested only when the user first enables a reminder,
//  after a clear in-app purpose explanation; a denied state offers a
//  Settings shortcut. Scheduling and persistence are local only.
//

import SwiftUI
import SwiftData
import UserNotifications

struct RemindersView: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @Query(sort: [SortDescriptor(\MealReminder.sortOrder)])
    private var reminders: [MealReminder]

    @State private var permissionStatus: UNAuthorizationStatus = .notDetermined
    @State private var expandedReminderID: UUID?
    @State private var pendingEnableReminderID: UUID?
    @State private var isPermissionPrimerPresented = false
    @State private var isAddPresented = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: RafeSpacing.l) {
                header

                if permissionStatus == .denied {
                    deniedBanner
                }

                VStack(spacing: RafeSpacing.s) {
                    ForEach(reminders) { reminder in
                        reminderRow(reminder)
                    }
                }

                addButton

                RafeInfoNote(
                    iconName: "info.circle",
                    text: "Reminders are local to this device. Nothing is sent to a server."
                )
            }
            .padding(.horizontal, RafeSpacing.l)
            .padding(.top, RafeSpacing.s)
            .padding(.bottom, RafeSpacing.xl)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(RafeColor.background.ignoresSafeArea())
        .task {
            seedIfNeeded()
            await refreshPermissionStatus()
        }
        .alert(
            "Gentle meal nudges",
            isPresented: $isPermissionPrimerPresented
        ) {
            Button("Allow reminders") {
                Task { await confirmPermissionPrimer() }
            }
            Button("Not now", role: .cancel) {
                pendingEnableReminderID = nil
            }
        } message: {
            Text("Rafe can send a quiet daily nudge at your chosen times, so logging a meal never slips. Notifications stay on this device — nothing is sent to a server.")
        }
        .sheet(isPresented: $isAddPresented) {
            AddReminderSheet { reminder in
                reminder.sortOrder = (reminders.map(\.sortOrder).max() ?? -1) + 1
                modelContext.insert(reminder)
                Task { await setEnabled(reminder, enabled: true) }
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.m) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Rafe")
                        .font(.rafeWordmark)
                        .foregroundStyle(RafeColor.textPrimary)
                    Text("WOMEN")
                        .font(.system(.caption2, design: .rounded).weight(.semibold))
                        .tracking(6)
                        .foregroundStyle(RafeColor.textSecondary)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RafeColor.textSecondary)
                        .frame(width: 44, height: 44)
                        .background(RafeColor.surface)
                        .overlay(Circle().stroke(RafeColor.border, lineWidth: 1))
                        .clipShape(Circle())
                }
                .accessibilityLabel(Text("Close"))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Nourish today")
                    .rafeEyebrow()
                    .foregroundStyle(RafeColor.textSecondary)
                Text("Brighter tomorrows")
                    .rafeEyebrow()
                    .foregroundStyle(RafeColor.textSecondary)
            }

            VStack(alignment: .leading, spacing: RafeSpacing.xs) {
                Text("Reminders")
                    .font(.rafeDisplay)
                    .foregroundStyle(RafeColor.textPrimary)
                Text("Gentle nudges to log your meals, on your schedule.")
                    .font(.rafeSubheadline)
                    .foregroundStyle(RafeColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Denied state

    private var deniedBanner: some View {
        VStack(alignment: .leading, spacing: RafeSpacing.s) {
            Text("Notifications are turned off")
                .font(.rafeHeadline)
                .foregroundStyle(RafeColor.textPrimary)
            Text("Rafe can't nudge you until notifications are allowed. You can change this anytime in Settings — reminders are still saved here.")
                .font(.rafeFootnote)
                .foregroundStyle(RafeColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            } label: {
                Label("Open Settings", systemImage: "gear")
                    .font(.rafeFootnote.weight(.semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, RafeSpacing.m)
                    .padding(.vertical, RafeSpacing.s)
                    .background(RafeColor.coral)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .rafeCard()
    }

    // MARK: - Rows

    @ViewBuilder
    private func reminderIcon(_ reminder: MealReminder) -> some View {
        if reminder.isBuiltIn,
           let kind = MealSlotGlyph.Kind(rawValue: reminder.title.lowercased()) {
            MealSlotGlyph(kind: kind, color: iconColor(for: reminder.accent))
                .frame(width: 20, height: 20)
        } else {
            Image(systemName: reminder.iconName)
                .font(.title3)
                .foregroundStyle(iconColor(for: reminder.accent))
        }
    }

    private func reminderRow(_ reminder: MealReminder) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: RafeSpacing.m) {
                reminderIcon(reminder)
                    .frame(width: 44, height: 44)
                    .background(chipBackground(for: reminder.accent))
                    .clipShape(Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(reminder.title)
                        .font(.rafeCardTitle)
                        .foregroundStyle(RafeColor.textPrimary)
                    Text(reminder.isEnabled ? reminder.timeText : "No reminder set")
                        .font(.rafeFootnote)
                        .foregroundStyle(RafeColor.textSecondary)
                        .monospacedDigit()
                }

                Spacer(minLength: RafeSpacing.s)

                Toggle("", isOn: toggleBinding(for: reminder))
                    .tint(RafeColor.coral)
                    .labelsHidden()
                    .accessibilityLabel(Text("\(reminder.title) reminder"))

                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        expandedReminderID = expandedReminderID == reminder.id ? nil : reminder.id
                    }
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(RafeColor.textSecondary)
                        .rotationEffect(.degrees(expandedReminderID == reminder.id ? 90 : 0))
                }
                .accessibilityLabel(Text("Change time for \(reminder.title)"))
            }

            if expandedReminderID == reminder.id {
                VStack(spacing: RafeSpacing.s) {
                    DatePicker(
                        "Time",
                        selection: Binding(
                            get: { reminder.date },
                            set: { newValue in
                                reminder.setTime(newValue)
                                if reminder.isEnabled {
                                    ReminderScheduler.schedule(reminder)
                                }
                            }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                    .datePickerStyle(.wheel)
                    .labelsHidden()

                    if !reminder.isBuiltIn {
                        Button(role: .destructive) {
                            withAnimation(.easeInOut(duration: 0.25)) {
                                delete(reminder)
                            }
                        } label: {
                            Label("Delete reminder", systemImage: "trash")
                                .font(.rafeFootnote.weight(.semibold))
                                .foregroundStyle(RafeColor.coral)
                        }
                    }
                }
                .padding(.top, RafeSpacing.xs)
            }
        }
        .rafeCard()
        .animation(.easeInOut(duration: 0.25), value: expandedReminderID == reminder.id)
    }

    private func toggleBinding(for reminder: MealReminder) -> Binding<Bool> {
        Binding(
            get: { reminder.isEnabled },
            set: { enabled in
                Task { await setEnabled(reminder, enabled: enabled) }
            }
        )
    }

    private func iconColor(for accent: MealReminder.Accent) -> Color {
        switch accent {
        case .coral: RafeColor.coral
        case .sage: RafeColor.sage
        case .plum: RafeColor.textPrimary
        }
    }

    private func chipBackground(for accent: MealReminder.Accent) -> Color {
        switch accent {
        case .coral: RafeColor.coralSoft
        case .sage: RafeColor.sageSoft
        case .plum: RafeColor.plumSoft
        }
    }

    // MARK: - Add button

    private var addButton: some View {
        HStack {
            Button {
                isAddPresented = true
            } label: {
                HStack(spacing: RafeSpacing.s) {
                    Text("Add reminder").lineLimit(1).minimumScaleFactor(0.8)
                    Image(systemName: "chevron.forward")
                }
                .font(.rafeHeadline)
                .foregroundStyle(Color.white)
                .padding(.horizontal, RafeSpacing.xl)
                .padding(.vertical, RafeSpacing.m)
                .background(RafeColor.coral)
                .clipShape(Capsule())
                .shadow(color: RafeColor.coral.opacity(0.25), radius: 10, y: 4)
            }
            .accessibilityLabel(Text("Add reminder"))

            Spacer()
        }
    }

    // MARK: - Permission and scheduling

    @MainActor
    private func setEnabled(_ reminder: MealReminder, enabled: Bool) async {
        if !enabled {
            reminder.isEnabled = false
            ReminderScheduler.cancel(reminder.id)
            return
        }

        switch await ReminderScheduler.authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            reminder.isEnabled = true
            ReminderScheduler.schedule(reminder)
        case .notDetermined:
            // First enable: explain the purpose, then the system prompt
            // appears only after the user agrees to hear it.
            pendingEnableReminderID = reminder.id
            isPermissionPrimerPresented = true
        default:
            reminder.isEnabled = false
            await refreshPermissionStatus()
        }
    }

    @MainActor
    private func confirmPermissionPrimer() async {
        guard let id = pendingEnableReminderID else { return }
        pendingEnableReminderID = nil
        guard let reminder = reminders.first(where: { $0.id == id }) else { return }

        let granted = await ReminderScheduler.requestAuthorization()
        await refreshPermissionStatus()

        if granted {
            reminder.isEnabled = true
            ReminderScheduler.schedule(reminder)
        }
        // A denial leaves the toggle off; the banner explains next steps.
    }

    @MainActor
    private func refreshPermissionStatus() async {
        permissionStatus = await ReminderScheduler.authorizationStatus()
    }

    // MARK: - Persistence

    private func seedIfNeeded() {
        guard reminders.isEmpty else { return }
        for reminder in MealReminder.seedDefaults() {
            modelContext.insert(reminder)
        }
    }

    private func delete(_ reminder: MealReminder) {
        ReminderScheduler.cancel(reminder.id)
        if expandedReminderID == reminder.id {
            expandedReminderID = nil
        }
        modelContext.delete(reminder)
    }
}

// MARK: - Add reminder flow

/// The add-reminder sheet: name, icon and time. The new reminder starts
/// enabled; the parent runs the permission flow for it.
struct AddReminderSheet: View {

    var onAdd: (MealReminder) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var selectedIcon = "fork.knife"
    @State private var time = Calendar.current.date(from: DateComponents(hour: 10, minute: 0)) ?? .now

    private let iconOptions: [(symbol: String, accent: MealReminder.Accent)] = [
        ("fork.knife", .coral),
        ("cup.and.saucer", .sage),
        ("carrot", .sage),
        ("leaf", .sage),
        ("birthday.cake", .plum),
        ("moon.stars", .plum)
    ]

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            RafeBottomSheetHeader(
                title: "New reminder",
                subtitle: "A gentle daily nudge to log a meal.",
                onClose: { dismiss() }
            )

            ScrollView {
                VStack(alignment: .leading, spacing: RafeSpacing.l) {
                    VStack(alignment: .leading, spacing: RafeSpacing.s) {
                        Text("Name")
                            .font(.rafeFootnote.weight(.semibold))
                            .foregroundStyle(RafeColor.textSecondary)
                        TextField("e.g. Morning snack", text: $title)
                            .font(.rafeBody)
                            .padding(RafeSpacing.m)
                            .background(RafeColor.background)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16)
                                    .stroke(RafeColor.border, lineWidth: 1)
                            )
                    }

                    VStack(alignment: .leading, spacing: RafeSpacing.s) {
                        Text("Icon")
                            .font(.rafeFootnote.weight(.semibold))
                            .foregroundStyle(RafeColor.textSecondary)
                        HStack(spacing: RafeSpacing.s) {
                            ForEach(iconOptions, id: \.symbol) { option in
                                Button {
                                    selectedIcon = option.symbol
                                } label: {
                                    Image(systemName: option.symbol)
                                        .font(.body)
                                        .foregroundStyle(
                                            selectedIcon == option.symbol ? RafeColor.coral : RafeColor.textSecondary
                                        )
                                        .frame(width: 44, height: 44)
                                        .background(
                                            selectedIcon == option.symbol ? RafeColor.coralSoft : RafeColor.sageSoft
                                        )
                                        .clipShape(Circle())
                                        .overlay(
                                            Circle().stroke(
                                                selectedIcon == option.symbol ? RafeColor.coral : RafeColor.border,
                                                lineWidth: selectedIcon == option.symbol ? 1.5 : 1
                                            )
                                        )
                                }
                                .accessibilityLabel(Text("Icon \(option.symbol)"))
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: RafeSpacing.s) {
                        Text("Time")
                            .font(.rafeFootnote.weight(.semibold))
                            .foregroundStyle(RafeColor.textSecondary)
                        DatePicker(
                            "Time",
                            selection: $time,
                            displayedComponents: .hourAndMinute
                        )
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                    }

                    RafePrimaryButton(title: "Add reminder") {
                        save()
                    }
                    .disabled(trimmedTitle.isEmpty)
                }
                .padding(.horizontal, RafeSpacing.l)
                .padding(.bottom, RafeSpacing.l)
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    private func save() {
        let components = Calendar.current.dateComponents([.hour, .minute], from: time)
        let accent = iconOptions.first { $0.symbol == selectedIcon }?.accent ?? .sage
        let reminder = MealReminder(
            title: trimmedTitle,
            iconName: selectedIcon,
            accent: accent,
            hour: components.hour ?? 10,
            minute: components.minute ?? 0,
            isEnabled: true,
            sortOrder: 0
        )
        onAdd(reminder)
        dismiss()
    }
}
