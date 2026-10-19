import SwiftUI
import PhotosUI
import UserNotifications
import UIKit

// MARK: Card (photo + name)
struct CardEditor: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var avatar: Data?
    @State private var item: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 14) {
            Text("Your card")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 26)

            Group {
                if let avatar, let image = UIImage(data: avatar) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Text(String((name.isEmpty ? YouLogic.displayName(data) : name).prefix(1)))
                        .font(.system(size: 38, weight: .heavy, design: .serif))
                        .foregroundStyle(Color.rafeStroke)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.rafeAccentSoft)
                }
            }
            .frame(width: 92, height: 92)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.rafeAccent, style: .init(lineWidth: 2, dash: [6, 8])))

            HStack(spacing: 8) {
                PhotosPicker("Choose photo", selection: $item, matching: .images)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.rafeBrand))
                if avatar != nil {
                    Button("Remove") { avatar = nil }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.rafeSub)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(Color.rafeOat))
                }
            }

            TextField("What shall Rafe call you?", text: $name)
                .font(.system(size: 19, weight: .semibold, design: .serif).italic())
                .foregroundStyle(Color.rafeStroke)
                .multilineTextAlignment(.center)
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.rafeOat))
                .padding(.horizontal, 22)

            Button {
                data.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                data.avatarData = avatar
                data.persist()
                dismiss()
            } label: {
                Text("Save my card")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            .padding(.horizontal, 22)
            .padding(.top, 4)
            Spacer()
        }
        .background(Color.rafeSurf)
        .onAppear {
            name = data.name
            avatar = data.avatarData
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
        let rendererFormat = UIGraphicsImageRendererFormat()
        rendererFormat.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256), format: rendererFormat)
        let output = renderer.image { _ in
            let scale = max(256 / image.size.width, 256 / image.size.height)
            let width = image.size.width * scale
            let height = image.size.height * scale
            image.draw(in: CGRect(x: (256 - width) / 2, y: (256 - height) / 2, width: width, height: height))
        }
        return output.jpegData(compressionQuality: 0.8)
    }
}

// MARK: Numbers
struct NumbersEditor: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @State private var age = 29
    @State private var height = 165
    @State private var weight = 64

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your numbers")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 26)
            drumRow("Age", value: $age, range: 14...60)
            drumRow("Height", value: $height, range: 130...210)
            drumRow("Weight", value: $weight, range: 35...180)
            Button {
                data.age = Double(age)
                data.height = Double(height)
                if Double(weight) != YouLogic.currentWeight(data) {
                    YouLogic.logWeight(data, Double(weight))
                } else {
                    data.weight = Double(weight)
                    data.persist()
                }
                dismiss()
            } label: {
                Text("Save")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            .padding(.top, 6)
            Spacer()
        }
        .padding(.horizontal, 22)
        .background(Color.rafeSurf)
        .onAppear {
            age = Int(data.age)
            height = Int(data.height)
            weight = Int(YouLogic.currentWeight(data))
        }
    }

    private func drumRow(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
            NumberDrum(value: value, range: range).frame(height: 132)
        }
    }
}

// MARK: Log weight
struct LogWeightSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @State private var kilograms = 64

    var body: some View {
        VStack(spacing: 12) {
            Text("Log weight")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 26)
            NumberDrum(value: $kilograms, range: 35...180)
                .frame(height: 132)
                .padding(.horizontal, 40)
            if let last = data.weights.last {
                Text("last: \(Int(last.kg)) kg · \(data.weights.count) entries")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
            Text("Trends matter more than single readings — this stays gentle.")
                .font(.system(size: 11, weight: .medium, design: .serif).italic())
                .foregroundStyle(Color.rafeSub.opacity(0.8))
            Button {
                YouLogic.logWeight(data, Double(kilograms))
                dismiss()
            } label: {
                Text("Save entry")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Capsule().fill(Color.rafeBrand))
            }
            Spacer()
        }
        .padding(.horizontal, 22)
        .background(Color.rafeSurf)
        .onAppear { kilograms = Int(YouLogic.currentWeight(data)) }
    }
}

