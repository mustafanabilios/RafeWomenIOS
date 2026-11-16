//
//  ProfileAvatar.swift
//  RafeWomen
//
//  The one profile picture Home and You both draw. The photo stays in
//  RafeOnboardingData; when there is none, a preset is drawn in the active
//  palette, so the two surfaces can never disagree.
//

import SwiftUI
import UIKit

// MARK: - Choice

enum ProfileAvatarChoice: String, CaseIterable, Identifiable, Codable {
    case bud, sprig, petal, leaf, bloom, custom

    var id: String { rawValue }
    static let presets: [ProfileAvatarChoice] = [.bud, .sprig, .petal, .leaf, .bloom]
    static let fallbackPreset: ProfileAvatarChoice = .bud

    var title: String {
        switch self {
        case .bud: "Bud"
        case .sprig: "Sprig"
        case .petal: "Petal"
        case .leaf: "Leaf"
        case .bloom: "Bloom"
        case .custom: "Your photo"
        }
    }
}

// MARK: - Decoded photo cache

/// Decodes the stored 256px JPEG once, off the main thread, so no view ever
/// builds a UIImage inside its body. Main-actor bound because it publishes.
@MainActor
final class ProfileAvatarImageCache: ObservableObject {
    static let shared = ProfileAvatarImageCache()

    @Published private(set) var image: UIImage?

    private var source: Data?
    private var task: Task<Void, Never>?

    func update(with data: Data?) {
        guard data != source else { return }
        source = data
        task?.cancel()
        guard let data else {
            image = nil
            return
        }
        task = Task.detached(priority: .userInitiated) { [data] in
            let decoded = UIImage(data: data)?.preparingForDisplay()
            await MainActor.run {
                ProfileAvatarImageCache.shared.finishDecoding(decoded, for: data)
            }
        }
    }

    private func finishDecoding(_ decoded: UIImage?, for data: Data) {
        guard source == data else { return }
        image = decoded
    }
}

// MARK: - Preset art

/// Vector stand-ins drawn from theme tokens only, so every user has a picture
/// before she chooses a photo and none of it needs an asset.
struct ProfileAvatarPresetArt: View {
    let choice: ProfileAvatarChoice

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                Circle().fill(background)
                Circle().fill(RadialGradient(colors: [.white.opacity(0.22), .clear],
                                             center: .topLeading,
                                             startRadius: 0,
                                             endRadius: s * 0.8))
                glyph(s)
            }
            .frame(width: s, height: s)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var background: Color {
        switch choice {
        case .bud: Theme.brandTint
        case .sprig: Theme.accent
        case .petal: Theme.petal
        case .leaf: Theme.butter
        case .bloom, .custom: Color.rafePlum
        }
    }

    @ViewBuilder
    private func glyph(_ s: CGFloat) -> some View {
        switch choice {
        case .bud:
            Image(systemName: "camera.macro")
                .font(.system(size: s * 0.46, weight: .semibold))
                .foregroundStyle(Theme.accent)
        case .sprig:
            Image(systemName: "laurel.leading")
                .font(.system(size: s * 0.50, weight: .semibold))
                .foregroundStyle(Theme.onPrimary)
        case .petal:
            Image(systemName: "drop.fill")
                .font(.system(size: s * 0.42))
                .rotationEffect(.degrees(200))
                .foregroundStyle(Theme.onPetal)
        case .leaf:
            // Butter turns neutral in Ivory & Onyx and Velvet & Verdigris, so
            // the ink token reads on it in every palette where the accent would
            // sink into it.
            LevelGlyphView(glyph: .leaf, color: Theme.onSupport)
                .frame(width: s * 0.56, height: s * 0.56)
        case .bloom:
            LevelGlyphView(glyph: .bloom, color: Theme.petal)
                .frame(width: s * 0.60, height: s * 0.60)
        case .custom:
            Image(systemName: "camera.fill")
                .font(.system(size: s * 0.34))
                .foregroundStyle(Theme.onScrim)
        }
    }
}

// MARK: - Shared avatar

struct ProfileAvatarView: View {
    @EnvironmentObject private var data: RafeOnboardingData
    @ObservedObject private var cache = ProfileAvatarImageCache.shared

    let size: CGFloat

    var body: some View {
        Group {
            if data.resolvedAvatar == .custom, let image = cache.image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ProfileAvatarPresetArt(choice: data.resolvedAvatar == .custom ? .fallbackPreset : data.resolvedAvatar)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityLabel(Text("Profile picture"))
    }
}
