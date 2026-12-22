import SwiftUI
import UIKit
import Combine

// MARK: - Options

enum AppIconOption: String, CaseIterable, Identifiable, Hashable {
    case meadow, pearl, velvet, onyx, frost

    var id: String { rawValue }

    var title: String {
        switch self {
        case .meadow: "Meadow Linen"
        case .pearl: "Pearl & Peony"
        case .velvet: "Velvet & Verdigris"
        case .onyx: "Onyx Night"
        case .frost: "Winter Meadow"
        }
    }

    var whisper: String {
        switch self {
        case .meadow: "The original calm"
        case .pearl: "Rosy & dressed"
        case .velvet: "Cellar night, verdigris morning"
        case .onyx: "Ink daylight, onyx night"
        case .frost: "The original calm, under snow"
        }
    }

    var isDark: Bool { self == .velvet || self == .onyx }

    var themeID: RafeThemeID {
        switch self {
        case .meadow: .meadowLinen
        case .pearl: .pearlPeony
        case .velvet: .velvetVerdigris
        case .onyx: .ivoryOnyx
        case .frost: .meadowLinen
        }
    }

    var bundleImage: String {
        switch self {
        case .meadow: "AppIcon-Meadow"
        case .pearl: "AppIcon-Pearl"
        case .velvet: "AppIcon-Velvet"
        case .onyx: "AppIcon-Onyx"
        case .frost: "AppIcon-Frost"
        }
    }

    var previewImage: String {
        switch self {
        case .meadow: "AppIconPreview-Meadow"
        case .pearl: "AppIconPreview-Pearl"
        case .velvet: "AppIconPreview-Velvet"
        case .onyx: "AppIconPreview-Onyx"
        case .frost: "AppIconPreview-Frost"
        }
    }

    var alternateName: String? { self == .meadow ? nil : bundleImage }

    /// The winter icon is offered in winter only, or while it is her icon.
    var isSeasonal: Bool { self == .frost }

    static func offered(current: AppIconOption) -> [AppIconOption] {
        allCases.filter { !$0.isSeasonal || WinterTouch.isAvailable || $0 == current }
    }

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
    @State private var focusedOption: AppIconOption?
    @State private var contentHeight: CGFloat = 0
    @State private var bottomInset: CGFloat = 0

    private var options: [AppIconOption] { AppIconOption.offered(current: store.current) }
    private let cardSize = CGSize(width: 260, height: 250)

    private var focus: AppIconOption { focusedOption ?? store.current }
    private var focusedPalette: ResolvedThemePalette {
        ThemeStore.palette(focus.themeID, dark: colorScheme == .dark)
    }

    var body: some View {
        VStack(spacing: 0) {
            RafeSheetGrabber()
            VStack(alignment: .leading, spacing: 10) {
                header
                carousel
                RafeCarouselDots(
                    items: options,
                    selection: focus,
                    activeColor: focusedPalette.color(for: .accent),
                    inactiveColor: Color.rafeStroke.opacity(0.3),
                    reduceMotion: reduceMotion
                )
                footer
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                guard height > 1 else { return }
                contentHeight = height
            }
            .padding(.top, RafeSheetMetrics.bodyTop)
            .padding(.horizontal, RafeSheetMetrics.bodyHorizontal)
        }
        .padding(.bottom, RafeSheetMetrics.bottom)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
        .presentationDetents([sheetDetent])
        .presentationDragIndicator(.hidden)
        .presentationBackground {
            focusedPalette.color(for: .background)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: focus)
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
        .onAppear {
            store.refresh()
            focusedOption = store.current
        }
    }

    private var sheetDetent: PresentationDetent {
        guard contentHeight > 0 else { return .height(560) }
        let height = contentHeight
            + RafeSheetMetrics.grabberTop
            + RafeSheetMetrics.grabberHeight
            + RafeSheetMetrics.bodyTop
            + RafeSheetMetrics.bottom
            + bottomInset
        return height > Self.windowHeight * 0.9 ? .large : .height(height)
    }