// MARK: Clinician target
struct ClinicianSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var invalidValue = false

    var body: some View {
        VStack(spacing: 12) {
            Text("Clinician target")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 26)
            Text("If your doctor, midwife or dietitian gave you a number, Rafe honors it exactly — overriding every calculation.")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .multilineTextAlignment(.center)
            TextField("kcal per day", text: $text)
                .keyboardType(.numberPad)
                .font(.system(size: 26, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeBrand)
                .multilineTextAlignment(.center)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16).fill(Color.rafeOat))
            if invalidValue {
                Text("Enter a positive daily target, or clear the current one.")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.rafeBerry)
            }
            HStack(spacing: 8) {
                if data.clinicianTarget != nil {
                    Button("Clear") {
                        data.clinicianTarget = nil
                        data.persist()
                        dismiss()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Capsule().fill(Color.rafeOat))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.rafeSub)
                }
                Button("Honor it") {
                    guard let value = Int(text), value > 0 else {
                        invalidValue = true
                        return
                    }
                    data.clinicianTarget = value
                    data.persist()
                    dismiss()
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Capsule().fill(Color.rafeBrand))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.rafeOnBrand)
            }
            Spacer()
        }
        .padding(.horizontal, 22)
        .background(Color.rafeSurf)
        .onAppear { text = data.clinicianTarget.map(String.init) ?? "" }
        .onChange(of: text) { invalidValue = false }
    }
}

// MARK: Activity and goal
struct ActivitySheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    private let names = ["Mostly resting", "Lightly active", "Moderately active", "Very active"]

    var body: some View {
        VStack(spacing: 8) {
            Text("Activity")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 26)
            ForEach(0..<names.count, id: \.self) { index in
                Button {
                    data.activity = index
                    data.persist()
                    dismiss()
                } label: {
                    HStack {
                        Text(names[index])
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.rafeStroke)
                        Spacer()
                        if data.activity == index {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.rafeBrand)
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.rafeOat))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 22)
        .background(Color.rafeSurf)
    }
}

struct GoalSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    private let options: [(String, Int)] = [("Lose weight", -400), ("Maintain", 0), ("Gain gently", 200)]

    var body: some View {
        VStack(spacing: 8) {
            Text("Goal")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 26)
            ForEach(options, id: \.1) { option in
                Button {
                    data.goal = option.1
                    data.persist()
                    dismiss()
                } label: {
                    HStack {
                        Text(option.0)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.rafeStroke)
                        Spacer()
                        if data.goal == option.1 {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.rafeBrand)
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.rafeOat))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, 22)
        .background(Color.rafeSurf)
    }
}

