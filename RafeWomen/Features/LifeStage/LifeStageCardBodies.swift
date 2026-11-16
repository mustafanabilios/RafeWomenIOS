//
//  LifeStageCardBodies.swift
//  RafeWomen
//
//  Bodies for the life-stage mini-app cards. Part 3 filled the cycle
//  body with the real mini period tracker; pregnancy and nursing keep
//  their placeholders until Parts 4 and 5.
//

import SwiftUI
import UIKit
import SwiftData

// MARK: - Cycle card (mini period tracker)

/// The real cycle body: wheel, phase, next-period estimate, insight,
/// focus chips and inline period logging. All numbers come from
/// CycleCardViewModel/CycleEngine, all phase copy from the clinical
/// config. No ovulation, no fertile window, no red anywhere.
struct CycleCardBody: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Injected by previews and tests; the running app builds the model
    /// from the environment's persistent repository on first appearance.
    @State private var model: CycleCardViewModel?

    init(model: CycleCardViewModel? = nil) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                Color.clear.frame(height: 1)
                    .onAppear {
                        model = CycleCardViewModel(
                            repository: PersistentLifeStageRepository(modelContext: modelContext),
                            now: .now
                        )
                    }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .lifeStageDataDidChange)) { _ in
            model?.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            model?.updateNow(.now)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            model?.updateNow(.now)
        }
        .sensoryFeedback(trigger: model?.saveFeedbackCounter ?? 0) { _, _ in
            RafeFeedback.isEnabled ? .success : nil
        }
    }

    private func content(_ model: CycleCardViewModel) -> some View {
        let snapshot = model.snapshot
        return VStack(alignment: .leading, spacing: 0) {
            // Row 1 — wheel and details.
            HStack(alignment: .center, spacing: 16) {
                CycleWheel(model: model)
                rightColumn(model)
                    .padding(.trailing, 34) // menu button clearance
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if snapshot.hasData {
                Divider()
                    .overlay(Theme.hairline)
                    .padding(.top, 16)

                if let insight = model.phaseInsightText {
                    Text(insight)
                        .font(.footnote)
                        .lineSpacing(4)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.top, 14)
                }

                if !model.phaseChips.isEmpty {
                    WrappingChipsRow(chips: model.phaseChips)
                        .padding(.top, 10)
                }
            }

            // Logging panel or the primary button.
            if model.isLogging {
                logPanel(model)
                    .padding(.top, 16)
            } else {
                logButton
                    .padding(.top, 16)
            }

            if model.showsSavedStatus {
                savedStatusLine(model)
                    .padding(.top, 12)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.snapshot)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.isLogging)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.showsSavedStatus)
    }

    // MARK: Right column

    @ViewBuilder
    private func rightColumn(_ model: CycleCardViewModel) -> some View {
        let snapshot = model.snapshot
        VStack(alignment: .leading, spacing: 6) {
            if snapshot.hasData {
                if let phaseName = model.phaseName {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(phaseName)
                            .font(.homeSerif(.title2, .bold))
                            .foregroundStyle(Theme.textPrimary)
                        Text("phase")
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                if let headline = model.nextPeriodHeadline {
                    Text(headline)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let detail = model.nextPeriodDetail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let lastLine = model.lastPeriodLine {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(Theme.petal)
                            .frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Theme.trackEdge, lineWidth: 1))
                        Text(lastLine)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                Text("Start your cycle tracker")
                    .font(.homeSerif(.title2, .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("Log the first day of your last period and Rafe will show where you are in your cycle.")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Cycle wheel

    /// One rounded bar per cycle day around a circle, first day at the
    /// top. Today is a larger accent bar; period days are Petal; the
    /// rest before today are accent; future days are track. Petal and
    /// track bars get a 1pt trackEdge outline (clear in dark mode).
    private struct CycleWheel: View {
        let model: CycleCardViewModel

        var body: some View {
            let snapshot = model.snapshot
            ZStack {
                ForEach(0..<snapshot.cycleLength, id: \.self) { index in
                    tick(index: index, snapshot: snapshot)
                }

                VStack(spacing: 1) {
                    Text("DAY")
                        .font(.caption2.weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.textSecondary)
                    Text(model.dayOfCycleText)
                        .font(.homeSerif(.largeTitle, .bold))
                        .foregroundStyle(Theme.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text("of \(snapshot.cycleLength)")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                }
            }
            .frame(width: 112, height: 112)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(model.wheelAccessibilityLabel))
        }

        private func tick(index: Int, snapshot: CycleSnapshot) -> some View {
            let isToday = snapshot.hasData
                && index + 1 == snapshot.dayOfCycle
                && snapshot.dayOfCycle <= snapshot.cycleLength
            let state = model.wheelTickStates[index]
            let fill: Color
            let needsEdge: Bool
            switch state {
            case .period:
                fill = Theme.petal
                needsEdge = true
            case .today, .passed:
                fill = Theme.accent
                needsEdge = false
            case .future:
                fill = Theme.track
                needsEdge = true
            }

            return RoundedRectangle(cornerRadius: 3, style: .continuous)
                .fill(fill)
                .frame(width: isToday ? 6 : 4, height: isToday ? 17 : 11)
                .overlay {
                    if needsEdge {
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .stroke(Theme.trackEdge, lineWidth: 1)
                    }
                }
                .offset(y: -44)
                .rotationEffect(.degrees(Double(index) * 360.0 / Double(max(snapshot.cycleLength, 1))))
        }
    }

    // MARK: Primary button

    private var logButton: some View {
        Button {
            model?.beginLogging()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "drop")
                    .font(.system(size: 19, weight: .semibold))
                Text("Log period start")
                    .font(.callout.weight(.bold))
            }
            .foregroundStyle(Theme.onPrimary)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Theme.primaryFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(RafePillButtonStyle())
        .accessibilityLabel(Text("Log period start"))
    }

    // MARK: Logging panel

    private func logPanel(_ model: CycleCardViewModel) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("When did your period start?")
                .font(.footnote.weight(.bold))
                .foregroundStyle(Theme.textPrimary)

            WrappingLayout(spacing: 8) {
                choiceCapsule(model, title: "Today", choice: .today)
                choiceCapsule(model, title: "Yesterday", choice: .yesterday)
                choiceCapsule(model, title: "2 days ago", choice: .twoDaysAgo)
                choiceCapsule(model, title: "Other date", choice: .other)
            }

            if model.selectedChoice == .other {
                DatePicker(
                    "",
                    selection: Binding(
                        get: { model.otherDate },
                        set: { model.otherDate = $0 }
                    ),
                    in: model.otherDateRange,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
                .tint(Theme.accent)
                .accessibilityLabel(Text("Period start date"))
            }

            if let conflict = model.pendingConflict {
                Text("That is very close to your last period start (\(model.shortDayString(conflict.existingStart))). Replace it instead?")
                    .font(.footnote)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        model.confirmReplace()
                    } label: {
                        Text("Replace")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Theme.onPetal)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Theme.petal, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(RafePillButtonStyle())

                    Button {
                        model.addAnyway()
                    } label: {
                        Text("Add anyway")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(Theme.textPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().stroke(Theme.hairline, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(RafePillButtonStyle())
                }
            }

            HStack(spacing: 10) {
                Button {
                    model.cancelLogging()
                } label: {
                    Text("Cancel")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(
                            Capsule().fill(Theme.surface)
                                .overlay(Capsule().stroke(Theme.hairline, lineWidth: 1))
                        )
                        .contentShape(Capsule())
                }
                .buttonStyle(RafePillButtonStyle())
                .layoutPriority(1)

                Button {
                    _ = model.attemptSave()
                } label: {
                    Text("Save")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.onPrimary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.primaryFill, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(RafePillButtonStyle())
                .layoutPriority(2)
            }
        }
        .padding(14)
        .background(
            Theme.surfaceInset,
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
    }

    private func choiceCapsule(
        _ model: CycleCardViewModel,
        title: String,
        choice: CycleCardViewModel.LogChoice
    ) -> some View {
        let isSelected = model.selectedChoice == choice
        return Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                model.selectedChoice = choice
            }
        } label: {
            Text(title)
                .font(.footnote.weight(.bold))
                .foregroundStyle(isSelected ? Theme.onPetal : Theme.textPrimary)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background {
                    Capsule()
                        .fill(isSelected ? Theme.petal : Theme.surface)
                        .overlay {
                            if !isSelected {
                                Capsule().stroke(Theme.hairline, lineWidth: 1)
                            }
                        }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: Saved status line

    private func savedStatusLine(_ model: CycleCardViewModel) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.accent)
            Text("Saved. Your next-period estimate is updated.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                model.undoLastSave()
            } label: {
                Text("Undo")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            .accessibilityLabel(Text("Undo the last saved period"))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Saved. Your next-period estimate is updated."))
        .onAppear {
            // Announced to VoiceOver when the status line appears.
            UIAccessibility.post(
                notification: .announcement,
                argument: "Saved. Your next-period estimate is updated."
            )
        }
    }
}

// MARK: - Wrapping chips and layout

/// A simple flow layout: subviews wrap onto new rows, 8pt gaps.
private struct WrappingLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var lineWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if lineWidth > 0, lineWidth + spacing + size.width > maxWidth {
                totalHeight += rowHeight + spacing
                lineWidth = 0
                rowHeight = 0
            }
            lineWidth += (lineWidth > 0 ? spacing : 0) + size.width
            rowHeight = max(rowHeight, size.height)
        }
        totalHeight += rowHeight
        return CGSize(width: maxWidth == .infinity ? lineWidth : maxWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: .unspecified)
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

/// The phase's focus chips — educational labels, not tappable.
private struct WrappingChipsRow: View {
    let chips: [String]

    var body: some View {
        WrappingLayout(spacing: 8) {
            ForEach(chips, id: \.self) { chip in
                Text(chip)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 30)
                    .background(Theme.surfaceInset, in: Capsule())
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Pregnancy card (week overview with slider)

/// The real pregnancy body: header with trimester badge, a preview-only
/// week slider, the baby-size row, trimester focus chips and the
/// per-day prenatal vitamin flag. Nothing here is medical advice.
struct PregnancyCardBody: View {

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Injected by previews and tests; the running app builds the model
    /// from the environment's persistent repository on first appearance.
    @State private var model: PregnancyCardViewModel?

    init(model: PregnancyCardViewModel? = nil) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                Color.clear.frame(height: 1)
                    .onAppear {
                        model = PregnancyCardViewModel(
                            repository: PersistentLifeStageRepository(modelContext: modelContext),
                            now: .now
                        )
                    }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .lifeStageDataDidChange)) { _ in
            model?.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            model?.updateNow(.now)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            model?.updateNow(.now)
        }
        .sensoryFeedback(trigger: model?.vitaminFeedbackCounter ?? 0) { _, _ in
            RafeFeedback.isEnabled ? .impact(weight: .light) : nil
        }
    }

    private func content(_ model: PregnancyCardViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.hasDueDate {
                header(model)
                WeekSlider(
                    week: model.displayedWeek,
                    onChange: { newValue in
                        if reduceMotion {
                            model.previewWeek = newValue
                        } else {
                            withAnimation(.easeInOut(duration: 0.15)) {
                                model.previewWeek = newValue
                            }
                        }
                    },
                    reduceMotion: reduceMotion
                )
                .padding(.top, 14)

                babySizeRow(model)
                    .padding(.top, 12)

                Divider()
                    .overlay(Theme.hairline)
                    .padding(.top, 14)

                Text("FOCUS THIS TRIMESTER")
                    .font(.caption2.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.top, 14)

                if !model.focusChips.isEmpty {
                    WrappingChipsRow(chips: model.focusChips)
                        .padding(.top, 10)
                }

                vitaminRow(model)
                    .padding(.top, 14)

                if model.isPastDue {
                    arrivedButton
                        .padding(.top, 12)
                }
            } else {
                emptyState
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.vitaminTakenToday)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.previewWeek)
    }

    // MARK: Header

    private func header(_ model: PregnancyCardViewModel) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Week")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                Text("\(model.displayedWeek)")
                    .font(.homeSerif(.largeTitle, .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                if let badge = model.trimesterBadge {
                    Text(badge)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.onPetal)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 26)
                        .background(Theme.petal, in: Capsule())
                }
            }
            .padding(.trailing, 40) // menu button clearance
            .frame(maxWidth: .infinity, alignment: .leading)

            if let subline = model.headerSubline {
                Text(subline)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Baby size

    private func babySizeRow(_ model: PregnancyCardViewModel) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(Theme.petal)
                .frame(width: 36, height: 36)
                .overlay {
                    Image(systemName: "leaf")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.onPetal)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text("Baby is about the size of **\(model.babySizeText ?? "")**")
                    .font(.footnote)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = model.babySizeDetail {
                    Text("\(detail) · typical average")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Prenatal vitamin row

    private func vitaminRow(_ model: PregnancyCardViewModel) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Theme.butter)
                .frame(width: 36, height: 36)
                .overlay {
                    Image(systemName: "pill.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.onSupport)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text("Prenatal vitamin")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                Text(model.vitaminTakenToday ? "Taken today" : "Not taken yet")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityHidden(true)
            Spacer(minLength: 0)
            Toggle("", isOn: Binding(
                get: { model.vitaminTakenToday },
                set: { model.setVitamin($0) }
            ))
            .tint(Theme.accent)
            .labelsHidden()
            .accessibilityLabel(Text("Prenatal vitamin"))
            .accessibilityValue(Text(model.vitaminTakenToday ? "Taken today" : "Not taken yet"))
        }
        .padding(EdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 10))
        .frame(minHeight: 56)
        .background(
            Theme.surfaceInset,
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
    }

    // MARK: States

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Add your due date")
                .font(.homeSerif(.title2, .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("Rafe will show your week and what matters most right now.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            RafePrimaryButton(title: "Add due date") {
                NotificationCenter.default.post(name: .lifeStageRequestDueDateEdit, object: nil)
            }
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var arrivedButton: some View {
        Button {
            NotificationCenter.default.post(name: .lifeStageRequestStageSwitch, object: nil)
        } label: {
            Text("Has your baby arrived?")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Week slider

/// A preview-only pregnancy week slider. Range 1...40 with integer
/// steps; dragging anywhere on the control moves the knob.
private struct WeekSlider: View {
    let week: Int
    let onChange: (Int) -> Void
    var reduceMotion: Bool

    private let weekRange = 1...40
    private let firstDividerFraction: CGFloat = (13.5 - 1) / 39
    private let secondDividerFraction: CGFloat = (27.5 - 1) / 39

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            VStack(spacing: 4) {
                track(width: width)
                trimesterLabels(width: width)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let newWeek = week(atX: value.location.x, width: width)
                        if newWeek != week {
                            onChange(newWeek)
                        }
                    }
            )
        }
        .frame(height: 48)
        .frame(minHeight: 44)
        .sensoryFeedback(trigger: week) { _, _ in
            RafeFeedback.isEnabled ? .selection : nil
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Pregnancy week"))
        .accessibilityValue(Text("Week \(week)"))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment:
                onChange(min(week + 1, weekRange.upperBound))
            case .decrement:
                onChange(max(week - 1, weekRange.lowerBound))
            @unknown default:
                break
            }
        }
    }

    private func track(width: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            // Track
            Capsule()
                .fill(Theme.track)
                .overlay(Capsule().stroke(Theme.trackEdge, lineWidth: 1))
                .frame(height: 8)
            // Fill up to the knob centre
            Capsule()
                .fill(Theme.accent)
                .frame(width: max(knobX(width: width), 8), height: 8)
            // Trimester dividers
            ForEach([firstDividerFraction, secondDividerFraction], id: \.self) { fraction in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Theme.surface)
                    .frame(width: 3, height: 8)
                    .offset(x: fraction * width - 1.5)
            }
            // Knob
            Circle()
                .fill(Theme.surfaceInset)
                .overlay(Circle().stroke(Theme.accent, lineWidth: 3))
                .frame(width: 28, height: 28)
                .shadow(color: Theme.shadow, radius: 4, y: 2)
                .overlay {
                    Text("\(week)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
                .offset(x: knobX(width: width) - 14)
        }
        .frame(height: 28)
    }

    private func trimesterLabels(width: CGFloat) -> some View {
        let active = LifeStageClinicalConfig.Pregnancy.trimester(forWeek: week)
        return HStack(spacing: 0) {
            trimesterLabel("1st", isActive: active == .first)
                .frame(width: width * 13 / 40, alignment: .leading)
            trimesterLabel("2nd", isActive: active == .second)
                .frame(width: width * 14 / 40, alignment: .center)
            trimesterLabel("3rd", isActive: active == .third)
                .frame(width: width * 13 / 40, alignment: .trailing)
        }
    }

    private func trimesterLabel(_ text: String, isActive: Bool) -> some View {
        Text(text)
            .font(.caption2.weight(isActive ? .bold : .regular))
            .foregroundStyle(isActive ? Theme.textPrimary : Theme.textSecondary)
    }

    private func fractionX(_ fraction: CGFloat, width: CGFloat) -> CGFloat {
        min(max(fraction, 0), 1) * width
    }

    private func knobX(width: CGFloat) -> CGFloat {
        fractionX(CGFloat(week - 1) / 39.0, width: width)
    }

    private func week(atX x: CGFloat, width: CGFloat) -> Int {
        guard width > 0 else { return week }
        let fraction = min(max(x / width, 0), 1)
        return min(max(Int((fraction * 39).rounded()) + 1, weekRange.lowerBound), weekRange.upperBound)
    }
}

/// Placeholder body — Part 5 fills this with the nursing mini-app card.
struct NursingCardBody: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model: NursingCardViewModel?

    init(model: NursingCardViewModel? = nil) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            if let model {
                content(model)
            } else {
                Color.clear.frame(height: 1)
                    .onAppear {
                        model = NursingCardViewModel(
                            repository: PersistentLifeStageRepository(modelContext: modelContext),
                            waterRepository: WaterRepository(modelContext: modelContext),
                            now: .now
                        )
                    }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .lifeStageDataDidChange)) { _ in
            model?.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            model?.updateNow(.now)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            model?.updateNow(.now)
        }
        .sensoryFeedback(trigger: model?.waterFeedbackCounter ?? 0) { _, _ in
            RafeFeedback.isEnabled ? .impact(weight: .light) : nil
        }
    }
}

// MARK: - Previews

private enum CyclePreview {
    static let now = day(2026, 10, 13)

    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    static func model(logs: [Date], now: Date = now) -> CycleCardViewModel {
        let repo = InMemoryLifeStageRepository()
        logs.forEach { repo.logPeriodStart(on: $0) }
        return CycleCardViewModel(repository: repo, now: now)
    }

    /// Day 22 — luteal, next period Oct 20.
    static var sample: CycleCardViewModel { model(logs: [day(2026, 9, 22)]) }
    /// Day 3 — menstrual.
    static var periodDays: CycleCardViewModel { model(logs: [day(2026, 10, 11)]) }
    /// Day 15 — mid-cycle.
    static var midCycle: CycleCardViewModel { model(logs: [day(2026, 9, 29)]) }
    /// Day 31 — three days later than usual.
    static var late: CycleCardViewModel { model(logs: [day(2026, 9, 13)]) }
    static var empty: CycleCardViewModel { model(logs: []) }
}

private func CycleCardPreview(_ model: CycleCardViewModel) -> some View {
    LifeStageCard(stage: .cycle, profile: nil) {
        CycleCardBody(model: model)
    }
}

#Preview("Cycle card, sample") {
    CycleCardPreview(CyclePreview.sample)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Cycle card, period days") {
    CycleCardPreview(CyclePreview.periodDays)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Cycle card, mid-cycle") {
    CycleCardPreview(CyclePreview.midCycle)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Cycle card, late") {
    CycleCardPreview(CyclePreview.late)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Cycle card, empty") {
    CycleCardPreview(CyclePreview.empty)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Cycle card, sample, dark") {
    CycleCardPreview(CyclePreview.sample)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .environment(\.colorScheme, .dark)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Cycle card, sample, AX3") {
    CycleCardPreview(CyclePreview.sample)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .environment(\.dynamicTypeSize, .accessibility3)
        .modelContainer(try! SampleData.makePreviewContainer())
}


// MARK: - Pregnancy previews

private enum PregnancyPreview {
    static let now = day(2026, 10, 13)

    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    static func model(dueDate: Date?, previewWeek: Int? = nil) -> PregnancyCardViewModel {
        let repo = InMemoryLifeStageRepository()
        if let dueDate {
            var settings = repo.pregnancySettings()
            settings.dueDate = dueDate
            repo.savePregnancySettings(settings)
        }
        let model = PregnancyCardViewModel(repository: repo, now: now)
        model.previewWeek = previewWeek
        return model
    }

    /// Due 2027-01-31 on 2026-10-13 — week 24.
    static var sample: PregnancyCardViewModel { model(dueDate: day(2027, 1, 31)) }
    static var week8: PregnancyCardViewModel { model(dueDate: now.addingTimeInterval(224 * 86_400)) }
    static var week38: PregnancyCardViewModel { model(dueDate: now.addingTimeInterval(42 * 86_400)) }
    static var previewing28: PregnancyCardViewModel { model(dueDate: day(2027, 1, 31), previewWeek: 28) }
    static var empty: PregnancyCardViewModel { model(dueDate: nil) }
    static var pastDue: PregnancyCardViewModel { model(dueDate: day(2026, 10, 3)) }
}

private func PregnancyCardPreview(_ model: PregnancyCardViewModel) -> some View {
    LifeStageCard(stage: .pregnant, profile: nil) {
        PregnancyCardBody(model: model)
    }
}

#Preview("Pregnancy card, week 8") {
    PregnancyCardPreview(PregnancyPreview.week8)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Pregnancy card, week 24") {
    PregnancyCardPreview(PregnancyPreview.sample)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Pregnancy card, week 38") {
    PregnancyCardPreview(PregnancyPreview.week38)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Pregnancy card, previewing week 28") {
    PregnancyCardPreview(PregnancyPreview.previewing28)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Pregnancy card, empty") {
    PregnancyCardPreview(PregnancyPreview.empty)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Pregnancy card, past due") {
    PregnancyCardPreview(PregnancyPreview.pastDue)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Pregnancy card, sample, dark") {
    PregnancyCardPreview(PregnancyPreview.sample)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .environment(\.colorScheme, .dark)
        .modelContainer(try! SampleData.makePreviewContainer())
}

