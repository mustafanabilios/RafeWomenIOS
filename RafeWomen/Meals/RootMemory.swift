import SwiftUI
import Foundation
import SwiftData

struct RootSource: Equatable {
    let name: String; let portionLabel: String; let grams: Double?
    let kcal: Double; let p: Double; let c: Double; let f: Double; let date: Date
}

struct MealMemory: Codable, Identifiable, Equatable {
    let key: String
    var name: String; var portionLabel: String; var grams: Double?
    var kcalPerG: Double?; var pPerG: Double?; var cPerG: Double?; var fPerG: Double?
    var kcal: Double; var p: Double; var c: Double; var f: Double
    var count: Int; var lastUsed: Date
    var id: String { key }
    var scalable: Bool { grams != nil && kcalPerG != nil }

    func macros(at g: Double?) -> (kcal: Double, p: Double, c: Double, f: Double) {
        guard let g, scalable else { return (kcal, p, c, f) }
        return (kcalPerG! * g, pPerG! * g, cPerG! * g, fPerG! * g)
    }
}

enum RootNorm {
    private static let whitespacePattern = try! NSRegularExpression(pattern: "\\s+")
    private static let kilogramPattern = try! NSRegularExpression(pattern: "\\b(kg|kilograms?)\\b")
    private static let gramPattern = try! NSRegularExpression(pattern: "\\b(grams?|g)\\b")
    private static let quantityPattern = try! NSRegularExpression(
        pattern: "(\\d+(?:[.,]\\d+)?)\\s*(kilograms?|kg|grams?|g|ml)\\b",
        options: [.caseInsensitive]
    )

    static func key(_ s: String) -> String {
        var value = s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        value = whitespacePattern.stringByReplacingMatches(
            in: value, range: NSRange(value.startIndex..., in: value), withTemplate: " "
        )
        value = kilogramPattern.stringByReplacingMatches(
            in: value, range: NSRange(value.startIndex..., in: value), withTemplate: "kg"
        )
        value = gramPattern.stringByReplacingMatches(
            in: value, range: NSRange(value.startIndex..., in: value), withTemplate: "g"
        )
        return value.trimmingCharacters(in: .whitespaces)
    }

    static func grams(in rawLabel: String) -> Double? {
        // Any spelling of the unit ("جم", "غرام", "grams", "ग्राम") reads the same.
        let label = FoodUnitNormalizer.normalize(rawLabel)
        guard let match = quantityPattern.firstMatch(
            in: label, range: NSRange(label.startIndex..., in: label)
        ) else { return nil }
        let value = Double((label as NSString).substring(with: match.range(at: 1))
            .replacingOccurrences(of: ",", with: ".")) ?? 0
        let unit = (label as NSString).substring(with: match.range(at: 2)).lowercased()
        return unit == "kg" || unit.hasPrefix("kilogram") ? value * 1000 : value
    }
}

final class RootIndex: ObservableObject {
    static let shared = RootIndex()
    @Published private(set) var roots: [MealMemory] = []
    private var forgotten: Set<String> =
        Set(UserDefaults.standard.stringArray(forKey: "rafe.roots.forgotten") ?? [])
    private var lastMealFingerprint: [MealFingerprint]?
    private var lastSources: [RootSource]?

    private struct MealFingerprint: Equatable {
        let id: UUID
        let title: String
        let notes: String?
        let createdAt: Date
        let calories: Double
        let protein: Double
        let carbohydrates: Double
        let fat: Double
    }

    init() {
        if let cache = UserDefaults.standard.data(forKey: "rafe.roots.cache"),
           let list = try? JSONDecoder().decode([MealMemory].self, from: cache) {
            roots = list.filter { !forgotten.contains($0.key) }
        }
    }

    func rebuild(from meals: [Meal]) {
        let signpost = RafePerf.begin("RootIndex.rebuild")
        defer { RafePerf.end("RootIndex.rebuild", signpost) }
        let eligibleMeals = meals.filter { !$0.isPantryTemplate }
        let fingerprint = eligibleMeals.map {
            MealFingerprint(id: $0.id, title: $0.title, notes: $0.notes, createdAt: $0.createdAt,
                            calories: $0.calories, protein: $0.proteinGrams,
                            carbohydrates: $0.carbohydrateGrams, fat: $0.fatGrams)
        }
        if let lastMealFingerprint, lastMealFingerprint == fingerprint { return }
        lastMealFingerprint = fingerprint
        rebuildIndex(from: eligibleMeals.map(Self.source(for:)))
    }

