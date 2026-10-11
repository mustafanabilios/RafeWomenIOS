//
//  AddMealSheet.swift
//  RafeWomen
//
//  The Add Meal action, redesigned as a single composer: type a meal
//  naturally, pick the slot, tap quick suggestions or recents, then
//  analyze. Camera, scan and saved meals ride the same NavigationStack
//  routes and permission gating as before, and every input still lands
//  on the shared review screen before anything is saved.
//

import SwiftUI
import SwiftData

struct AddMealSheet: View {

    private enum Route: Hashable {
        case camera
        case scan
        case savedMeals
        case manualEntry
        case review(MealDraft)
    }

    /// The slot Home suggests (the current-time meal). When nil, the
    /// app's existing default-by-time logic applies.
    var initialMealType: MealType?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var path: [Route] = []
    @State private var deniedPermission: DeniedPermission?

    @State private var mealText = ""
    @State private var selectedMealType: MealType = MealDraft.guessedMealType()
    @State private var isRecentsOpen = false
    @State private var isAnalyzing = false
    @State private var errorText: String?
    @State private var chipPulse = 0

    @FocusState private var isInputFocused: Bool

    /// The existing meal history, read-only: it feeds quick suggestions
    /// and the recents list. Nothing here writes back.
    @Query private var allMeals: [Meal]

    private let analysisService: AIService = AIServiceFactory.makeDefault()

    init(initialMealType: MealType? = nil) {
        self.initialMealType = initialMealType
        _allMeals = Query()
    }

    // MARK: - Derived state (pure model, no side effects)

    private var historyEntries: [AddMealPresentationModel.HistoryEntry] {
        allMeals.map { meal in
            .init(title: meal.title, mealType: meal.mealType, date: meal.createdAt)
        }
    }

    private var suggestions: [String] {
        AddMealPresentationModel.suggestions(for: selectedMealType, history: historyEntries)
    }

    private var recents: [AddMealPresentationModel.HistoryEntry] {
        AddMealPresentationModel.recents(for: selectedMealType, history: historyEntries)
    }

    private var canAnalyze: Bool {
        !mealText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - Body

    var body: some View {
        NavigationStack(path: $path) {
            composer
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .camera:
                        CameraCaptureView(service: analysisService) { draft in
                            path.append(.review(draft))
                        }
                    case .scan:
                        ScanPhotoView(service: analysisService) { draft in
                            path.append(.review(draft))
                        }
                    case .savedMeals:
                        SavedMealsView { draft in
                            path.append(.review(draft))
                        }
                    case .manualEntry:
                        ManualEntryView(mealType: $selectedMealType) { draft in
                            path.append(.review(draft))
                        }
                    case .review(let draft):
                        MealReviewView(initialDraft: draft) {
                            dismiss()
                        }
                    }
                }
        }
        .background(HomeTheme.background.ignoresSafeArea())
        .alert(alertTitle, isPresented: Binding(
            get: { deniedPermission != nil },
            set: { isPresented in if !isPresented { deniedPermission = nil } }
        )) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            Button("Not now", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }

    // MARK: - Composer

    private var composer: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AddMealHeader(onClose: { dismiss() })
                    .padding(.bottom, 2)

                MealTypeMenu(selection: $selectedMealType)

                MealInputCard(
                    text: $mealText,
                    mealType: selectedMealType,
                    focus: $isInputFocused,
                    isRecentsOpen: $isRecentsOpen,
                    onCamera: { openCamera() },
                    onBarcode: { openPhotoLibrary() },
                    onSavedMeals: { path.append(.savedMeals) }
                )

                if let errorText {
                    RafeInfoNote(iconName: "exclamationmark.triangle", text: errorText)
                        .transition(.opacity)
                }

