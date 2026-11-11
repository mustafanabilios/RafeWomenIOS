import SwiftUI
import UIKit

extension Notification.Name {
    static let rafeDataDeletionComplete = Notification.Name("rafeDataDeletionComplete")
}

enum YouDataDeletion: String, Identifiable {
    case lifeStage
    case everything
    case accountAndCloud

    var id: String { rawValue }

    var title: String {
        switch self {
        case .lifeStage: "Clear life-stage data?"
        case .everything: "Clear all local data?"
        case .accountAndCloud: "Delete account & iCloud data?"
        }
    }

    var explanation: String {
        switch self {
        case .lifeStage:
            "This removes period, pregnancy and nursing records, saved settings and care reminders. Meals, weight history and your profile stay."
        case .everything:
            "This removes meals, saved foods, photos, water logs, weight history, profile and life-stage records, and cached food memories from this device. Your Apple account and any iCloud copy are not deleted."
        case .accountAndCloud:
            "This deletes your Rafe data from iCloud and from this device, and signs you out. To stop using your Apple ID with Rafe, go to Settings → Apple ID → Sign in with Apple → Rafe → Stop Using."
        }
    }

    var holdLabel: String {
        switch self {
        case .lifeStage: "Hold to clear life-stage data"
        case .everything: "Hold to delete everything"
        case .accountAndCloud: "Hold to delete account & iCloud data"
        }
    }
}

struct DeleteConfirmationSheet: View {
    let request: YouDataDeletion
    let onConfirm: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 16) {
            Capsule()
                .fill(Color.rafeTrack.opacity(0.55))
                .frame(width: 34, height: 4)
                .padding(.top, 9)
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 23, weight: .medium))
                .foregroundStyle(Theme.berryAlert)
                .frame(width: 54, height: 54)
                .background(Theme.berryAlert.opacity(0.11), in: Circle())
                .padding(.top, 5)
            VStack(spacing: 7) {
                Text(request.title)
                    .font(.themeSerif(size: 24, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .multilineTextAlignment(.center)
                Text(request.explanation)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            .padding(.horizontal, 24)
            DestructiveHoldButton(title: request.holdLabel, reduceMotion: reduceMotion) {
                onConfirm()
                dismiss()
            }
            .padding(.horizontal, 22)
            Button("Keep everything") { dismiss() }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
                .padding(.vertical, 4)
            Spacer(minLength: 4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.rafeLinen.ignoresSafeArea())
        .presentationDetents([.medium])
        .presentationDragIndicator(.hidden)
        .presentationBackground(Color.rafeLinen)
    }
}

private struct DestructiveHoldButton: View {
    let title: String
    let reduceMotion: Bool
    let onConfirm: () -> Void

    @State private var progress: CGFloat = 0
    @State private var holdTask: Task<Void, Never>?
    @State private var completed = false

    private let duration = 1.2

    var body: some View {
        ZStack {
            Capsule().fill(Theme.berryAlert)
            HStack(spacing: 10) {
                ZStack {
                    Circle().stroke(Theme.onBerry.opacity(0.35), lineWidth: 2)
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Theme.onBerry, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: completed ? "checkmark" : "hand.tap")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Theme.onBerry)
                }
                .frame(width: 25, height: 25)
                Text(progress >= 1 ? "Confirmed" : title)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.onBerry)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 54)
        .contentShape(Capsule())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in beginHold() }
                .onEnded { _ in endHold() }
        )
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue(progress >= 1 ? "Confirmed" : "\(Int(progress * 100)) percent")
        .accessibilityHint("Touch and keep holding for 1.2 seconds. Releasing early cancels.")
        .onDisappear { holdTask?.cancel() }
    }

    @MainActor
    private func beginHold() {
        guard holdTask == nil, !completed else { return }
        holdTask = Task { @MainActor in
            let started = Date.now
            while !Task.isCancelled {
                let elapsed = Date.now.timeIntervalSince(started)
                progress = min(1, CGFloat(elapsed / duration))
                if progress >= 1 {
                    completed = true
                    holdTask = nil
                    UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
                    onConfirm()
                    return
                }
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
    }

    private func endHold() {
        guard !completed else { return }
        holdTask?.cancel()
        holdTask = nil
        if reduceMotion {
            progress = 0
        } else {
            withAnimation(.easeOut(duration: 0.12)) { progress = 0 }
        }
    }
}