    private var refreshTask: Task<Void, Never>?

    /// Rebuilds from the whole journal without holding up the screen: the
    /// meals are read and the index is built on a background context, and
    /// only the finished list comes back to the main thread.
    func refresh(container: ModelContainer) {
        RafePerf.event("RootIndex.refresh")
        refreshTask?.cancel()
        let forgotten = self.forgotten
        let previous = lastSources
        refreshTask = Task.detached(priority: .utility) { [weak self] in
            let context = ModelContext(container)
            let descriptor = FetchDescriptor<Meal>(predicate: #Predicate<Meal> { $0.isPantryTemplate == false })
            guard let meals = try? context.fetch(descriptor), !Task.isCancelled else { return }
            let sources = meals.map(RootIndex.source(for:))
            if let previous, previous == sources { return }
            let rebuilt = RootIndex.buildRoots(from: sources, forgotten: forgotten)
            let cache = try? JSONEncoder().encode(rebuilt)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                self?.apply(sources: sources, roots: rebuilt, cache: cache)
            }
        }
    }

    private func apply(sources: [RootSource], roots rebuilt: [MealMemory], cache: Data?) {
        lastSources = sources
        lastMealFingerprint = nil
        // Something forgotten while the list was being built stays forgotten.
        let visible = rebuilt.filter { !forgotten.contains($0.key) }
        guard roots != visible else { return }
        roots = visible
        if visible.count == rebuilt.count, let cache {
            UserDefaults.standard.set(cache, forKey: "rafe.roots.cache")
        } else {
            UserDefaults.standard.set(try? JSONEncoder().encode(visible), forKey: "rafe.roots.cache")
        }
    }

    static func source(for meal: Meal) -> RootSource {
        let grams = RootNorm.grams(in: meal.notes ?? "") ?? RootNorm.grams(in: meal.title)
        return RootSource(name: meal.title, portionLabel: grams.map { "\(Int($0)) g" } ?? "",
                          grams: grams, kcal: meal.calories, p: meal.proteinGrams,
                          c: meal.carbohydrateGrams, f: meal.fatGrams, date: meal.createdAt)
    }

    func rebuild(from sources: [RootSource]) {
        let signpost = RafePerf.begin("RootIndex.rebuild")
        defer { RafePerf.end("RootIndex.rebuild", signpost) }
        lastMealFingerprint = nil
        rebuildIndex(from: sources)
    }

    private func rebuildIndex(from sources: [RootSource]) {
        if let lastSources, lastSources == sources { return }
        lastSources = sources
        let rebuilt = Self.buildRoots(from: sources, forgotten: forgotten)
        guard roots != rebuilt else { return }
        roots = rebuilt
        UserDefaults.standard.set(try? JSONEncoder().encode(roots), forKey: "rafe.roots.cache")
    }

    /// The pure part of the index: no state, safe off the main thread.
    static func buildRoots(from sources: [RootSource], forgotten: Set<String>) -> [MealMemory] {
        var map: [String: MealMemory] = [:]
        for s in sources {
            let k = RootNorm.key(s.name)
            guard !forgotten.contains(k), !k.isEmpty else { continue }
            let g = s.grams ?? RootNorm.grams(in: s.portionLabel)
            var m = map[k] ?? MealMemory(key: k, name: s.name, portionLabel: s.portionLabel,
                grams: g, kcalPerG: nil, pPerG: nil, cPerG: nil, fPerG: nil,
                kcal: s.kcal, p: s.p, c: s.c, f: s.f, count: 0, lastUsed: s.date)
            if s.date >= m.lastUsed {
                m.name = s.name
                m.portionLabel = s.portionLabel
                m.grams = g
                m.kcal = s.kcal
                m.p = s.p
                m.c = s.c
                m.f = s.f
                if let g, g > 0 {
                    m.kcalPerG = s.kcal / g
                    m.pPerG = s.p / g
                    m.cPerG = s.c / g
                    m.fPerG = s.f / g
                }
            }
            m.count += 1
            m.lastUsed = max(m.lastUsed, s.date)
            map[k] = m
        }
        return map.values.sorted { $0.lastUsed > $1.lastUsed }
    }