                if isRecentsOpen {
                    RecentsList(entries: recents) { entry in
                        mealText = entry.title
                        withAnimation(.easeInOut(duration: 0.2)) {
                            isRecentsOpen = false
                        }
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                } else {
                    SuggestionChips(
                        mealType: selectedMealType,
                        suggestions: suggestions,
                        text: mealText,
                        onToggle: { chip in
                            mealText = AddMealPresentationModel.text(byToggling: chip, in: mealText)
                            chipPulse += 1
                        }
                    )
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // Breathing room so content never sticks to the actions.
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, HomeTheme.screenPadding)
            .padding(.top, 4)
        }
        .scrollDismissesKeyboard(.interactively)
        .sensoryFeedback(.selection, trigger: chipPulse)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BottomActions(
                canAnalyze: canAnalyze,
                isAnalyzing: isAnalyzing,
                reduceTransparency: reduceTransparency,
                reduceMotion: reduceMotion,
                onAnalyze: { analyze() },
                onManual: {
                    // The "+" circle opens the manual-entry page; its
                    // draft flows into the shared review screen like
                    // every other input method.
                    path.append(.manualEntry)
                }
            )
        }
        .onAppear {
            if let initialMealType {
                selectedMealType = initialMealType
            }
        }
    }

    // MARK: - Analyze (same service call and destination as before)

    private func analyze() {
        guard canAnalyze, !isAnalyzing else { return }
        isAnalyzing = true
        errorText = nil
        let text = mealText
        let slot = selectedMealType
        Task {
            do {
                let result = try await analysisService.analyzeMealText(text)
                var draft = MealDraft(analysis: result, source: .text)
                draft.mealType = slot
                isAnalyzing = false
                path.append(.review(draft))
            } catch {
                withAnimation(.easeInOut(duration: 0.25)) {
                    errorText = error.localizedDescription
                }
                isAnalyzing = false
            }
        }
    }

    // MARK: - Permission-gated entry points (unchanged)

    private func openCamera() {
        Task {
            if await PermissionService.requestCameraAccess() {
                path.append(.camera)
            } else {
                deniedPermission = .camera
            }
        }
    }

    private func openPhotoLibrary() {
        Task {
            if await PermissionService.requestPhotoLibraryAccess() {
                path.append(.scan)
            } else {
                deniedPermission = .photoLibrary
            }
        }
    }

    private enum DeniedPermission {
        case camera
        case photoLibrary
    }

    private var alertTitle: String {
        deniedPermission == .camera ? "Camera access needed" : "Photo library access needed"
    }

    private var alertMessage: String {
        switch deniedPermission {
        case .camera:
            return "Rafe uses the camera only to estimate a meal you choose to photograph. You can allow it in Settings."
        case .photoLibrary:
            return "Rafe reads a photo only when you pick one to estimate a meal. You can allow it in Settings."
        case nil:
            return ""
        }
    }
}

// MARK: - Header

struct AddMealHeader: View {
    var onClose: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("Add meal")
                .font(.homeSerif(.largeTitle, .bold))
                .foregroundStyle(HomeTheme.ink)

            Spacer(minLength: 12)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(HomeTheme.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(Text("Close"))
        }
    }
}

// MARK: - Meal type menu

struct MealTypeMenu: View {
    @Binding var selection: MealType

    var body: some View {
        HStack(spacing: 10) {
            Text("What did you eat for")
                .font(.title3)
                .foregroundStyle(HomeTheme.muted)
                .fixedSize(horizontal: false, vertical: true)

            Menu {
                ForEach(MealType.allCases) { type in
                    Button {
                        selection = type
                    } label: {
                        HStack {
                            Image(systemName: type.iconName)
                            Text(type.title)
                            Spacer()
                            if type == selection {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: selection.iconName)
                        .font(.subheadline.weight(.semibold))
                    Text(selection.title)
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                }
                .font(.system(.body, design: .default).weight(.bold))
                .foregroundStyle(HomeTheme.accentText)
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(Capsule().fill(HomeTheme.blush))
            }
            .accessibilityLabel(Text("Meal type: \(selection.title). Tap to change."))
        }
    }
}

// MARK: - Input card

struct MealInputCard: View {
    @Binding var text: String
    let mealType: MealType
    var focus: FocusState<Bool>.Binding
    @Binding var isRecentsOpen: Bool
    var onCamera: () -> Void
    var onBarcode: () -> Void
    var onSavedMeals: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                TextField("Type a meal naturally…", text: $text, axis: .vertical)
                    .font(.title3.weight(.medium))
                    .foregroundStyle(HomeTheme.ink)
                    .lineLimit(3...6)
                    .focused(focus)
                    .padding(.leading, 18)
                    .padding(.top, 16)
                    .padding(.bottom, 8)
                    .accessibilityLabel(Text("Describe your meal"))

                recentsButton
                    .padding(.trailing, 8)
                    .padding(.top, 10)
            }
            .frame(minHeight: 124, alignment: .top)

            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(AddMealPresentationModel.exampleLine(for: mealType))
                    .font(.footnote)
                    .foregroundStyle(HomeTheme.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 18)
                    .padding(.trailing, 56)
                    .padding(.bottom, 14)
            }

            Rectangle()
                .fill(HomeTheme.barTrack)
                .frame(height: 1)