#Preview("Pregnancy card, sample, AX3") {
    PregnancyCardPreview(PregnancyPreview.sample)
        .padding(Theme.screenPadding)
        .background(Theme.background)
        .environment(\.dynamicTypeSize, .accessibility3)
        .modelContainer(try! SampleData.makePreviewContainer())
}
// MARK: - Nursing card

extension NursingCardBody {

    @ViewBuilder
    func content(_ model: NursingCardViewModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.hasBirthDate {
                header(model)
                NursingProgressTrack(model: model)
                    .padding(.top, 14)
                calorieNote(model)
                    .padding(.top, 14)
                Divider().overlay(Theme.hairline)
                    .padding(.top, 14)
                focusSection(model)
                    .padding(.top, 14)
                waterRow(model)
                    .padding(.top, 14)
            } else {
                emptyState(model)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.displayedGlasses)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.hasBirthDate)
    }

    @ViewBuilder
    private func header(_ model: NursingCardViewModel) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(LifeStageClinicalConfig.Nursing.ageCaption)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(model.ageWeeks)")
                    .font(.homeSerif(.largeTitle, .bold))
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                Text("weeks")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(.trailing, 40)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(model.ageAccessibilityLabel))
            if let subtitle = model.subtitle {
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
    @ViewBuilder
    private func calorieNote(_ model: NursingCardViewModel) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(Theme.petal)
                .frame(width: 36, height: 36)
                .overlay {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.onPetal)
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(model.calorieNoteTitle)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(model.calorieNoteSub)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func focusSection(_ model: NursingCardViewModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(LifeStageClinicalConfig.Nursing.focusCaption)
                .font(.caption2.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(Theme.textSecondary)
            WrappingChipsRow(chips: model.focusChips)
        }
    }
@ViewBuilder
    private func waterRow(_ model: NursingCardViewModel) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Circle()
                .fill(Theme.aquaMist)
                .frame(width: 36, height: 36)
                .overlay {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.onSupport)
                }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("Water")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.glassesValue)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                        .monospacedDigit()
                }
                waterDrops(model)
            }
            Spacer(minLength: 8)
            addGlassButton(model)
        }
        .padding(EdgeInsets(top: 8, leading: 14, bottom: 8, trailing: 10))
        .frame(minHeight: 56)
        .background(Theme.surfaceInset, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @ViewBuilder
    private func waterDrops(_ model: NursingCardViewModel) -> some View {
        let dropCount = min(model.waterGoalGlasses, 12)
        if dropCount > 0 {
            HStack(spacing: 5) {
                ForEach(0..<dropCount, id: \.self) { index in
                    let isFilled = index < model.displayedGlasses
                    Circle()
                        .fill(isFilled ? Theme.aquaMist : .clear)
                        .overlay {
                            if isFilled {
                                Circle().fill(Theme.aquaMist)
                            } else {
                                Circle().stroke(Theme.track, lineWidth: 1.5)
                            }
                        }
                        .frame(width: 12, height: 12)
                        .scaleEffect(isFilled ? 1 : 0.7)
                        .opacity(isFilled ? 1 : 0.9)
                }
            }
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6), value: model.displayedGlasses)
            .accessibilityHidden(true)
        }
    }
