import SwiftUI
import PhotosUI
import UserNotifications
import UIKit

// MARK: Card — live mini-mirror
struct CardEditor: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var avatar: Data?
    @State private var item: PhotosPickerItem?
    @State private var ringDrawn = false

    var body: some View {
        SheetGrammar(question: "What shall Rafe call you?",
                     mark: .static(system: "person.crop.circle", tint: Color.rafeAccent)) { confirm in
            VStack(spacing: 14) {
                ZStack {
                    Circle()
                        .trim(from: 0, to: ringDrawn ? 1 : 0)
                        .stroke(Color.rafeAccent, style: StrokeStyle(lineWidth: 2, dash: [6, 8]))
                        .frame(width: 108, height: 108)
                    Group {
                        if let avatar, let image = UIImage(data: avatar) {
                            Image(uiImage: image).resizable().scaledToFill()
                        } else {
                            Text(String((name.isEmpty ? YouLogic.displayName(data) : name).prefix(1)).uppercased())
                                .font(.system(size: 40, weight: .heavy, design: .serif))
                                .foregroundStyle(Color.rafeStroke)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(Color.rafeAccentSoft)
                        }
                    }
                    .frame(width: 92, height: 92)
                    .clipShape(Circle())
                }
                .onAppear {
                    withAnimation(.easeOut(duration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.8)) {
                        ringDrawn = true
                    }
                }

                HStack(spacing: 8) {
                    PhotosPicker("Choose photo", selection: $item, matching: .images)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Capsule().fill(Color.rafeBrand))
                    if avatar != nil {
                        Button("Remove") { avatar = nil }
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.rafeSub)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .background(Capsule().fill(Color.rafeOat))
                    }
                }

                TextField("What shall Rafe call you?", text: $name)
                    .font(.system(size: 19, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(Color.rafeStroke)
                    .multilineTextAlignment(.center)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.rafeOat))

                Button {
                    data.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    data.avatarData = avatar
                    data.persist()
                    NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
                    confirm("Hello, \(YouLogic.displayName(data)) 🌿")
                } label: {
                    Text("Save my card")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Capsule().fill(Color.rafeBrand))
                }
            }
        }
        .onAppear {
            name = data.name
            avatar = data.avatarData
            if UIAccessibility.isReduceMotionEnabled { ringDrawn = true }
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            newItem.loadTransferable(type: Data.self) { result in
                guard case .success(let originalData) = result,
                      let originalData,
                      let scaledData = Self.scaled(originalData) else { return }
                DispatchQueue.main.async { avatar = scaledData }
            }
        }
    }

    private static func scaled(_ data: Data) -> Data? {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: format)
        let output = renderer.image { _ in
            let scale = max(256 / image.size.width, 256 / image.size.height)
            let width = image.size.width * scale
            let height = image.size.height * scale
            image.draw(in: CGRect(x: (256 - width) / 2, y: (256 - height) / 2, width: width, height: height))
        }
        return output.jpegData(compressionQuality: 0.8)
    }
}

// MARK: Numbers — measuring tape + live target
struct NumbersEditor: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @State private var age = 29
    @State private var height = 165
    @State private var weight = 64

    private var liveTarget: Int {
        YouLogic.target(age: Double(age), height: Double(height), weight: Double(weight),
                        activity: data.activity, goal: data.goal, clinician: nil)
    }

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

                drum("Age", value: $age, range: 14...60, unit: "years")
                drum("Height", value: $height, range: 130...210, unit: "cm")
                drum("Weight", value: $weight, range: 35...180, unit: "kg")

                Text("Your target will be \(liveTarget) kcal — it moves as you spin.")
                    .font(.system(size: 12, weight: .medium, design: .serif).italic())
                    .foregroundStyle(Color.rafeBrand)
                    .contentTransition(.numericText(value: Double(liveTarget)))

                Button {
                    data.age = Double(age)
                    data.height = Double(height)
                    if Double(weight) != YouLogic.currentWeight(data) {
                        YouLogic.logWeight(data, Double(weight))
                    } else {
                        data.weight = Double(weight)
                        data.persist()
                    }
                    NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
                    confirm("Kept. Your target moved to \(liveTarget).")
                } label: {
                    Text("Keep these")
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
            weight = Int(YouLogic.currentWeight(data))
        }
    }

    private func drum(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.rafeSub)
                Spacer()
                Text(unit).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.rafeSub.opacity(0.7))
            }
            NumberDrum(value: value, range: range).frame(height: 118)
        }
    }
}

