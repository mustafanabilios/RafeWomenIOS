import SwiftUI

struct PictureBook: View {
    var onClose: () -> Void
    var onReplayStory: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var mode = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("A little picture book")
                        .font(.themeSerif(size: 20, weight: .bold))
                        .foregroundStyle(Theme.textPrimary)
                    Text("Five small ways to know your meadow")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 36, height: 36)
                        .background(Theme.surfaceInset, in: Circle())
                }
                .accessibilityLabel("Close picture book")
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)

            Group {
                switch mode {
                case 0:
                    page(mode: 0, title: "One meal, one petal",
                         text: "Tell Rafe about breakfast, and a petal pops. Three meals — a full flower.",
                         hint: "count them as they pop ↑")
                case 1:
                    page(mode: 1, title: "Colors are your plate",
                         text: "Moss = strong food · Butter = energy · Periwinkle = cozy fats. Your flower paints itself.")
                case 2:
                    page(mode: 2, title: "The size your body asked for",
                         text: "Small bud, full bloom, or a wide bloom when you were hosting — every size is a good flower.")
                case 3:
                    page(mode: 3, title: "Watered days carry dew",
                         text: "Log your glasses, and a little dewdrop shines on your bloom.")
                default:
                    page(mode: 4, title: "Rest, then bloom again",
                         text: "Missed days are resting soil on your cycle wreath — gardens rest too.",
                         hint: "grown-ups: hold your meadow to see the numbers")
                }
            }
            .id(mode)
            .transition(.opacity)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 22)

            HStack(spacing: 9) {
                ForEach(0..<5, id: \.self) { index in
                    Button {
                        withAnimation(reduceMotion ? nil : MeadowMotion.spring) { mode = index }
                    } label: {
                        Capsule()
                            .fill(index == mode ? Theme.accent : Theme.track)
                            .frame(width: index == mode ? 22 : 7, height: 7)
                    }
                    .buttonStyle(.rafePress)
                    .accessibilityLabel("Page \(index + 1) of 5")
                    .accessibilityAddTraits(index == mode ? .isSelected : [])
                }
            }
            .padding(.bottom, 18)

            HStack(spacing: 12) {
                Button {
                    withAnimation(reduceMotion ? nil : MeadowMotion.spring) {
                        mode = (mode + 4) % 5
                    }
                } label: {
                    Image(systemName: "chevron.backward")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 48, height: 46)
                        .background(Theme.surface, in: Capsule())
                }
                .accessibilityLabel("Previous page")

                Button {
                    withAnimation(reduceMotion ? nil : MeadowMotion.spring) {
                        mode = (mode + 1) % 5
                    }
                } label: {
                    HStack(spacing: 7) {
                        Text(mode == 4 ? "Start again" : "Next page").lineLimit(1).minimumScaleFactor(0.8)
                            .font(.system(size: 14, weight: .semibold))
                        Image(systemName: mode == 4 ? "arrow.counterclockwise" : "chevron.forward")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Theme.onPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(Theme.primaryFill, in: Capsule())
                }

                Button(action: onReplayStory) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 48, height: 46)
                        .background(Theme.surface, in: Capsule())
                }
                .accessibilityLabel("Watch the first story again")
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)

            Button(action: onReplayStory) {
                Text("Watch the first story again")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.bottom, 18)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.ignoresSafeArea())
    }

    private func page(mode: Int, title: String, text: String, hint: String? = nil) -> some View {
        VStack(spacing: 18) {
            Spacer(minLength: 12)
            illustration(mode: mode)
                .frame(height: 214)
                .accessibilityHidden(true)
            Text(title)
                .font(.themeSerif(size: 23, weight: .bold))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textPrimary)
            Text(text)
                .font(.system(size: 15, weight: .medium))
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let hint {
                Text(hint)
                    .font(.themeSerif(size: 11, weight: .semibold).italic())
                    .foregroundStyle(Theme.accent)
                    .padding(.top, 1)
            }
            Spacer(minLength: 12)
        }
    }

    @ViewBuilder
    private func illustration(mode: Int) -> some View {
        switch mode {
        case 0:
            ZStack {
                Circle().stroke(Theme.track, style: StrokeStyle(lineWidth: 2, dash: [3, 5]))
                    .frame(width: 172, height: 172)
                pictureFlower(petals: 3, color: Theme.protein)
                    .frame(width: 96, height: 96)
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .offset(x: 61, y: -65)
            }
        case 1:
            HStack(spacing: 14) {
                colorFlower("Moss", color: Theme.protein)
                colorFlower("Butter", color: Theme.butter)
                colorFlower("Periwinkle", color: Theme.periwinkle)
            }
        case 2:
            HStack(alignment: .bottom, spacing: 22) {
                sizeFlower(size: 44, title: "bud")
                sizeFlower(size: 76, title: "bloom")
                sizeFlower(size: 104, title: "wide")
            }
        case 3:
            ZStack {
                pictureFlower(petals: 5, color: Theme.aquaMist)
                    .frame(width: 116, height: 116)
                Circle().fill(Theme.aquaMist)
                    .frame(width: 17, height: 17)
                    .overlay(Circle().strokeBorder(Theme.surface, lineWidth: 3))
                    .offset(x: 51, y: -30)
                Image(systemName: "drop.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.onSupport)
                    .offset(x: 51, y: -30)
            }
        default:
            ZStack {
                Circle().stroke(Theme.track, style: StrokeStyle(lineWidth: 2, dash: [4, 6]))
                    .frame(width: 182, height: 182)
                ForEach(0..<5, id: \.self) { index in
                    let angle = Double(index) / 5 * 2 * .pi - .pi / 2
                    pictureFlower(petals: 4, color: index.isMultiple(of: 2) ? Theme.petal : Theme.butter)
                        .frame(width: 35, height: 35)
                        .offset(x: cos(angle) * 91, y: sin(angle) * 91)
                }
                Image(systemName: "leaf")
                    .font(.system(size: 27, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
        }
    }

    private func pictureFlower(petals: Int, color: Color) -> some View {
        ZStack {
            ForEach(0..<petals, id: \.self) { index in
                Ellipse()
                    .fill(color.opacity(0.88))
                    .frame(width: 23, height: 39)
                    .offset(y: -15)
                    .rotationEffect(.degrees(Double(index) * 360 / Double(max(petals, 1))))
            }
            Circle().fill(Theme.surface)
                .overlay(Circle().strokeBorder(color, lineWidth: 2))
                .frame(width: 17, height: 17)
        }
    }

    private func colorFlower(_ label: String, color: Color) -> some View {
        VStack(spacing: 12) {
            pictureFlower(petals: 5, color: color)
                .frame(width: 54, height: 54)
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func sizeFlower(size: CGFloat, title: String) -> some View {
        VStack(spacing: 10) {
            pictureFlower(petals: 5, color: Theme.petal)
                .frame(width: size, height: size)
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Theme.textSecondary)
        }
    }
}