@ViewBuilder
    private func addGlassButton(_ model: NursingCardViewModel) -> some View {
        Button {
            let before = model.displayedGlasses
            model.addGlass()
            if model.displayedGlasses != before {
                UIAccessibility.post(notification: .announcement, argument: model.addAnnouncement)
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.onPrimary)
                .frame(width: 44, height: 44)
                .background(Theme.primaryFill, in: Circle())
                .opacity(model.canAddGlass ? 1 : 0.4)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!model.canAddGlass)
        .accessibilityLabel(Text("Add a glass of water"))
        .contextMenu {
            Button(role: .destructive) {
                model.removeGlass()
            } label: {
                Label("Remove a glass", systemImage: "minus")
            }
        }
    }

    @ViewBuilder
    private func emptyState(_ model: NursingCardViewModel) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Add your baby's birth date")
                .font(.homeSerif(.title2, .bold))
                .foregroundStyle(Theme.textPrimary)
            Text("Rafe will show how old your baby is and adjust your daily needs.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            RafePrimaryButton(title: "Add birth date") {
                NotificationCenter.default.post(name: .lifeStageRequestBirthDateEdit, object: nil)
            }
            .padding(.top, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.trailing, 40)
    }
}
// MARK: - Nursing progress track (display only)

private struct NursingProgressTrack: View {
    let model: NursingCardViewModel

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            VStack(spacing: 6) {
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Theme.track)
                        .overlay(Capsule().stroke(Theme.trackEdge, lineWidth: 1))
                        .frame(height: 8)
                    Capsule()
                        .fill(Theme.accent)
                        .frame(width: max(0, model.progress) * width, height: 8)
                    Circle()
                        .fill(Theme.surfaceInset)
                        .overlay(Circle().stroke(Theme.accent, lineWidth: 3))
                        .frame(width: 28, height: 28)
                        .shadow(color: Theme.shadow, radius: 4, y: 2)
                        .overlay {
                            Text("\(model.ageWeeks)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Theme.textPrimary)
                                .monospacedDigit()
                        }
                        .offset(x: max(0, min(model.progress, 1)) * width - 14)
                }
                .frame(height: 28)
                HStack(spacing: 0) {
                    ForEach(Array(model.milestoneLabels.enumerated()), id: \.offset) { index, label in
                        if index > 0 { Spacer() }
                        Text(label)
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
        .frame(height: 48)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(model.ageAccessibilityLabel))
    }
}
// MARK: - Nursing card previews