// MARK: Log weight — breathing gauge + tide line
struct LogWeightSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @State private var kilograms = 64.0
    @State private var breathing = false

    private var lastEntry: YouLogic.WeightEntry? { data.weights.last }
    private var delta: Double { lastEntry.map { kilograms - $0.kg } ?? 0 }
    private var tideLine: String {
        guard lastEntry != nil else { return "Your first entry — the trend begins with you." }
        if abs(delta) < 0.05 { return "Same as last time — steady." }
        let amount = (delta > 0 ? "+" : "") + String(format: "%.1f", delta)
        if abs(delta) >= 1 {
            return "\(amount) — a bigger tide than usual: water, salt, hormones. Trends matter more."
        }
        return "\(amount) since last time — tides, not verdicts."
    }

    var body: some View {
        SheetGrammar(question: "The scale, without the judgment.",
                     mark: .static(system: "scalemass", tint: Color.rafeBrand)) { confirm in
            VStack(spacing: 10) {
                gauge
                HStack(spacing: 12) {
                    stepper("−", amount: -0.1)
                    Text("\(kilograms, specifier: "%.1f") kg")
                        .font(.system(size: 30, weight: .heavy, design: .serif))
                        .foregroundStyle(Color.rafeBrand)
                        .contentTransition(.numericText(value: kilograms))
                    stepper("＋", amount: 0.1)
                }
                Text(tideLine)
                    .font(.system(size: 12, weight: .medium, design: .serif).italic())
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                Button {
                    YouLogic.logWeight(data, kilograms)
                    NotificationCenter.default.post(name: .rafeProfileChanged, object: nil)
                    confirm("Noted. Trends, not verdicts.")
                } label: {
                    Text("Note it")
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
        .animation(.easeInOut(duration: 0.35), value: kilograms)
    }

    private func stepper(_ title: String, amount: Double) -> some View {
        Button {
            let next = ((kilograms + amount) * 10).rounded() / 10
            kilograms = min(180, max(35, next))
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
                    .font(.system(size: 12, weight: .medium, design: .serif).italic())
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
                            Text("Tear it")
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
                        Text("Honor it")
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

// MARK: Reminders — day arc with suns; stays open for multi-edit
struct RemindersSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @State private var denied = false
    @State private var newTime = Date()
    @State private var attemptingPermission = false
    @State private var echoLine: String?

    var body: some View {
        SheetGrammar(question: "When should Rafe whisper?",
                     mark: .static(system: "sun.max.fill", tint: Color.rafeButter)) { _ in
            VStack(spacing: 10) {
                Toggle(isOn: Binding(get: { data.remindersEnabled }, set: { enable($0) })) {
                    Text("Gentle nudges")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                }
                .tint(Color.rafeBrand)
                .disabled(attemptingPermission)

                if denied {
                    Text("Permissions declined — enable them in Settings to use reminders.")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color.rafeBerry)
                }

                DayArc(times: data.reminderTimes, onAdd: { date in
                    data.reminderTimes.append(date)
                    sync()
                    withAnimation(.rafeFade) { echoLine = "A soft note at \(hourString(date)) — nothing more." }
                }, onRemove: { index in
                    guard data.reminderTimes.indices.contains(index) else { return }
                    data.reminderTimes.remove(at: index)
                    sync()
                    withAnimation(.rafeFade) { echoLine = "The sun set — note removed." }
                })
                .frame(height: 150)

                Text("Tap the arc to place a soft note · tap a sun to remove it")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub.opacity(0.8))
                if let echoLine {
                    Text(echoLine)
                        .font(.system(size: 12.5, weight: .semibold, design: .serif).italic())
                        .foregroundStyle(Color.rafeBrand)
                        .transition(.opacity)
                }
            }
        }
        .onAppear { denied = false }
    }

    private func hourString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    // Permission and schedule reconciliation retained from the previous Reminders sheet.
    private func enable(_ enabled: Bool) {
        guard enabled else {
            data.remindersEnabled = false
            sync()
            return
        }
        guard !attemptingPermission else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                switch settings.authorizationStatus {
                case .authorized, .provisional, .ephemeral:
                    data.remindersEnabled = true
                    denied = false
                    sync()
                case .notDetermined:
                    let defaults = UserDefaults.standard
                    let permissionKey = "rafe.reminders.permissionRequested"
                    guard !defaults.bool(forKey: permissionKey) else {
                        denied = true
                        data.remindersEnabled = false
                        data.persist()
                        return
                    }
                    defaults.set(true, forKey: permissionKey)
                    attemptingPermission = true
                    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
                        DispatchQueue.main.async {
                            attemptingPermission = false
                            data.remindersEnabled = granted
                            denied = !granted
                            if granted { sync() } else { data.persist() }
                        }
                    }
                case .denied:
                    denied = true
                    data.remindersEnabled = false
                    data.persist()
                @unknown default:
                    denied = true
                    data.remindersEnabled = false
                    data.persist()
                }
            }
        }
    }

    private func sync() {
        data.persist()
        let requests: [UNNotificationRequest] = data.remindersEnabled
            ? data.reminderTimes.enumerated().map { index, time in
                let content = UNMutableNotificationContent()
                content.title = "Rafe"
                content.body = "A gentle nudge: tell Rafe what you ate."
                content.sound = .default
                let components = Calendar.current.dateComponents([.hour, .minute], from: time)
                let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
                return UNNotificationRequest(identifier: "rafe.reminder.\(index)", content: content, trigger: trigger)
            }
            : []

        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let oldIdentifiers = pending.map(\.identifier).filter { $0.hasPrefix("rafe.reminder.") }
            center.removePendingNotificationRequests(withIdentifiers: oldIdentifiers)
            for request in requests { center.add(request) }
        }
    }
}

