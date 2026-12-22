import SwiftUI
import PhotosUI
import UserNotifications
import UIKit

// MARK: Card — the avatar carousel

/// Six faces to choose from — five Rafe presets and her own photo — over the
/// name field, in one card. The chosen face is what Home and You both draw,
/// and the save button says what it will do before it does it.
struct CardEditor: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var name = ""
    @State private var selection: ProfileAvatarChoice? = nil
    @State private var original: ProfileAvatarChoice = .fallbackPreset
    @State private var customData: Data?
    @State private var customImage: UIImage?
    @State private var item: PhotosPickerItem?
    @State private var showPicker = false
    @State private var contentHeight: CGFloat = 520
    @State private var bottomInset: CGFloat = 0

    private let choices = ProfileAvatarChoice.allCases

    private var current: ProfileAvatarChoice { selection ?? original }
    private var index: Int { choices.firstIndex(of: current) ?? 0 }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasChanges: Bool {
        current != original || trimmedName != data.name || customData != data.avatarData
    }
    private var needsPhoto: Bool { current == .custom && customData == nil }

    var body: some View {
        SheetGrammar(question: "What shall Rafe call you?",
                     mark: .static(system: "person.crop.circle", tint: Color.rafeAccent)) { confirm in
            VStack(spacing: 14) {
                topRow
                carousel
                titleAndPhotoActions
                nameField
                primaryButton(confirm)
            }
        }
        .photosPicker(isPresented: $showPicker, selection: $item, matching: .images)
        .onAppear {
            name = data.name
            original = data.resolvedAvatar
            selection = original
            customData = data.avatarData
            customImage = ProfileAvatarImageCache.shared.image ?? data.avatarData.flatMap { UIImage(data: $0) }
            // The scroll view can lay out after the first assignment, so the
            // opening tile is asserted once more on the next runloop turn.
            DispatchQueue.main.async { selection = original }
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            newItem.loadTransferable(type: Data.self) { result in
                guard case .success(let originalData) = result,
                      let originalData,
                      let scaledData = Self.scaled(originalData) else { return }
                DispatchQueue.main.async {
                    customData = scaledData
                    customImage = UIImage(data: scaledData)?.preparingForDisplay()
                    withAnimation(.snappy) { selection = .custom }
                }
            }
        }
        .sensoryFeedback(trigger: selection) { _, _ in
            RafeFeedback.isEnabled ? .selection : nil
        }
        // The sheet is only as tall as the card. SheetGrammar is a scroll view,
        // so it is given its ideal height first, then the whole sheet content —
        // chrome, carousel, name field and button — becomes the detent.
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            guard height > 200 else { return }
            contentHeight = height
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .presentationDetents(sheetDetents)
    }

    private var sheetDetents: Set<PresentationDetent> {
        let needed = contentHeight + bottomInset
        return needed > windowHeight * 0.9 ? [.large] : [.height(needed)]
    }

    private var windowHeight: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen.bounds.height ?? .greatestFiniteMagnitude
    }

    // MARK: Top row

    private var topRow: some View {
        ZStack {
            HStack(spacing: 0) {
                Text(String(format: "%02d", index + 1))
                    .font(.subheadline.monospacedDigit().weight(.bold))
                    .foregroundStyle(Color.rafeBrand)
                Text(String(format: " / %02d", choices.count))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color.rafeSub)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Picture \(index + 1) of \(choices.count)"))
            .contentTransition(.numericText())
            .animation(.snappy, value: index)

            HStack {
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color.rafeSub)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(Color.rafeOat))
                }
                .buttonStyle(.rafePress)
                .accessibilityLabel("Close")
                Spacer()
            }
        }
        .frame(minHeight: 32)
    }

    // MARK: Carousel

    private var carousel: some View {
        GeometryReader { geo in
            // Read once: the transition closure below is not main-actor bound.
            let reduce = reduceMotion
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(choices) { choice in
                        tile(choice)
                            .frame(width: geo.size.width * 0.5)
                            .scrollTransition(.interactive, axis: .horizontal) { view, phase in
                                view
                                    .scaleEffect(phase.isIdentity ? 1 : 0.7)
                                    .blur(radius: phase.isIdentity || reduce ? 0 : 6)
                                    .rotationEffect(.degrees(reduce ? 0 : phase.value * 15))
                                    .opacity(phase.isIdentity ? 1 : 0.6)
                            }
                            .id(choice)
                            .onTapGesture {
                                if choice == current, choice == .custom {
                                    showPicker = true
                                } else {
                                    withAnimation(.snappy) { selection = choice }
                                }
                            }
                    }
                }
                .padding(.vertical, 16)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $selection)
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, geo.size.width * 0.25, for: .scrollContent)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.22),
                        .init(color: .black, location: 0.78),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
        }
        .frame(height: 190)
        // Edge to edge: SheetGrammar pads its options by 22, so the carousel
        // reaches past it and the gradient, not a padding edge, ends the row.
        .padding(.horizontal, -22)
    }

    @ViewBuilder
    private func tile(_ choice: ProfileAvatarChoice) -> some View {
        Group {
            if choice == .custom, let customImage {
                Image(uiImage: customImage).resizable().scaledToFill()
            } else if choice == .custom {
                ProfileAvatarPresetArt(choice: .custom)
                    .overlay(alignment: .bottom) {
                        Text("Choose photo")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Theme.onScrim.opacity(0.86))
                            .padding(.bottom, 26)
                    }
            } else {
                ProfileAvatarPresetArt(choice: choice)
            }
        }
        .frame(width: 150, height: 150)
        .clipShape(Circle())
        .overlay {
            if choice == current {
                Circle()
                    .strokeBorder(Color.rafeAccent, style: .init(lineWidth: 2, dash: [6, 8]))
                    .padding(-6)
            }
        }
        .shadow(color: Theme.shadow, radius: 10, y: 5)
        .accessibilityElement()
        .accessibilityLabel(Text(choice.title))
        .accessibilityAddTraits(choice == current ? .isSelected : [])
    }

    // MARK: Title and photo actions

    private var titleAndPhotoActions: some View {
        VStack(spacing: 10) {
            Text(current.title)
                .font(.themeSerif(size: 19, weight: .semibold))
                .foregroundStyle(Color.rafeStroke)
                .contentTransition(.opacity)
            if current == .custom, customImage != nil {
                HStack(spacing: 8) {
                    Button { showPicker = true } label: {
                        pill("Change photo", fill: Color.rafeBrand, ink: Color.rafeOnBrand)
                    }
                    .buttonStyle(.rafePress)
                    Button { removePhoto() } label: {
                        pill("Remove", fill: Color.rafeOat, ink: Color.rafeSub)
                    }
                    .buttonStyle(.rafePress)
                }
            }
        }
        .frame(minHeight: 70, alignment: .top)
        .animation(.snappy, value: current)
    }

    private func pill(_ title: String, fill: Color, ink: Color) -> some View {
        Text(title)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Capsule().fill(fill))
    }

    // MARK: Name

    private var nameField: some View {
        TextField("What shall Rafe call you?", text: $name)
            .font(.themeSerif(size: 19, weight: .semibold).italic())
            .foregroundStyle(Color.rafeStroke)
            .multilineTextAlignment(.center)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color.rafeOat))
    }

    // MARK: Primary button

    private enum PrimaryAction: Equatable {
        case save, unchanged, choosePhoto
    }

    private var primaryAction: PrimaryAction {
        if needsPhoto { return .choosePhoto }
        return hasChanges ? .save : .unchanged
    }

    private func primaryButton(_ confirm: @escaping (String) -> Void) -> some View {
        Button { performPrimary(confirm) } label: {
            Text(primaryTitle)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(primaryAction == .unchanged ? Color.rafeSub : Color.rafeOnBrand)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(Capsule().fill(primaryAction == .unchanged ? Color.rafeOat : Color.rafeBrand))
        }
        .buttonStyle(.plain)
        .disabled(primaryAction == .unchanged)
        .animation(.snappy, value: primaryAction)
    }

    private var primaryTitle: String {
        switch primaryAction {
        case .save: "Save my card"
        case .unchanged: "Your card"
        case .choosePhoto: "Choose photo"
        }
    }

    private func performPrimary(_ confirm: @escaping (String) -> Void) {
        switch primaryAction {
        case .save: save(confirm)
        case .unchanged: break
        case .choosePhoto: showPicker = true
        }
    }

    private func save(_ confirm: @escaping (String) -> Void) {
        data.name = trimmedName
        if current == .custom {
            data.avatarData = customData
        } else if customData == nil {
            data.avatarData = nil
        }
        // Otherwise the stored photo stays, so Custom can be chosen again.
        data.avatarStyle = current.rawValue
        data.persist()
        NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
        confirm("Hello, \(YouLogic.displayName(data)) 🌿")
    }

    private func removePhoto() {
        customData = nil
        customImage = nil
        withAnimation(.snappy) {
            selection = original == .custom ? .fallbackPreset : original
        }
    }

    // MARK: Photo scaling

    /// Square centre crop at 512px, JPEG 0.8, so the snapshot stays light
    /// enough for UserDefaults and the iCloud Drive file.
    private static func scaled(_ data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let side: CGFloat = 512
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
        let output = renderer.image { _ in
            let scale = max(side / image.size.width, side / image.size.height)
            let width = image.size.width * scale
            let height = image.size.height * scale
            image.draw(in: CGRect(x: (side - width) / 2, y: (side - height) / 2, width: width, height: height))
        }
        return output.jpegData(compressionQuality: 0.8)
    }
}