    func search(_ q: String) -> [MealMemory] {
        let signpost = RafePerf.begin("RootIndex.search")
        defer { RafePerf.end("RootIndex.search", signpost) }
        let k = RootNorm.key(q)
        guard k.count >= 2 else { return [] }
        return roots
            .filter { $0.key.contains(k) }
            .map { ($0, score($0, k)) }
            .sorted { $0.1 > $1.1 }
            .prefix(5)
            .map { $0.0 }
    }

    private func score(_ m: MealMemory, _ k: String) -> Double {
        let prefix = m.key.hasPrefix(k) ? 3.0 : 0.0
        let days = Date().timeIntervalSince(m.lastUsed) / 86400
        return prefix + 1 + min(Double(m.count), 10) * 0.2 + max(0, 1 - days / 30)
    }

    func forget(_ m: MealMemory) { forget(key: m.key) }

    func forget(key: String) {
        forgotten.insert(key)
        UserDefaults.standard.set(Array(forgotten), forKey: "rafe.roots.forgotten")
        roots.removeAll { $0.key == key }
        Task { @MainActor in RafeFeedback.haptic(.soft()) }
        UserDefaults.standard.set(try? JSONEncoder().encode(roots), forKey: "rafe.roots.cache")
    }

    func clear() {
        refreshTask?.cancel()
        roots = []
        forgotten.removeAll()
        lastMealFingerprint = nil
        lastSources = nil
        UserDefaults.standard.removeObject(forKey: "rafe.roots.cache")
        UserDefaults.standard.removeObject(forKey: "rafe.roots.forgotten")
    }
}

extension Notification.Name {
    static let rafeMealsChanged = Notification.Name("rafeMealsChanged")
}

struct RootGlyph: View {
    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height * 0.42)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3, y: c.y - 3, width: 6, height: 6)),
                     with: .color(Color.rafeBrand))
            var stem = Path()
            stem.move(to: c)
            stem.addLine(to: .init(x: c.x, y: size.height * 0.12))
            ctx.stroke(stem, with: .color(Color.rafeBrand), lineWidth: 1.6)
            for dx in [-4.0, 4.0] {
                var r = Path()
                r.move(to: c)
                r.addQuadCurve(to: .init(x: c.x + dx, y: size.height * 0.86),
                               control: .init(x: c.x + dx * 0.4, y: size.height * 0.66))
                ctx.stroke(r, with: .color(Color.rafeBrand.opacity(0.7)), lineWidth: 1.4)
            }
        }
        .frame(width: 18, height: 18)
    }
}

struct RootResultsPanel: View {
    let roots: [MealMemory]
    var pantry: [(id: UUID, name: String, sub: String)]
    var onRoot: (MealMemory) -> Void
    var onPantry: (UUID) -> Void
    var onForget: (MealMemory) -> Void
    @State private var forgetting: String? = nil

    var body: some View {
        VStack(spacing: 0) {
            ForEach(roots) { m in
                if forgetting == m.key {
                    HStack {
                        Text("forget this plate?").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.rafeSub)
                        Spacer()
                        Button("keep") { withAnimation(.rafeFade) { forgetting = nil } }
                            .font(.system(size: 11.5, weight: .bold)).foregroundStyle(Color.rafeSub)
                        Button("forget") {
                            withAnimation(.rafeFade) { forgetting = nil }
                            onForget(m)
                        }
                        .font(.system(size: 11.5, weight: .bold)).foregroundStyle(Color.rafeBerry)
                    }
                    .padding(13)
                } else {
                    Button {
                        guard forgetting == nil else { return }
                        onRoot(m)
                    } label: {
                        HStack(spacing: 10) {
                            RootGlyph()
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.name).font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.rafeStroke).lineLimit(1)
                                Text(m.portionLabel.isEmpty
                                     ? "\(Int(m.kcal)) kcal"
                                     : "\(m.portionLabel) · \(Int(m.kcal)) kcal")
                                    .font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.rafeSub)
                            }
                            Spacer()
                            Text("remembered").font(.system(size: 8.5, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                                .tracking(0.8).foregroundStyle(Color.rafeBrand)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(Color.rafeBrand.opacity(0.1)))
                        }
                        .padding(13)
                    }
                    .buttonStyle(.rafePress)
                    .simultaneousGesture(LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                        withAnimation(.rafeFade) { forgetting = m.key }
                    })
                }
                if m.id != roots.last?.id || !pantry.isEmpty { Divider().opacity(0.4) }
            }
            ForEach(Array(pantry.enumerated()), id: \.offset) { _, pm in
                Button { onPantry(pm.id) } label: {
                    HStack(spacing: 10) {
                        PantryMark().stroke(Color.rafeBrand, style: .init(lineWidth: 1.5))
                            .frame(width: 14, height: 16)
                        Text(pm.name).font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color.rafeStroke).lineLimit(1)
                        Spacer()
                        Text("saved").font(.system(size: 8.5, weight: .bold)).tracking(0.8).lineLimit(1).minimumScaleFactor(0.8)
                            .foregroundStyle(Color.rafeStroke)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(Color.rafeButter.opacity(0.35)))
                    }
                    .padding(13)
                }
                .buttonStyle(.rafePress)
                if pm.id != pantry.last?.id { Divider().opacity(0.4) }
            }
            if roots.isEmpty && pantry.isEmpty {
                Text("no roots yet — Rafe will remember this plate once logged.")
                    .font(.themeSerif(size: 12.5, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub).padding(14)
            }
        }
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.rafeSurf))
        .shadow(color: Color.rafeStroke.opacity(0.1), radius: 18, y: 8)
    }
}