private struct DayArc: View {
    let times: [Date]
    var onAdd: (Date) -> Void
    var onRemove: (Int) -> Void

    var body: some View {
        GeometryReader { geometry in
            let radius = min(geometry.size.width / 2 - 28, geometry.size.height - 24)
            let baseline = CGPoint(x: geometry.size.width / 2, y: geometry.size.height - 8)
            ZStack {
                ArcShape()
                    .stroke(Color.rafeTrack, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .frame(width: radius * 2, height: radius)
                    .position(x: baseline.x, y: baseline.y - radius / 2)
                ForEach(Array(times.enumerated()), id: \.offset) { index, time in
                    sunLabel(time)
                        .position(point(for: time, baseline: baseline, radius: radius))
                        .onTapGesture { onRemove(index) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { location in
                let dx = location.x - baseline.x
                let dy = baseline.y - location.y
                guard dy >= -8 else { return }
                let angle = atan2(max(dy, 0), dx)
                let hourValue = 6 + ((Double.pi - angle) / Double.pi) * 16
                let hour = Int(hourValue.rounded())
                guard (6...22).contains(hour),
                      let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: Date()) else { return }
                onAdd(date)
            }
        }
    }

    private func point(for date: Date, baseline: CGPoint, radius: CGFloat) -> CGPoint {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = Double(components.hour ?? 6) + Double(components.minute ?? 0) / 60
        let angle = (hour - 6) / 16 * Double.pi
        return CGPoint(x: baseline.x - cos(angle) * radius, y: baseline.y - sin(angle) * radius)
    }

    private func sunLabel(_ date: Date) -> some View {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return VStack(spacing: 2) {
            Image(systemName: "sun.max.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.rafeClay)
            Text(formatter.string(from: date))
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(Capsule().fill(Color.rafeButter))
        .shadow(color: Color.rafeStroke.opacity(0.12), radius: 6, y: 3)
    }
}