private enum NursingPreview {
    static let now = day(2026, 10, 13)
    static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }
    static func model(birth: Date?, glasses: Int = 0) -> NursingCardViewModel {
        let repo = InMemoryLifeStageRepository()
        if let birth {
            var settings = NursingSettingsRecord()
            settings.babyBirthDate = birth
            repo.saveNursingSettings(settings)
        }
        let container = try! ModelContainerFactory.makeInMemory()
        let water = WaterRepository(modelContext: ModelContext(container))
        for _ in 0..<glasses {
            try? water.add(LifeStageClinicalConfig.Nursing.waterGlassMilliliters, on: now)
        }
        return NursingCardViewModel(repository: repo, waterRepository: water, now: now)
    }
    static var threeWeeks: NursingCardViewModel { model(birth: day(2026, 9, 22)) }
    static var sample: NursingCardViewModel { model(birth: day(2026, 7, 21), glasses: 3) }
    static var thirtyWeeks: NursingCardViewModel { model(birth: day(2026, 3, 14)) }
    static var waterFull: NursingCardViewModel { model(birth: day(2026, 7, 21), glasses: 8) }
    static var empty: NursingCardViewModel { model(birth: nil) }
}

#Preview("Nursing card, 3 weeks and 12 weeks") {
    VStack(spacing: 16) {
        LifeStageCard(stage: .breastfeeding, profile: nil) {
            NursingCardBody(model: NursingPreview.threeWeeks)
        }
        LifeStageCard(stage: .breastfeeding, profile: nil) {
            NursingCardBody(model: NursingPreview.sample)
        }
    }
    .padding(Theme.screenPadding)
    .background(Theme.background)
}
#Preview("Nursing card, 30 weeks, full and empty") {
    VStack(spacing: 16) {
        LifeStageCard(stage: .breastfeeding, profile: nil) {
            NursingCardBody(model: NursingPreview.thirtyWeeks)
        }
        LifeStageCard(stage: .breastfeeding, profile: nil) {
            NursingCardBody(model: NursingPreview.waterFull)
        }
        LifeStageCard(stage: .breastfeeding, profile: nil) {
            NursingCardBody(model: NursingPreview.empty)
        }
    }
    .padding(Theme.screenPadding)
    .background(Theme.background)
}

#Preview("Nursing card, dark, AX3") {
    LifeStageCard(stage: .breastfeeding, profile: nil) {
        NursingCardBody(model: NursingPreview.sample)
    }
    .padding(Theme.screenPadding)
    .background(Theme.background)
    .environment(\.colorScheme, .dark)
    .environment(\.dynamicTypeSize, .accessibility3)
}