// MARK: Numbers — years, height and weight direction
struct NumbersEditor: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @ObservedObject private var weightStore = WeightStore.shared
    @State private var age = 29
    @State private var height = 165
    @State private var goalKilograms = 65

    var body: some View {
        SheetGrammar(question: "Your measurements, in your words.",
                     mark: .static(system: "ruler", tint: Color.rafeBrand)) { confirm in
            VStack(spacing: 10) {
                HStack(spacing: 4) {
                    ForEach(0..<24, id: \.self) { index in
                        Rectangle().fill(Color.rafeTrack)
                            .frame(width: 1.5, height: index.isMultiple(of: 6) ? 12 : 6)
                    }
                }
                .frame(height: 14)

                drum("Years", value: $age, range: 14...60)
                drum("cm", value: $height, range: 130...210)
                drum("Goal kg", value: $goalKilograms, range: 30...300)

                Button {
                    data.age = Double(age)
                    data.height = Double(height)
                    weightStore.setGoal(Double(goalKilograms))
                    data.persist()
                    NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
                    confirm("Kept. Your numbers are in step.")
                } label: {
                    Text("Keep these").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Capsule().fill(Color.rafeBrand))
                }
            }
        }
        .onAppear {
            age = Int(data.age)
            height = Int(data.height)
            goalKilograms = Int((weightStore.goalKilograms ?? YouLogic.currentWeight(data)).rounded())
        }
    }

    private func drum(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
            NumberDrum(value: value, range: range).frame(height: 118)
        }
    }
}