// MARK: Meal reminders
struct RemindersSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @State private var denied = false
    @State private var newTime = Date()
    @State private var attemptingPermission = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Meal reminders")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 26)
            Toggle(isOn: Binding(get: { data.remindersEnabled }, set: { setEnabled($0) })) {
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

            ForEach(Array(data.reminderTimes.enumerated()), id: \.offset) { index, time in
                HStack {
                    Text(time, style: .time)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.rafeStroke)
                    Spacer()
                    Button {
                        data.reminderTimes.remove(at: index)
                        syncSchedules()
                    } label: {
                        Image(systemName: "minus.circle")
                            .foregroundStyle(Color.rafeBerry)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove reminder time")
                }
                .padding(.vertical, 4)
            }

            HStack {
                DatePicker("Add time", selection: $newTime, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .tint(Color.rafeBrand)
                Spacer()
                Button("Add time") {
                    data.reminderTimes.append(newTime)
                    syncSchedules()
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.rafeBrand)
            }

            Text("One soft note per chosen time. Nothing else, ever.")
                .font(.system(size: 11, weight: .medium, design: .serif).italic())
                .foregroundStyle(Color.rafeSub)
            Spacer()
        }
        .padding(.horizontal, 22)
        .background(Color.rafeSurf)
        .onAppear { denied = false }
    }

    private func setEnabled(_ enabled: Bool) {
        guard enabled else {
            data.remindersEnabled = false
            syncSchedules()
            return
        }
        guard !attemptingPermission else { return }
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                switch settings.authorizationStatus {
                case .authorized, .provisional, .ephemeral:
                    data.remindersEnabled = true
                    denied = false
                    syncSchedules()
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
                            if granted { syncSchedules() } else { data.persist() }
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

    private func syncSchedules() {
        data.persist()
        let shouldSchedule = data.remindersEnabled
        let requests = shouldSchedule ? data.reminderTimes.enumerated().map { index, time -> UNNotificationRequest in
            let content = UNMutableNotificationContent()
            content.title = "Rafe"
            content.body = "A gentle nudge: tell Rafe what you ate."
            content.sound = .default
            let components = Calendar.current.dateComponents([.hour, .minute], from: time)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
            return UNNotificationRequest(identifier: "rafe.reminder.\(index)", content: content, trigger: trigger)
        } : []

        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { pending in
            let oldIdentifiers = pending
                .map(\.identifier)
                .filter { $0.hasPrefix("rafe.reminder.") }
            center.removePendingNotificationRequests(withIdentifiers: oldIdentifiers)
            for request in requests {
                center.add(request)
            }
        }
    }
}

// MARK: Life-stage switcher
struct StageSheet: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection: RafeOnboardingData.Stage?
    @State private var cycleStart = Date()
    @State private var pregnancyWeek = 12.0
    @State private var feeding = "Breast"

    var body: some View {
        VStack(spacing: 8) {
            Text("Switch life stage")
                .font(.system(size: 24, weight: .bold, design: .serif))
                .foregroundStyle(Color.rafeStroke)
                .padding(.top, 26)
            ForEach(RafeOnboardingData.Stage.allCases) { stage in
                Button { selection = stage } label: {
                    HStack {
                        Text(stage.title)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color.rafeStroke)
                        Spacer()
                        if selection == stage {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.rafeBrand)
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(selection == stage ? Color.rafeSelCard : Color.rafeOat))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            if let selection {
                stageDetails(selection)
                    .padding(.top, 4)
            }

            Button {
                guard let selection else { return }
                data.stage = selection
                switch selection {
                case .normal:
                    break
                case .cycle:
                    data.cycleStart = cycleStart
                case .pregnant:
                    data.week = pregnancyWeek
                case .breast:
                    data.feed = feeding
                }
                data.persist()
                dismiss()
            } label: {
                Text("Save stage")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Capsule().fill(selection == nil ? Color.rafeDisabled : Color.rafeBrand))
            }
            .disabled(selection == nil)
            .padding(.top, 6)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .background(Color.rafeSurf)
        .onAppear {
            selection = data.stage
            cycleStart = data.cycleStart ?? Date()
            pregnancyWeek = min(max(data.week, 4), 40)
            feeding = data.feed
        }
    }

    @ViewBuilder
    private func stageDetails(_ stage: RafeOnboardingData.Stage) -> some View {
        switch stage {
        case .cycle:
            DatePicker("Last period", selection: $cycleStart, displayedComponents: .date)
                .labelsHidden()
                .tint(Color.rafeBrand)
        case .pregnant:
            VStack {
                Slider(value: $pregnancyWeek, in: 4...40, step: 1)
                    .tint(Color.rafeBrand)
                Text("Week \(Int(pregnancyWeek))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.rafeSub)
            }
        case .breast:
            HStack(spacing: 8) {
                ForEach(["Breast", "Formula", "Mixed"], id: \.self) { option in
                    Button(option) { feeding = option }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(feeding == option ? Color.rafeOnBrand : Color.rafeSub)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(feeding == option ? Color.rafeBrand : Color.rafeOat))
                }
            }
        case .normal:
            EmptyView()
        }
    }
}
