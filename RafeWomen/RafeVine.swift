import SwiftUI
struct VineLeaf: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 20
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: r.minX + x*s, y: r.minY + y*s) }
        var path = Path()
        path.move(to: p(10, 18))
        path.addCurve(to: p(18, 5), control1: p(10, 10), control2: p(13, 6))
        path.addCurve(to: p(10, 18), control1: p(18, 13), control2: p(15, 17))
        path.closeSubpath()
        return path
    }
}
struct RafeVine: View {
    let step: Int                      // 0...3 index of the current step
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var beat = false
    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<4) { i in
                node(i)
                if i < 3 {
                    ZStack(alignment: .leading) {
                        Rectangle().fill(Color.rafeTrack).frame(height: 2)
                        Rectangle().fill(Color.rafeBrand).frame(height: 2)
                            .scaleEffect(x: i < step ? 1 : 0, y: 1, anchor: .leading)
                            .animation(.rafeSpring, value: step)
                    }
                    .frame(height: 2)
                }
            }
        }
        .frame(height: 20)
        .onAppear {
            guard !reduce else { return }
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { beat = true }
        }
    }
    @ViewBuilder private func node(_ i: Int) -> some View {
        let state = i < step ? 2 : (i == step ? 1 : 0)   // 2 done · 1 now · 0 todo
        ZStack {
            VineLeaf().fill(state == 2 ? Color.rafeAccent : Color.clear)
            VineLeaf().stroke(Color.rafeBrand,
                              style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
        }
        .opacity(state == 0 ? 0.28 : 1)
        .scaleEffect(state == 1 ? (beat ? 0.86 : 0.72) : 1)
        .frame(width: 20, height: 20)
    }
}