// MARK: Log weight — breathing gauge + tide line
struct LogWeightSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @AppStorage(WeightNumberVisibility.key) private var hideWeightNumbers = false
    @State private var kilograms = 64.0
    @State private var breathing = false

    private var lastEntry: WeightRecord? { WeightStore.shared.entries.last }
    private var unit: WeightDisplayUnit { .preferred }
    private var deltaKilograms: Double { lastEntry.map { kilograms - $0.kg } ?? 0 }
    private var delta: Double { unit.value(fromKilograms: deltaKilograms) }
    private var currentStage: LifeStage { YouLogic.lifeStage(data.stage) }
    private var tideLine: String {
        guard lastEntry != nil else { return "Your first entry — the trend begins with you." }
        if currentStage == .pregnant || currentStage == .breastfeeding {
            return "A check-in is a note, without a pace to meet."
        }
        if hideWeightNumbers { return "Your check-in is saved; weight numbers stay hidden in your path." }
        if abs(delta) < 0.05 { return "Same as last time — steady." }
        let amount = unit.formattedChange(kilograms: deltaKilograms)
        if abs(delta) >= 1 {
            return "\(amount) since last time. A longer view can hold more context."
        }
        return "\(amount) since last time — a note, not a verdict."
    }

    var body: some View {
        SheetGrammar(question: "The scale, without the judgment.",
                     mark: .static(system: "scalemass", tint: Color.rafeBrand)) { confirm in
            VStack(spacing: 10) {
                gauge
                HStack(spacing: 12) {
                    stepper("−", amount: -0.1)
                    Text(hideWeightNumbers ? "Hidden" : unit.formatted(kilograms: kilograms))
                        .font(.system(size: 30, weight: .heavy, design: .serif))
                        .foregroundStyle(Color.rafeBrand)
                        .contentTransition(.numericText(value: kilograms))
                    stepper("＋", amount: 0.1)
                }
                Text(tideLine)
                    .font(.themeSerif(size: 12, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                Button {
                    guard WeightStore.shared.log(kilograms) != nil else { return }
                    data.weight = kilograms
                    data.persist()
                    confirm("Noted. Trends, not verdicts.")
                } label: {
                    Text("Note it").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Capsule().fill(Color.rafeBrand))
                }
            }
        }
        .onAppear {
            kilograms = YouLogic.currentWeight(data)
            if kilograms < 35 || kilograms > 180 { kilograms = 64 }
            guard !UIAccessibility.isReduceMotionEnabled else { return }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                breathing = true
            }
        }
    }

    private var gauge: some View {
        let progress = CGFloat(min(max((kilograms - 35) / 145, 0), 1))
        return ZStack {
            ArcShape().stroke(Color.rafeTrack, style: StrokeStyle(lineWidth: 10, lineCap: .round))
            ArcShape().trim(from: 0, to: progress)
                .stroke(Color.rafeBrand, style: StrokeStyle(lineWidth: 10, lineCap: .round))
        }
        .frame(width: 200, height: 116)
        .scaleEffect(breathing ? 1.015 : 1)
        .animation(.smooth(duration: 0.35), value: kilograms)
    }

    private func stepper(_ title: String, amount: Double) -> some View {
        Button {
            let displayed = unit.value(fromKilograms: kilograms)
            let nextDisplayed = ((displayed + amount) * 10).rounded() / 10
            let nextKilograms = unit.kilograms(fromValue: nextDisplayed)
            kilograms = min(180, max(35, nextKilograms))
        } label: {
            Text(title)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .frame(width: 46, height: 46)
                .background(Circle().fill(Color.rafeOat))
        }
    }
}