    private static var windowHeight: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen.bounds.height ?? .greatestFiniteMagnitude
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text("Choose Rafe’s face")
                    .font(.rafeSerif(22, .bold))
                    .foregroundStyle(Color.rafeInk)
                Spacer(minLength: 8)
                Text("ALWAYS FREE").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.rafeSans(9.5, .bold))
                    .tracking(1.2)
                    .foregroundStyle(Color.rafeInk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.rafeButter))
                Button("Done") { dismiss() }
                    .font(.rafeSans(13, .semibold))
                    .foregroundStyle(Color.rafeMint)
                    .padding(.leading, 2)
            }
            Text("Pick the icon Rafe wears on your Home Screen. Change it whenever you like — it never touches your meals, levels or plan.")
                .font(.rafeSans(12.5))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var carousel: some View {
        let reduce = reduceMotion
        let dark = colorScheme == .dark
        return RafeSnapCarousel(
            items: options,
            selection: $focusedOption,
            itemSize: cardSize,
            spacing: 14,
            verticalPadding: 12,
            edgeToEdgeInset: 22,
            reduceMotion: reduce,
            scaleAmount: 0.08,
            tiltDegrees: 3,
            opacityDrop: 0.2
        ) { option in
            tile(option, dark: dark)
        }
    }

    private func tile(_ option: AppIconOption, dark: Bool) -> some View {
        let selected = store.current == option
        let palette = ThemeStore.palette(option.themeID, dark: dark)
        return Button {
            focusedOption = option
            select(option)
        } label: {
            VStack(spacing: 7) {
                AppIconThumb(option: option, size: 84)
                    .shadow(color: dark ? .clear : Color.rafeInk.opacity(0.14),
                            radius: dark ? 0 : 10,
                            y: dark ? 0 : 6)
                    .scaleEffect(selected ? 1.03 : 1)
                VStack(spacing: 7) {
                    Text(option.title)
                        .font(.rafeSans(13, .bold))
                        .foregroundStyle(palette.color(for: .textPrimary))
                        .multilineTextAlignment(.center)
                    Text(option.whisper)
                        .font(.rafeSans(10.5))
                        .foregroundStyle(palette.color(for: .textSecondary))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        badge("Free", foreground: .rafeInk, background: Color.rafeButter.opacity(0.8))
                        if option.isDark {
                            badge("DARK", foreground: .rafeLinen, background: Color.rafeInk)
                        }
                    }
                    Spacer(minLength: 0)
                    Text(selected ? "Current icon" : "Use this icon").lineLimit(1).minimumScaleFactor(0.8)
                        .font(.rafeSans(11.5, .semibold))
                        .foregroundStyle(palette.color(for: .onPrimary))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(palette.color(for: .primaryFill)))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .opacity(option == focus ? 1 : 0)
                .allowsHitTesting(option == focus)
                .accessibilityHidden(option != focus)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(selected ? palette.color(for: .accent) : palette.color(for: .hairline).opacity(0.6), lineWidth: selected ? 2 : 1)
            }
            .overlay(alignment: .topTrailing) {
                if selected {
                    Circle()
                        .fill(palette.color(for: .accent))
                        .frame(width: 22, height: 22)
                        .overlay {
                            AppIconGlyph(kind: .check, color: palette.color(for: .onPrimary))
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
        .accessibilityHint("Double tap to use this app icon.")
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
        VStack(alignment: .leading, spacing: 8) {
            Button { select(.meadow) } label: {
                Text("Reset to Meadow Linen").lineLimit(1).minimumScaleFactor(0.8)
                    .font(.rafeSans(12, .semibold))
                    .foregroundStyle(Color.rafeStroke)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().strokeBorder(Color.rafeHairline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(busy || !store.isSupported)

            VStack(alignment: .leading, spacing: 4) {
                note("Every icon is free — no Pro, no level, no coin.")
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
                RafeFeedback.haptic(.success)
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
                Text("Free").lineLimit(1).minimumScaleFactor(0.8)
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
        .buttonStyle(.rafePress)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("App icon, currently \(store.current.title), free")
        .sheet(isPresented: $showPicker) {
            AppIconPickerSheet()
        }
        .onAppear { store.refresh() }
    }
}

#Preview {
    AppIconRow()
        .padding(20)
        .background(Color.rafeLinen)
}
