import SwiftUI
import UIKit
import Combine

// MARK: - Options

enum AppIconOption: String, CaseIterable, Identifiable {
    case meadow, pearl, velvet, onyx

    var id: String { rawValue }

    var title: String {
        switch self {
        case .meadow: "Meadow Linen"
        case .pearl: "Pearl & Peony"
        case .velvet: "Velvet & Verdigris"
        case .onyx: "Onyx Night"
        }
    }

    var whisper: String {
        switch self {
        case .meadow: "The original calm"
        case .pearl: "Rosy & dressed"
        case .velvet: "Cellar night, verdigris morning"
        case .onyx: "Ink daylight, onyx night"
        }
    }

    var isDark: Bool { self == .velvet || self == .onyx }

    var bundleImage: String {
        switch self {
        case .meadow: "AppIcon-Meadow"
        case .pearl: "AppIcon-Pearl"
        case .velvet: "AppIcon-Velvet"
        case .onyx: "AppIcon-Onyx"
        }
    }

    /// Small in-app preview shipped as a plain bundle image. The real home-screen
    /// icons live in Assets.xcassets as alternate app icon sets named `bundleImage`.
    var previewImage: String { bundleImage.replacingOccurrences(of: "AppIcon-", with: "AppIconPreview-") }

    var alternateName: String? { self == .meadow ? nil : bundleImage }

    static func from(alternate: String?) -> AppIconOption {
        guard let alternate else { return .meadow }
        return allCases.first { $0.bundleImage == alternate } ?? .meadow
    }
}

enum AppIconError: LocalizedError {
    case unsupported

    var errorDescription: String? {
        "Alternate icons are not available on this device."
    }
}

// MARK: - Store

@MainActor
final class AppIconStore: ObservableObject {
    static let shared = AppIconStore()

    @Published private(set) var current: AppIconOption

    private init() {
        current = .from(alternate: UIApplication.shared.alternateIconName)
    }

    var isSupported: Bool { UIApplication.shared.supportsAlternateIcons }

    func refresh() {
        current = .from(alternate: UIApplication.shared.alternateIconName)
    }

    func apply(_ option: AppIconOption) async throws {
        guard isSupported else { throw AppIconError.unsupported }
        guard option != current else { return }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            UIApplication.shared.setAlternateIconName(option.alternateName) { error in
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }
        current = option
    }
}

// MARK: - Monoline glyphs

private struct AppIconGlyph: View {
    enum Kind {
        case leaf, check, chevron
    }

    let kind: Kind
    let color: Color

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 24
            context.translateBy(x: (size.width - 24 * scale) / 2,
                               y: (size.height - 24 * scale) / 2)
            context.scaleBy(x: scale, y: scale)

            var path = Path()
            switch kind {
            case .leaf:
                path.move(to: CGPoint(x: 5, y: 19))
                path.addCurve(to: CGPoint(x: 19, y: 5),
                              control1: CGPoint(x: 6, y: 7), control2: CGPoint(x: 12, y: 5))
                path.addCurve(to: CGPoint(x: 5, y: 19),
                              control1: CGPoint(x: 19, y: 13), control2: CGPoint(x: 12, y: 19))
                path.move(to: CGPoint(x: 7.5, y: 16.5))
                path.addLine(to: CGPoint(x: 16, y: 8))
            case .check:
                path.move(to: CGPoint(x: 5, y: 12.5))
                path.addLine(to: CGPoint(x: 10, y: 17))
                path.addLine(to: CGPoint(x: 19, y: 7))
            case .chevron:
                path.move(to: CGPoint(x: 9, y: 5))
                path.addLine(to: CGPoint(x: 16, y: 12))
                path.addLine(to: CGPoint(x: 9, y: 19))
            }