struct OfflineBreakdown: View {
    let memory: MealMemory
    var mealType: String
    var onAdd: (((kcal: Double, p: Double, c: Double, f: Double, grams: Double?)) -> Void)? = nil
    var footerLine: String? = nil
    var onDismiss: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var grams: Double? = nil

    private var m: (kcal: Double, p: Double, c: Double, f: Double) { memory.macros(at: grams) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(memory.name).font(.themeSerif(size: 22, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
            Text("from your garden’s memory — no analysis needed · remembered · offline")
                .font(.themeSerif(size: 11, weight: .medium).italic())
                .foregroundStyle(Color.rafeBrand)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(Int(m.kcal))").font(.system(size: 34, weight: .heavy, design: .serif))
                    .foregroundStyle(Color.rafeBrand)
                    .contentTransition(reduceMotion ? .identity : .numericText(value: m.kcal))
                    .animation(reduceMotion ? nil : .rafeFade, value: m.kcal)
                Text("kcal").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.rafeSub)
            }
            .padding(.top, 4)
            HStack(spacing: 14) {
                macro("P", m.p, Color.rafeBrand)
                macro("C", m.c, Color.rafeButter)
                macro("F", m.f, Color.rafePeri)
            }
            if memory.scalable {
                HStack(spacing: 10) {
                    Button { step(-25) } label: { stepLabel("−") }
                    Text("\(Int(grams ?? memory.grams ?? 0)) g")
                        .font(.system(size: 14, weight: .bold)).foregroundStyle(Color.rafeStroke)
                    Button { step(25) } label: { stepLabel("＋") }
                    Text("rescales instantly, offline")
                        .font(.system(size: 10.5, weight: .medium)).foregroundStyle(Color.rafeSub)
                }
                .padding(.top, 6)
            } else {
                Text(memory.portionLabel.isEmpty ? "usual portion" : memory.portionLabel)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.rafeSub).padding(.top, 4)
            }
            if let onAdd {
                Button { onAdd(memoPayload); onDismiss() } label: {
                    Text("Add to today").font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(Color.rafeOnBrand).frame(maxWidth: .infinity)
                        .padding(.vertical, 15).background(Capsule().fill(Color.rafeBrand))
                }
                .padding(.top, 10)
            } else if let footerLine {
                Text(footerLine).font(.themeSerif(size: 11, weight: .medium).italic())
                    .foregroundStyle(Color.rafeSub).padding(.top, 8)
            }
        }
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.rafeSurf))
        .onAppear { grams = memory.grams }
    }

    private var memoPayload: (kcal: Double, p: Double, c: Double, f: Double, grams: Double?) {
        (m.kcal, m.p, m.c, m.f, memory.scalable ? grams : nil)
    }

    private func step(_ d: Double) {
        guard let base = memory.grams else { return }
        grams = min(2000, max(25, (grams ?? base) + d))
    }

    private func stepLabel(_ t: String) -> some View {
        Text(t).font(.system(size: 16, weight: .bold)).foregroundStyle(Color.rafeStroke)
            .frame(width: 40, height: 40).background(Circle().fill(Color.rafeOat))
    }

    private func macro(_ t: String, _ v: Double, _ c: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(c).frame(width: 9, height: 9)
            Text("\(t) \(Int(v))g").font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
                .contentTransition(reduceMotion ? .identity : .numericText(value: v))
                .animation(reduceMotion ? nil : .rafeFade, value: v)
        }
    }
}