private struct ArcShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(center: CGPoint(x: rect.midX, y: rect.maxY), radius: rect.width / 2,
                    startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        return path
    }
}

// MARK: Clinician — prescription card with tear
struct ClinicianSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var tearing = false
    @State private var invalidValue = false

    var body: some View {
        SheetGrammar(question: "The number your clinician gave you.",
                     mark: .static(system: "stethoscope", tint: Color.rafeBrand)) { confirm in
            VStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(Color.rafeSub.opacity(0.5), style: StrokeStyle(lineWidth: 1.4, dash: [6, 5]))
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.rafeOat))
                    .frame(height: 120)
                    .overlay {
                        VStack(spacing: 6) {
                            TextField("kcal per day", text: $text)
                                .keyboardType(.numberPad)
                                .font(.system(size: 30, weight: .heavy, design: .serif))
                                .foregroundStyle(Color.rafeBrand)
                                .multilineTextAlignment(.center)
                            Text("HONORED EXACTLY")
                                .font(.system(size: 9.5, weight: .bold)).tracking(2)
                                .foregroundStyle(Color.rafeSub)
                                .padding(.horizontal, 10).padding(.vertical, 4)
                                .overlay(Capsule().stroke(Color.rafeSub.opacity(0.5), lineWidth: 1))
                                .rotationEffect(.degrees(-4))
                        }
                    }
                    .rotationEffect(.degrees(tearing ? -6 : 0))
                    .opacity(tearing ? 0 : 1)
                    .offset(y: tearing ? 24 : 0)

                Text("Rafe steps aside — this number leads.")
                    .font(.themeSerif(size: 12, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub)
                if invalidValue {
                    Text("Enter a positive daily target, or tear away the current one.")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.rafeBerry)
                }
                HStack(spacing: 8) {
                    if data.clinicianTarget != nil {
                        Button {
                            let reduceMotion = UIAccessibility.isReduceMotionEnabled
                            withAnimation(reduceMotion ? nil : .easeIn(duration: 0.35)) { tearing = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.4)) {
                                data.clinicianTarget = nil
                                data.persist()
                                NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
                                confirm("Back to Rafe’s gentle math.")
                            }
                        } label: {
                            Text("Tear it").lineLimit(1).minimumScaleFactor(0.8)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color.rafeBerry)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Capsule().fill(Color.rafeOat))
                        }
                    }
                    Button {
                        guard let value = Int(text), value > 0 else {
                            invalidValue = true
                            return
                        }
                        data.clinicianTarget = value
                        data.persist()
                        NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
                        confirm("Rafe steps aside — this number leads.")
                    } label: {
                        Text("Honor it").lineLimit(1).minimumScaleFactor(0.8)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.rafeOnBrand)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(Color.rafeBrand))
                    }
                }
            }
        }
        .onAppear { text = data.clinicianTarget.map(String.init) ?? "" }
        .onChange(of: text) { _, _ in invalidValue = false }
    }
}

