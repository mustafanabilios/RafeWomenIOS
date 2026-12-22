//
//  RemindersSheet.swift
//  RafeWomen
//
//  Rafe's notes: one switch, when they may come, what they may be about,
//  and how they sound. They follow her own meal times unless she places
//  times on the arc herself.
//

import SwiftData
import SwiftUI
import UserNotifications

struct RemindersSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @AppStorage(RafeNotes.mealKey) private var mealNotes = true
    @AppStorage(RafeNotes.morningKey) private var morningNotes = true
    @State private var memory = HabitMemory.shared
    @State private var denied = false
    @State private var asking = false
    @State private var turn = 0

    private var moments: [(slot: MealType, minute: Int)] {
        RafeNotePlanner.moments(habits: memory.snapshot, ownTimes: ownMinutes)
    }

    private var ownMinutes: [Int] {
        data.reminderTimes.map {
            let time = Calendar.current.dateComponents([.hour, .minute], from: $0)
            return (time.hour ?? 0) * 60 + (time.minute ?? 0)
        }
    }

    private var hasLearnedTimes: Bool { !memory.snapshot.slotMinutes.isEmpty }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                RafeSheetGrabber()
                    .frame(maxWidth: .infinity)
                Toggle(isOn: Binding(get: { data.remindersEnabled }, set: { enable($0) })) {
                    Text("Reminders")
                        .font(.themeSerif(size: 28, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }
                .tint(Theme.accent)
                .disabled(asking)
                .padding(.top, 14)

                Text("One a day at most, never the same words twice in a row.")
                    .font(.themeSerif(size: 17, weight: .medium, italic: true))
                    .foregroundStyle(Theme.accent)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)

                if denied { deniedNote.padding(.top, 14) }

                VStack(alignment: .leading, spacing: 0) {
                    example
                        .padding(.top, 20)
                    times
                        .padding(.top, 12)
                    Text("What they may be about")
                        .rafeEyebrow()
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 22)
                    topics
                        .padding(.top, 10)
                }
                .opacity(data.remindersEnabled ? 1 : 0.55)

                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "lock")
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                    Text("A note never names your stage, your cycle or what you ate.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .padding(.top, 18)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .background(Theme.background.ignoresSafeArea())
        .onChange(of: mealNotes) { _, _ in replan() }
        .onChange(of: morningNotes) { _, _ in replan() }
        .task {
            if data.remindersEnabled {
                let status = await ReminderScheduler.authorizationStatus()
                denied = status == .denied
            }
        }
    }

    // MARK: How they sound

    @ViewBuilder
    private var example: some View {
        if let words = RafeNotes.examples(RafeNotes.input(data: data, modelContext: modelContext), turn: turn) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    AfterLogFlower(petals: 5, size: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(words.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textPrimary)
                        Text(words.body)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                    .id(turn)
                    .transition(.opacity)
                }
                .accessibilityElement(children: .combine)
                Button {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { turn += 1 }
                } label: {
                    Text("Another one").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Theme.surfaceInset))
                }
                .buttonStyle(.rafePress)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(card)
        }
    }

    // MARK: When

    private var times: some View {
        VStack(alignment: .leading, spacing: 10) {
            NoteArc(moments: moments, onAdd: { add($0) }, onRemove: removeAction)
                .frame(height: 156)
            Text(timesLine)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !data.reminderTimes.isEmpty {
                Button {
                    data.reminderTimes = []
                    save()
                } label: {
                    Text("Follow my meals instead").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(Theme.surfaceInset))
                }
                .buttonStyle(.rafePress)
            }
        }
        .padding(16)
        .background(card)
    }

    private var timesLine: String {
        if !data.reminderTimes.isEmpty {
            return "Your own times. Each day uses one of them. Tap a flower to remove it."
        }
        return hasLearnedTimes
            ? "When you usually eat, from your last 14 days. Each day picks a different moment. Tap the arc to choose your own."
            : "Ordinary meal times until Rafe learns yours. Each day picks a different moment. Tap the arc to choose your own."
    }

    /// Only times she placed herself can be removed.
    private var removeAction: ((Int) -> Void)? {
        guard !data.reminderTimes.isEmpty else { return nil }
        return { minute in remove(at: minute) }
    }

    private func add(_ minute: Int) {
        guard !ownMinutes.contains(minute),
              let date = Calendar.current.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: .now) else { return }
        data.reminderTimes.append(date)
        RafeFeedback.haptic(.light(0.7))
        save()
    }

    private func remove(at minute: Int) {
        guard let index = ownMinutes.firstIndex(of: minute) else { return }
        data.reminderTimes.remove(at: index)
        save()
    }

    // MARK: What about

    private var topics: some View {
        VStack(spacing: 0) {
            topic("Your meals", "Near a mealtime. Quiet once you’ve logged.", $mealNotes)
            Rectangle().fill(Theme.hairline).frame(height: 1).padding(.horizontal, 16)
            topic("Yesterday’s flower", "Some mornings, after a day you logged.", $morningNotes)
        }
        .background(card)
    }

    private func topic(_ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.themeSerif(size: 18, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Theme.accent)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    // MARK: Shared pieces

    private var card: some View {
        RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Theme.surface)
    }

    private var deniedNote: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notifications are off for Rafe on this iPhone.")
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
            Button {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            } label: {
                Text("Open Settings").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Theme.surfaceInset))
            }
            .buttonStyle(.rafePress)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card)
    }

    private func enable(_ on: Bool) {
        guard on else {
            data.remindersEnabled = false
            RafeAnalytics.capture("notes_switched", ["on": false])
            save()
            return
        }
        asking = true
        Task {
            let allowed = await RafeNotes.allow()
            asking = false
            denied = !allowed
            data.remindersEnabled = allowed
            RafeAnalytics.capture("notes_switched", ["on": allowed, "from": "settings"])
            save()
        }
    }

    private func save() {
        data.persist()
        replan()
    }

    private func replan() {
        RafeNotes.replan(data: data, modelContext: modelContext)
    }
}

