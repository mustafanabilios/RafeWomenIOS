import SwiftUI
import UIKit
import PhotosUI

struct LeafCorner: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY), control: CGPoint(x: r.maxX * 0.45, y: r.maxY * 0.45))
        return p
    }
}

struct PetalRing: View {
    var scale: CGFloat = 1
    var body: some View {
        ZStack { ForEach(0..<5, id: \.self) { i in
            Ellipse().fill(Color.rafeBrand.opacity(0.9)).frame(width: 18, height: 26)
                .offset(y: -29).rotationEffect(.degrees(Double(i) * 72))
        } }.scaleEffect(scale)
    }
}

struct GardenCameraOverlay: View {
    var onCapture: (UIImage) -> Void
    var onShutter: () -> Void
    var onDescribe: () -> Void
    var onDismiss: () -> Void
    var torchOn: Bool
    var onTorch: () -> Void
    var grabImage: () -> UIImage?
    var isActive: Bool = true
    var hasTorch: Bool = true

    @State private var blinking = false
    @State private var flew = false
    @State private var echoOn = false
    @State private var isCapturing = false
    @State private var tipIndex = 0
    @State private var pickerItem: PhotosPickerItem?
    @State private var selectedPhotoItems: [PhotosPickerItem] = []
    @State private var showingPicker = false
    @State private var loadingPick = false
    @State private var loadingPulse = false
    @State private var echoMessage = "the meadow saw your plate 🌿"
    @Namespace private var ns
    @Environment(\.accessibilityReduceMotion) private var reduce
    private let tips = ["natural light flatters the plate…",
                        "straight from above, blooms read best…",
                        "one plate, one story — keep it simple…"]
    private let tipTimer = Timer.publish(every: 4.2, on: .main, in: .common).autoconnect()
    private var rafeMint: Color { Color.rafeBrand }

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width * 0.86, g.size.height * 0.42)
            let photoCenterX = max(60, g.size.width / 2 - 100)
            ZStack {
                if isActive {
                    RadialGradient(colors: [.clear, Color.rafeStroke.opacity(0.62)],
                                   center: .init(x: 0.5, y: 0.46),
                                   startRadius: side * 0.55, endRadius: g.size.height * 0.75)
                        .allowsHitTesting(false)
                    frame(side: side).position(x: g.size.width / 2, y: g.size.height * 0.44)
                    VStack(spacing: 6) {
                        Text("let the plate rest inside the garden frame")
                            .font(.system(size: 15, weight: .semibold, design: .serif).italic())
                            .foregroundStyle(Color.rafeLinen.opacity(0.95))
                        Text(loadingPick ? "Rafe is looking at your plate…" : tips[tipIndex])
                            .id(loadingPick ? "loading-photo" : "tip-\(tipIndex)")
                            .font(.system(size: 11, weight: .medium, design: .serif).italic())
                            .foregroundStyle(Color.rafeLinen.opacity(0.66))
                            .scaleEffect(loadingPick && !reduce && loadingPulse ? 1.03 : 1)
                            .animation(reduce ? nil : .easeInOut(duration: 0.85), value: loadingPulse)
                            .transition(.opacity)
                    }
                    .position(x: g.size.width / 2, y: g.size.height * 0.44 + side * 0.53 + 34)
                    photoPicker.position(x: photoCenterX, y: g.size.height - 150)
                    Text("or from your photos")
                        .font(.system(size: 11, weight: .medium, design: .serif).italic())
                        .foregroundStyle(Color.rafeLinen.opacity(0.66))
                        .lineLimit(1)
                        .frame(width: 112)
                        .minimumScaleFactor(0.78)
                        .position(x: photoCenterX, y: g.size.height - 108)
                    shutter.position(x: g.size.width / 2, y: g.size.height - 150)
                    thumbBox.position(x: g.size.width - 46, y: g.size.height - 150)
                    Button(action: onDescribe) {
                        Text("or describe it in words")
                            .font(.system(size: 12.5, weight: .semibold, design: .serif).italic())
                            .foregroundStyle(Color.rafeLinen.opacity(0.9))
                            .padding(.horizontal, 20).padding(.vertical, 12)
                            .background(Capsule().fill(Color.rafeStroke.opacity(0.5)))
                            .background(Capsule().fill(.ultraThinMaterial.opacity(0.4)))
                    }
                    .position(x: g.size.width / 2, y: g.size.height - 74)
                    if echoOn {
                        Text(echoMessage)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 9)
                            .background(Capsule().fill(Color.rafeBrand))
                            .position(x: g.size.width / 2, y: 108)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                topBar.position(x: g.size.width / 2, y: 62)
            }
            .onReceive(tipTimer) { _ in
                guard isActive else { return }
                guard !reduce else { tipIndex = (tipIndex + 1) % tips.count; return }
                withAnimation(.easeInOut(duration: 0.5)) { tipIndex = (tipIndex + 1) % tips.count }
            }
            .onChange(of: isActive) { _, active in
                if !active {
                    blinking = false
                    flew = false
                    echoOn = false
                    isCapturing = false
                }
            }
            .onChange(of: selectedPhotoItems) { _, items in
                pickerItem = items.first
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                loadingPick = true
                Task {
                    defer {
                        loadingPick = false
                        pickerItem = nil
                        selectedPhotoItems = []
                        showingPicker = false
                    }
                    guard let data = try? await item.loadTransferable(type: Data.self),
                          let image = UIImage(data: data) else {
                        echo("that photo couldn't be read — try another one.")
                        return
                    }
                    onCapture(image)
                }
            }
            .onChange(of: loadingPick) { _, isLoading in
                guard !reduce else {
                    loadingPulse = false
                    return
                }
                if isLoading {
                    withAnimation(.easeInOut(duration: 0.85).repeatForever(autoreverses: true)) {
                        loadingPulse = true
                    }
                } else {
                    withAnimation(.easeOut(duration: 0.18)) { loadingPulse = false }
                }
            }
        }
    }

    private func frame(side: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 34, style: .continuous)
            .fill(RadialGradient(colors: [Color.rafeBrand.opacity(0.10), .clear],
                                 center: .center, startRadius: 0, endRadius: side * 0.7))
            .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous)
                .stroke(Color.rafeBrand.opacity(0.65), lineWidth: 1.5))
            .frame(width: side, height: side * 1.06)
            .overlay { ForEach(0..<4, id: \.self) { i in
                LeafCorner().stroke(Color.rafeBrand, style: .init(lineWidth: 2.4, lineCap: .round))
                    .frame(width: 34, height: 34)
                    .scaleEffect(x: i == 1 || i == 3 ? -1 : 1, y: i >= 2 ? -1 : 1)
                    .offset(x: (i == 1 || i == 3 ? 1 : -1) * (side / 2 - 6),
                            y: (i >= 2 ? 1 : -1) * (side * 0.53 - 6))
            } }
    }

    private var topBar: some View {
        HStack {
            Button(action: onDismiss) {
                Image(systemName: "chevron.left").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .frame(width: 44, height: 44).background(Circle().fill(Color.rafeLinen.opacity(0.92)))
            }
            .buttonStyle(.plain)
            Spacer()
            if hasTorch {
                Button(action: { onTorch(); UISelectionFeedbackGenerator().selectionChanged() }) {
                    Image(systemName: torchOn ? "flame.fill" : "flame")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(torchOn ? Color.rafeStroke : Color.rafeBrand)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(torchOn ? Color.rafeButter : Color.rafeStroke.opacity(0.55)))
                }
                .buttonStyle(.plain)
            }
        }.padding(.horizontal, 20)
    }

    private var photoPicker: some View {
        Button {
            showingPicker = true
        } label: {
            Image(systemName: "photo")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(rafeMint)
                .frame(width: 52, height: 52)
                .background(Circle().fill(Color.rafeLinen))
                .scaleEffect(loadingPick && !reduce && loadingPulse ? 1.03 : 1)
                .animation(reduce ? nil : .easeInOut(duration: 0.85), value: loadingPulse)
        }
        .buttonStyle(.plain)
        .disabled(loadingPick)
        .accessibilityLabel("Choose a photo from your library")
        .photosPicker(
            isPresented: $showingPicker,
            selection: $selectedPhotoItems,
            maxSelectionCount: 1,
            matching: .images,
            photoLibrary: .shared()
        )
    }

    private func echo(_ message: String) {
        echoMessage = message
        withAnimation(reduce ? nil : .easeInOut(duration: 0.2)) { echoOn = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation(reduce ? nil : .easeInOut(duration: 0.2)) { echoOn = false }
        }
    }

    private var shutter: some View {
        Button(action: capture) {
            ZStack {
                PetalRing(scale: blinking ? 0.72 : 1)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: blinking)
                Circle().fill(Color.rafeLinen)
                    .frame(width: 58, height: 58)
                    .scaleEffect(blinking ? 0.9 : 1)
                    .shadow(color: Color.rafeStroke.opacity(0.45), radius: 8, y: 4)
                if !flew {
                    Color.clear.matchedGeometryEffect(id: "cap", in: ns)
                }
            }.frame(width: 86, height: 86)
        }
        .buttonStyle(.plain)
        .disabled(isCapturing)
        .accessibilityLabel("Take photo")
    }

    private var thumbBox: some View {
        Group {
            if flew {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.rafeOat)
                    .overlay(Image(systemName: "leaf.fill").foregroundStyle(Color.rafeBrand.opacity(0.6)))
                    .frame(width: 52, height: 52)
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.rafeLinen.opacity(0.85), lineWidth: 2))
                    .matchedGeometryEffect(id: "cap", in: ns)
            }
        }
    }

    private func capture() {
        guard !isCapturing, grabImage() != nil else { return }
        isCapturing = true
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.4)
        if reduce {
            echoOn = false
            onShutter()
            return
        }
        blinking = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) {
            blinking = false
            withAnimation(.spring(response: 0.45, dampingFraction: 0.82, blendDuration: 0.25)) {
                flew = true
                echoOn = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) {
                echoOn = false
                onShutter()
            }
        }
    }
}