            context.stroke(path, with: .color(color),
                           style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Thumbnail

struct AppIconThumb: View {
    let option: AppIconOption
    var size: CGFloat = 64

    var body: some View {
        Group {
            if let image = UIImage(named: option.previewImage) {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                ZStack {
                    Color.rafeOat
                    AppIconGlyph(kind: .leaf, color: .rafeMint)
                        .frame(width: size * 0.42, height: size * 0.42)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .strokeBorder(Color.rafeHairline, lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Picker sheet

struct AppIconPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var store = AppIconStore.shared
    @State private var toast: String?
    @State private var busy = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(AppIconOption.allCases) { option in
                            tile(option)
                        }
                    }
                    footer
                }
                .padding(20)
                .padding(.bottom, 30)
            }
            .background(Color.rafeLinen.ignoresSafeArea())
            .navigationTitle("App icon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                        .font(.rafeSans(14, .semibold))
                }
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Text(toast)
                        .font(.rafeSans(12.5, .semibold))
                        .foregroundStyle(Color.rafeLinen)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(Color.rafeInk))
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .onAppear { store.refresh() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Choose Rafe’s face")
                    .font(.rafeSerif(22, .bold))
                    .foregroundStyle(Color.rafeInk)
                Spacer(minLength: 8)
                Text("ALWAYS FREE")
                    .font(.rafeSans(9.5, .bold))
                    .tracking(1.2)
                    .foregroundStyle(Color.rafeInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.rafeButter))
            }
            Text("Pick the icon Rafe wears on your Home Screen. Change it whenever you like — it never touches your meals, levels or plan.")
                .font(.rafeSans(12.5))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func tile(_ option: AppIconOption) -> some View {
        let selected = store.current == option
        return Button { select(option) } label: {
            VStack(spacing: 9) {
                AppIconThumb(option: option, size: 96)
                    .shadow(color: colorScheme == .dark ? .clear : Color.rafeInk.opacity(0.14),
                            radius: colorScheme == .dark ? 0 : 10,
                            y: colorScheme == .dark ? 0 : 6)
                    .scaleEffect(selected ? 1.03 : 1)
                Text(option.title)
                    .font(.rafeSans(13, .bold))
                    .foregroundStyle(Color.rafeInk)
                    .multilineTextAlignment(.center)
                Text(option.whisper)
                    .font(.rafeSans(10.5))
                    .foregroundStyle(Color.rafeStroke)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    badge("Free", foreground: .rafeInk, background: Color.rafeButter.opacity(0.8))
                    if option.isDark {
                        badge("DARK", foreground: .rafeLinen, background: Color.rafeInk)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .padding(.horizontal, 10)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.rafeOat))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(selected ? Color.rafeMint : .clear, lineWidth: 2)
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Circle()
                        .fill(Color.rafeMint)
                        .frame(width: 22, height: 22)
                        .overlay {
                            AppIconGlyph(kind: .check, color: .rafeLinen)
                                .frame(width: 14, height: 14)
                        }
                        .padding(8)
                }
            }
            .opacity(busy ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .disabled(busy || !store.isSupported)
        .accessibilityLabel("\(option.title), \(selected ? "selected" : "not selected"), free")
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.75), value: selected)
    }

    private func badge(_ title: String, foreground: Color, background: Color) -> some View {
        Text(title)
            .font(.rafeSans(9, .bold))
            .tracking(0.8)
            .foregroundStyle(foreground)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(background))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { select(.meadow) } label: {
                Text("Reset to Meadow Linen")
                    .font(.rafeSans(12, .semibold))
                    .foregroundStyle(Color.rafeStroke)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Capsule().strokeBorder(Color.rafeHairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(busy || !store.isSupported)

            VStack(alignment: .leading, spacing: 7) {
                note("All four icons are free — no Pro, no level, no coin.")
                note("The change is instant and stays after relaunch.")
                note("Only the Home Screen face changes. Your garden is untouched.")
                if !store.isSupported {
                    note("This device doesn’t support alternate app icons.")
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Color.rafeBerry)
                .frame(width: 16, height: 16)
                .overlay {
                    AppIconGlyph(kind: .check, color: .rafeInk)
                        .frame(width: 10, height: 10)
                }
            Text(text)
                .font(.rafeSans(11.5))
                .foregroundStyle(Color.rafeStroke)
        }
    }

    private func select(_ option: AppIconOption) {
        guard !busy else { return }
        guard store.isSupported else {
            showToast(AppIconError.unsupported.localizedDescription ?? "Alternate icons are unavailable.")
            return
        }
        if option == store.current {
            showToast("\(option.title) is already your icon 🌿")
            return
        }

        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                try await store.apply(option)
                UINotificationFeedbackGenerator().notificationOccurred(.success)
                showToast("\(option.title) is your app icon now 🌿")
            } catch {
                showToast("Couldn’t change the icon. Try again.")
            }
        }
    }

    private func showToast(_ message: String) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.8)) {
            toast = message
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.6))
            guard toast == message else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                toast = nil
            }
        }
    }
}

// MARK: - You tab row

struct AppIconRow: View {
    @ObservedObject private var store = AppIconStore.shared
    @State private var showPicker = false

    var body: some View {
        Button { showPicker = true } label: {
            HStack(spacing: 10) {
                AppIconThumb(option: store.current, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text("App icon")
                        .font(.rafeSans(13.5, .semibold))
                        .foregroundStyle(Color.rafeInk)
                    Text(store.current.title)
                        .font(.rafeSans(11.5))
                        .foregroundStyle(Color.rafeStroke)
                }
                Spacer(minLength: 0)
                Text("Free")
                    .font(.rafeSans(9, .bold))
                    .tracking(0.8)
                    .foregroundStyle(Color.rafeInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.rafeButter.opacity(0.8)))
                AppIconGlyph(kind: .chevron, color: Color.rafeStroke.opacity(0.6))
                    .frame(width: 16, height: 16)
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("App icon, currently \(store.current.title), free")
        .sheet(isPresented: $showPicker) {
            AppIconPickerSheet()
                .rafeCenteredContent()
                .presentationDetents([.medium, .large])
                .presentationBackground(Color.rafeLinen)
        }
        .onAppear { store.refresh() }
    }
}

#Preview {
    AppIconRow()
        .padding(20)
        .background(Color.rafeLinen)
}