/// The day as an arc from 6 to 22, with a flower where a note may come.
private struct NoteArc: View {
    let moments: [(slot: MealType, minute: Int)]
    let onAdd: (Int) -> Void
    /// Nil while the times are Rafe's own reading of her days.
    let onRemove: ((Int) -> Void)?

    private static let first: CGFloat = 6 * 60
    private static let span: CGFloat = 16 * 60

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            ZStack {
                arc(in: size)
                    .stroke(Theme.track, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 8]))
                ground(in: size)
                    .fill(Theme.accent.opacity(0.12))
                ForEach(Array(moments.enumerated()), id: \.offset) { _, moment in
                    mark(moment.minute)
                        .position(point(for: moment.minute, in: size))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { location in
                let inset: CGFloat = 26
                let fraction = min(max((location.x - inset) / max(size.width - inset * 2, 1), 0), 1)
                // To the nearest quarter of an hour.
                let minute = Int(((Self.first + fraction * Self.span) / 15).rounded()) * 15
                onAdd(min(max(minute, 6 * 60), 21 * 60 + 45))
            }
        }
        .accessibilityElement(children: .contain)
    }

    private func mark(_ minute: Int) -> some View {
        Button { onRemove?(minute) } label: {
            VStack(spacing: 4) {
                AfterLogFlower(petals: 5, size: 28)
                Text(RafeClock.text(minute))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .fixedSize()
            }
            .frame(minWidth: 44, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(onRemove != nil)
        .accessibilityHint(Text(onRemove == nil ? "" : "Removes this time"))
    }

    /// A quadratic arc: the point at a time of day.
    private func point(for minute: Int, in size: CGSize) -> CGPoint {
        let t = min(max((CGFloat(minute) - Self.first) / Self.span, 0), 1)
        let base = size.height - 26
        let x = 26 + t * (size.width - 52)
        let y = base - 4 * t * (1 - t) * (base - 26)
        return CGPoint(x: x, y: y + 10)
    }

    private func arc(in size: CGSize) -> Path {
        Path { path in
            for step in 0...40 {
                let minute = Int(Self.first + Self.span * CGFloat(step) / 40)
                var next = point(for: minute, in: size)
                next.y -= 10
                if step == 0 { path.move(to: next) } else { path.addLine(to: next) }
            }
        }
    }

    private func ground(in size: CGSize) -> Path {
        Path { path in
            let base = size.height
            path.move(to: CGPoint(x: 0, y: base))
            path.addCurve(
                to: CGPoint(x: size.width, y: base),
                control1: CGPoint(x: size.width * 0.25, y: base - 24),
                control2: CGPoint(x: size.width * 0.72, y: base - 20)
            )
            path.closeSubpath()
        }
    }
}