            HStack(spacing: 0) {
                actionButton(title: "Camera", icon: "camera", action: onCamera)
                Rectangle().fill(HomeTheme.barTrack).frame(width: 1)
                actionButton(title: "Barcode", icon: "barcode.viewfinder", action: onBarcode)
                Rectangle().fill(HomeTheme.barTrack).frame(width: 1)
                actionButton(title: "Saved meal", icon: "bookmark", action: onSavedMeals)
            }
            .frame(height: 56)
        }
        .background(
            RoundedRectangle(cornerRadius: HomeTheme.summaryCardCornerRadius)
                .fill(HomeTheme.card)
                .shadow(color: Color.black.opacity(0.07), radius: 18, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: HomeTheme.summaryCardCornerRadius)
                .stroke(focus.wrappedValue ? HomeTheme.accent : HomeTheme.chipBorder,
                        lineWidth: focus.wrappedValue ? 1.5 : 1)
        )
        .animation(.easeInOut(duration: 0.2), value: focus.wrappedValue)
    }

    private var recentsButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                isRecentsOpen.toggle()
            }
        } label: {
            Image(systemName: "clock")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(isRecentsOpen ? HomeTheme.accentText : HomeTheme.muted)
                .frame(width: 34, height: 34)
                .background(Circle().fill(isRecentsOpen ? HomeTheme.blush : HomeTheme.chip))
                .contentShape(Circle())
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel(Text("Recent meals"))
        .accessibilityAddTraits(isRecentsOpen ? [.isSelected] : [])
    }

    private func actionButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.title3)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(HomeTheme.accentText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }
}

// MARK: - Suggestions

struct SuggestionChips: View {
    let mealType: MealType
    let suggestions: [String]
    let text: String
    var onToggle: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Quick suggestions")
                    .font(.homeSerif(.title3, .bold))
                    .foregroundStyle(HomeTheme.ink)
                HStack(spacing: 6) {
                    Image(systemName: "arrow.trend.up")
                        .font(.caption.weight(.semibold))
                    Text("Most used in")
                        .font(.footnote)
                    Text(mealType.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(HomeTheme.ink)
                }
                .foregroundStyle(HomeTheme.muted)
            }
            .accessibilityElement(children: .combine)

            FlowLayout(spacing: 10) {
                ForEach(suggestions, id: \.self) { suggestion in
                    SuggestionChip(
                        name: suggestion,
                        isSelected: AddMealPresentationModel.isSelected(suggestion, in: text),
                        action: { onToggle(suggestion) }
                    )
                }
            }
        }
    }
}

struct SuggestionChip: View {
    let name: String
    let isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isSelected ? "checkmark" : "plus")
                    .font(.subheadline.weight(.semibold))
                Text(name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? HomeTheme.accentText : HomeTheme.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Capsule().fill(isSelected ? HomeTheme.blush : HomeTheme.card))
            .overlay(
                Capsule().stroke(
                    isSelected ? HomeTheme.accent : HomeTheme.chipBorder,
                    lineWidth: 1.5
                )
            )
            .shadow(color: Color.black.opacity(isSelected ? 0 : 0.04), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Wrapping flow layout for the suggestion chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: maxWidth == .infinity ? x : maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Recents

struct RecentsList: View {
    let entries: [AddMealPresentationModel.HistoryEntry]
    var onPick: (AddMealPresentationModel.HistoryEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Recent")
                    .font(.homeSerif(.title3, .bold))
                    .foregroundStyle(HomeTheme.ink)
                Text("Your latest \(mealWord) entries")
                    .font(.footnote)
                    .foregroundStyle(HomeTheme.muted)
            }
            .accessibilityElement(children: .combine)

            if entries.isEmpty {
                Text("Your recent meals will appear here")
                    .font(.subheadline)
                    .foregroundStyle(HomeTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 20)
            } else {
                VStack(spacing: 10) {
                    ForEach(entries) { entry in
                        RecentRow(entry: entry) {
                            onPick(entry)
                        }
                    }
                }
            }
        }
    }

    private var mealWord: String {
        // Entries already share the caller's selected meal type.
        entries.first?.mealType.title ?? MealType.breakfast.title
    }
}

private struct RecentRow: View {
    let entry: AddMealPresentationModel.HistoryEntry
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "clock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(HomeTheme.muted)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(HomeTheme.chip))

                Text(entry.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(HomeTheme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(AddMealPresentationModel.relativeDayLabel(for: entry.date))
                    .font(.footnote)
                    .foregroundStyle(HomeTheme.muted)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 56)
            .background(
                RoundedRectangle(cornerRadius: 20)
                    .fill(HomeTheme.card)
                    .shadow(color: Color.black.opacity(0.05), radius: 10, y: 4)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Bottom actions

struct BottomActions: View {
    var canAnalyze: Bool
    var isAnalyzing: Bool
    var reduceTransparency: Bool
    var reduceMotion: Bool
    var onAnalyze: () -> Void
    var onManual: () -> Void

    var body: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                analyzeButton
                manualButton
            }
            .padding(.horizontal, HomeTheme.screenPadding)
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
    }

    private var fillColor: Color {
        isAnalyzing || canAnalyze ? HomeTheme.primaryButtonFill : HomeTheme.barTrack
    }

    private var labelColor: Color {
        isAnalyzing || canAnalyze ? Color.white : HomeTheme.muted
    }

    @ViewBuilder
    private var analyzeLabel: some View {
        HStack(spacing: 8) {
            if isAnalyzing {
                if reduceMotion {
                    Image(systemName: "sparkles")
                } else {
                    ProgressView()
                        .tint(.white)
                        .frame(width: 18, height: 18)
                }
                Text("Analyzing…")
            } else {
                Image(systemName: "sparkles")
                Text("Analyze meal")
            }
        }
        .font(.title3.weight(.bold))
        .foregroundStyle(labelColor)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity)
        .frame(height: 64)
        .contentShape(Capsule())
    }

    @ViewBuilder
    private var analyzeButton: some View {
        if reduceTransparency {
            Button(action: onAnalyze) {
                analyzeLabel
            }
            .background(Capsule().fill(fillColor))
            .disabled(!canAnalyze || isAnalyzing)
            .accessibilityLabel(Text(isAnalyzing ? "Analyzing" : "Analyze meal"))
        } else {
            Button(action: onAnalyze) {
                analyzeLabel
            }
            .glassEffect(.regular.tint(fillColor).interactive(), in: .capsule)
            .disabled(!canAnalyze || isAnalyzing)
            .accessibilityLabel(Text(isAnalyzing ? "Analyzing" : "Analyze meal"))
        }
    }

    @ViewBuilder
    private var manualButton: some View {
        let circle = Image(systemName: "plus")
            .font(.title2.weight(.semibold))
            .foregroundStyle(HomeTheme.accentText)
            .frame(width: 64, height: 64)
            .contentShape(Circle())

        if reduceTransparency {
            Button(action: onManual) {
                circle
            }
            .background(Circle().fill(HomeTheme.card))
            .overlay(Circle().stroke(HomeTheme.chipBorder, lineWidth: 1))
            .accessibilityLabel(Text("Add manually instead"))
            .help("Add manually instead")
        } else {
            Button(action: onManual) {
                circle
            }
            .glassEffect(.regular.interactive(), in: .circle)
            .accessibilityLabel(Text("Add manually instead"))
            .help("Add manually instead")
        }
    }
}

// MARK: - Previews

#Preview("Sheet") {
    AddMealSheet()
        .modelContainer(for: Meal.self, inMemory: true)
}

#Preview("Header") {
    AddMealHeader(onClose: {})
        .padding()
        .background(HomeTheme.background.ignoresSafeArea())
}

#Preview("Meal type menu") {
    struct Wrapper: View {
        @State private var selection: MealType = .breakfast
        var body: some View {
            MealTypeMenu(selection: $selection)
                .padding()
                .background(HomeTheme.background.ignoresSafeArea())
        }
    }
    return Wrapper()
}

#Preview("Input card, empty") {
    struct Wrapper: View {
        @State private var text = ""
        @State private var recentsOpen = false
        @FocusState private var focused: Bool
        var body: some View {
            MealInputCard(
                text: $text,
                mealType: .breakfast,
                focus: $focused,
                isRecentsOpen: $recentsOpen,
                onCamera: {}, onBarcode: {}, onSavedMeals: {}
            )
            .padding()
            .background(HomeTheme.background.ignoresSafeArea())
        }
    }
    return Wrapper()
}

#Preview("Chips, two selected") {
    SuggestionChips(
        mealType: .breakfast,
        suggestions: ["Pita bread", "Cheese", "Tea with sugar", "Boiled egg", "Olives"],
        text: "Pita bread, cheese",
        onToggle: { _ in }
    )
    .padding()
    .background(HomeTheme.background.ignoresSafeArea())
}

#Preview("Recents") {
    RecentsList(entries: [
        .init(title: "Two pita breads with cheese and tea", mealType: .breakfast, date: .now.addingTimeInterval(-86_400)),
        .init(title: "Boiled eggs and olives", mealType: .breakfast, date: .now.addingTimeInterval(-172_800))
    ], onPick: { _ in })
    .padding()
    .background(HomeTheme.background.ignoresSafeArea())
}

#Preview("Bottom actions, loading") {
    BottomActions(
        canAnalyze: true,
        isAnalyzing: true,
        reduceTransparency: false,
        reduceMotion: false,
        onAnalyze: {},
        onManual: {}
    )
    .background(HomeTheme.background.ignoresSafeArea())
}

#Preview("Dynamic Type XXL") {
    AddMealSheet()
        .environment(\.dynamicTypeSize, .accessibility3)
        .modelContainer(for: Meal.self, inMemory: true)
}

#Preview("RTL") {
    AddMealSheet()
        .environment(\.layoutDirection, .rightToLeft)
        .modelContainer(for: Meal.self, inMemory: true)
}
