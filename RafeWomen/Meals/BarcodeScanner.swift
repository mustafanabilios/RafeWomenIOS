import SwiftUI
@preconcurrency import AVFoundation
import UIKit

final class ScannerVC: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: (String) -> Void = { _ in }
    private let session = AVCaptureSession()
    private let meta = AVCaptureMetadataOutput()
    private let sessionQueue = DispatchQueue(label: "rafe.barcode.capture", qos: .userInitiated)
    private var preview: AVCaptureVideoPreviewLayer!
    private var isActive = false
    private var isPaused = false
    private var stopped = false
    private var configured = false
    private var armToken: UUID?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
    }

    private func configure() -> Bool {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return false }
        session.addInput(input)
        guard session.canAddOutput(meta) else {
            session.removeInput(input)
            return false
        }
        session.addOutput(meta)
        meta.setMetadataObjectsDelegate(self, queue: sessionQueue)
        // AVFoundation reports UPC-A as EAN-13; UPC-E is named `.upce` in its API.
        let supportedTypes: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128, .code39, .qr]
        meta.metadataObjectTypes = meta.availableMetadataObjectTypes.filter { type in
            supportedTypes.contains { $0.rawValue == type.rawValue }
        }
        return true
    }

    func updateCamera(active: Bool, paused: Bool, armToken: UUID) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let shouldRearm = self.armToken != armToken
            let stateChanged = self.isActive != active || self.isPaused != paused
            guard shouldRearm || stateChanged else { return }
            self.armToken = armToken
            self.isActive = active
            self.isPaused = paused
            if shouldRearm { self.stopped = false }

            guard active, !paused, !self.stopped else {
                if self.session.isRunning { self.session.stopRunning() }
                return
            }
            if !self.configured { self.configured = self.configure() }
            guard self.configured, !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview.frame = view.bounds
        let rect = preview.metadataOutputRectConverted(
            fromLayerRect: view.bounds.insetBy(dx: view.bounds.width * 0.16,
                                                dy: view.bounds.height * 0.30)
        )
        sessionQueue.async { [weak self] in
            guard let self, self.configured else { return }
            self.meta.rectOfInterest = rect
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard isActive, !isPaused, !stopped,
              let machineCode = objects.first as? AVMetadataMachineReadableCodeObject,
              let code = machineCode.stringValue, !code.isEmpty else { return }
        stopped = true
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
        DispatchQueue.main.async { [weak self] in
            RafeFeedback.haptic(.rigid(0.5))
            self?.onCode(code)
        }
    }

    deinit {
        let session = session
        sessionQueue.async {
            if session.isRunning { session.stopRunning() }
        }
    }
}

struct ScannerPreview: UIViewControllerRepresentable {
    var onCode: (String) -> Void
    var isActive: Bool = true
    var isPaused: Bool = false
    var armToken: UUID

    func makeUIViewController(context: Context) -> ScannerVC {
        let viewController = ScannerVC()
        viewController.onCode = onCode
        viewController.updateCamera(active: isActive, paused: isPaused, armToken: armToken)
        return viewController
    }

    func updateUIViewController(_ viewController: ScannerVC, context: Context) {
        viewController.onCode = onCode
        viewController.updateCamera(active: isActive, paused: isPaused, armToken: armToken)
    }

    static func dismantleUIViewController(_ viewController: ScannerVC, coordinator: ()) {
        viewController.updateCamera(active: false, paused: true, armToken: UUID())
    }
}

enum BarcodeMemory {
    struct Meal: Codable { var name: String; var kcalPer100: Double; var p: Double; var c: Double; var f: Double; var grams: Double }
    private static var all: [String: Meal] {
        get { (UserDefaults.standard.data(forKey: "rafe.barcode.memory").flatMap {
            try? JSONDecoder().decode([String: Meal].self, from: $0) }) ?? [:] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "rafe.barcode.memory") }
    }
    static func recall(_ code: String) -> Meal? { all[code] }
    static func remember(_ code: String, _ m: Meal) { var d = all; d[code] = m; all = d }
    static func clear() { UserDefaults.standard.removeObject(forKey: "rafe.barcode.memory") }
}

enum ProductLookup {
    struct Hit { var name: String; var brand: String?; var kcalPer100: Double?; var p: Double?; var c: Double?; var f: Double? }
    static func fetch(_ code: String) async -> Hit? {
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(code).json?fields=product_name,brands,nutriments") else { return nil }
        var req = URLRequest(url: url); req.timeoutInterval = 4
        req.setValue(OpenFoodFactsSource.userAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (j["status"] as? Int) == 1,
              let p = j["product"] as? [String: Any] else { return nil }
        let n = p["nutriments"] as? [String: Any] ?? [:]
        return Hit(name: (p["product_name"] as? String) ?? "A plate with a code",
                   brand: p["brands"] as? String,
                   kcalPer100: n["energy-kcal_100g"] as? Double,
                   p: n["proteins_100g"] as? Double,
                   c: n["carbohydrates_100g"] as? Double,
                   f: n["fat_100g"] as? Double)
    }
}

struct ScannerScreen: View {
    var onDismiss: () -> Void
    var onAdd: (String, Double, Double, Double, Double, Double) -> Void   // name,kcal,p,c,f,grams
    var onDescribe: (String) -> Void                                      // code -> words flow
    /// Optional review hand-off. Present only where the caller owns a review
    /// flow, so every existing call site keeps compiling.
    var onReview: ((MealDraft) -> Void)? = nil
    @State private var phase: Phase = .scan
    @State private var code = ""
    @State private var grams: Double = 100
    @State private var meal: BarcodeMemory.Meal? = nil
    @State private var manualCode = ""
    @State private var manualError: String?
    @State private var manualBusy = false
    @State private var manualTimeout: Task<Void, Never>? = nil
    @FocusState private var manualFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var lookupTask: Task<Void, Never>? = nil
    @State private var scanToken = UUID()
    /// Kept for the label-OCR follow-up; the full record behind the card.
    @State private var product: BarcodeProduct? = nil
    @State private var lookupFailure: BarcodeLookupError? = nil
    @State private var miss: Miss = .notFound
    @State private var showLabelCapture = false
    /// One presentation at a time: the manual sheet and the label form share
    /// a single state so they can never fight over the sheet slot.
    private enum ScannerSheet: String, Identifiable {
        case manual
        case labelForm
        var id: String { rawValue }
    }
    @State private var activeSheet: ScannerSheet?
    /// Why the code produced no product, so the card can be specific.
    private enum Miss: Equatable {
        case notFound
        case partial(name: String, brand: String?)
        case invalidCode
    }
    enum Phase { case scan, lookup, ready, unknown, failed }
    var body: some View {
        ZStack {
            ScannerPreview(
                onCode: { c in code = c; resolve(c) },
                isActive: scenePhase == .active && activeSheet == nil && !showLabelCapture,
                isPaused: activeSheet != nil || showLabelCapture,
                armToken: scanToken
            )
            .ignoresSafeArea()
            VStack {
                HStack { Button { lookupTask?.cancel(); onDismiss() } label: { xIcon }; Spacer() }
                    .padding(16)
                Spacer()
                RoundedRectangle(cornerRadius: 24)
                    .fill(phase == .scan ? .clear : mintish.opacity(0.08))
                    .stroke(mintish, lineWidth: phase == .scan ? 2 : 3)
                    .frame(width: 250, height: 150)
                Text(hint).font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white).padding(.top, 14)
                Spacer()
                Button { activeSheet = .manual } label: {
                    Label("Enter code manually", systemImage: "character.viewfinder")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .background(Capsule().fill(.black.opacity(0.55)))
                }.padding(.bottom, 30)
            }
            if phase == .ready || phase == .unknown || phase == .failed { resultCard }
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .manual:
                manualEntrySheet
            case .labelForm:
                NutritionLabelFormView(
                    code: code,
                    initialName: labelName,
                    initialBrand: labelBrand,
                    onReview: { draft in openReview(draft) },
                    onAdd: onAdd
                )
            }
        }
        .fullScreenCover(isPresented: $showLabelCapture) {
            NutritionLabelCaptureView(
                code: code,
                initialName: labelName,
                initialBrand: labelBrand,
                onReview: { draft in openReview(draft) },
                onAdd: onAdd
            )
        }
        .onChange(of: isLookingUp) { _, busy in
            if !busy && manualBusy { finishManual() }
        }
        .onDisappear {
            lookupTask?.cancel()
            manualTimeout?.cancel()
        }
    }
    private var isLookingUp: Bool { phase == .lookup }
    private var mintish: Color { Color(red: 0.561, green: 0.839, blue: 0.729) }
    private var xIcon: some View {
        Image(systemName: "xmark").font(.system(size: 13, weight: .semibold))
            .foregroundStyle(mintish).frame(width: 38, height: 38)
            .background(Circle().fill(.black.opacity(0.45)))
    }
    private var hint: String {
        switch phase { case .scan: "point at the code — Rafe reads it herself"
                       case .lookup: "reading the code…"
                       case .ready: "got it 🌿"
                       case .unknown: "the world doesn't know this code — yet"
                       case .failed: "couldn't reach the food library — try again" }
    }
    private func resolve(_ c: String) {
        guard phase == .scan || phase == .failed else { return }
        guard FeatureFlags.barcodePipelineV2 else {
            resolveLegacy(c)
            return
        }
        code = c
        if let m = BarcodeMemory.recall(c) { meal = m; grams = m.grams; product = nil; phase = .ready; return }
        phase = .lookup
        lookupFailure = nil
        lookupTask?.cancel()
        lookupTask = Task { @MainActor in
            let outcome = await BarcodeLookupService.shared.lookup(c)
            guard !Task.isCancelled else { return }
            apply(outcome)
        }
    }
    /// The pre-flag path, byte for byte.
    private func resolveLegacy(_ c: String) {
        if let m = BarcodeMemory.recall(c) { meal = m; grams = m.grams; phase = .ready; return }
        phase = .lookup
        Task {
            if let h = await ProductLookup.fetch(c) {
                let kcal = h.kcalPer100 ?? 0
                meal = BarcodeMemory.Meal(name: h.brand.map { "\(h.name) · \($0)" } ?? h.name,
                    kcalPer100: kcal, p: h.p ?? 0, c: h.c ?? 0, f: h.f ?? 0, grams: 100)
                grams = 100; phase = .ready
            } else {
                RafeFeedback.haptic(.warning)
                phase = .unknown
            }
        }
    }
    private func apply(_ outcome: BarcodeLookupOutcome) {
        switch outcome {
        case .found(let found):
            RafeFeedback.haptic(.success)
            let remembered = BarcodeProductMapper.memoryMeal(from: found)
            product = found
            meal = remembered
            grams = remembered.grams
            phase = .ready
        case .partial(let name, let brand):
            RafeFeedback.haptic(.warning)
            product = nil
            meal = nil
            miss = .partial(name: name, brand: brand)
            phase = .unknown
        case .notFound:
            RafeFeedback.haptic(.warning)
            product = nil
            meal = nil
            miss = .notFound
            phase = .unknown
        case .invalidCode:
            RafeFeedback.haptic(.warning)
            product = nil
            meal = nil
            miss = .invalidCode
            phase = .unknown
        case .failed(let error):
            RafeFeedback.haptic(.warning)
            product = nil
            meal = nil
            lookupFailure = error
            phase = .failed
        }
    }
    private func retry() {
        let attempted = code
        phase = .scan
        guard !attempted.isEmpty else { scanAnother(); return }
        resolve(attempted)
    }
    private func scanAnother() {
        lookupTask?.cancel()
        lookupTask = nil
        meal = nil
        product = nil
        lookupFailure = nil
        miss = .notFound
        showLabelCapture = false
        activeSheet = nil
        code = ""
        grams = 100
        manualCode = ""
        phase = .scan
        scanToken = UUID()
    }
    private var failureDetail: String {
        switch lookupFailure {
        case .offline: "you look offline — the product library needs a connection"
        case .timeout: "the library took too long to answer"
        case .rateLimited: "too many scans in a minute — give it a moment"
        case .network, .none: "the connection dropped on the way"
        }
    }
    private var scanAnotherButton: some View {
        Button { scanAnother() } label: {
            Text("Scan another").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.rafeSub)
        }
        .padding(.top, 2)
    }
    private var labelName: String {
        if case .partial(let name, _) = miss { return name }
        return ""
    }
    private var labelBrand: String {
        if case .partial(_, let brand) = miss { return brand ?? "" }
        return ""
    }
    /// Hands the draft to the caller's review flow and leaves the scanner.
    private func openReview(_ draft: MealDraft) {
        activeSheet = nil
        showLabelCapture = false
        let action = onReview
        onDismiss()
        action?(draft)
    }
    @ViewBuilder
    private var missTitleView: some View {
        switch miss {
        case .notFound:
            Text("We don't know this one yet.")
                .font(.themeSerif(size: 19, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
        case .partial(let name, _):
            Text(partialTitle(name))
                .font(.themeSerif(size: 19))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
        case .invalidCode:
            Text("That code isn't a food barcode.")
                .font(.themeSerif(size: 19, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    /// "Found <name>, but not its numbers" with the name held in bold.
    private func partialTitle(_ name: String) -> AttributedString {
        var title = AttributedString("Found \(name), but not its numbers")
        if let range = title.range(of: name) {
            title[range].inlinePresentationIntent = .stronglyEmphasized
        }
        return title
    }
    private var missBody: String {
        switch miss {
        case .notFound, .partial:
            "Snap its nutrition label once — Rafe reads it on your phone and remembers it by its code."
        case .invalidCode:
            "Point at the black-and-white barcode on the pack."
        }
    }
    private func primaryLabel(_ title: String) -> some View {
        Text(title).font(.system(size: 14.5, weight: .semibold))
            .foregroundStyle(Color.rafeOnBrand).frame(maxWidth: .infinity)
            .padding(.vertical, 14).background(Capsule().fill(Color.rafeBrand))
    }
    private func outlinedLabel(_ title: String, symbol: String? = nil) -> some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol) }
            Text(title)
        }
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Color.rafeBrand)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(Capsule().strokeBorder(Color.rafeBrand, lineWidth: 1.4))
    }
    @ViewBuilder
    private func sourceLine(_ product: BarcodeProduct) -> some View {
        switch product.source {
        case .openFoodFacts:
            Link(destination: URL(string: "https://world.openfoodfacts.org/product/\(product.gtin)") ?? RafeLegal.openFoodFactsURL) {
                HStack(spacing: 4) {
                    Text("Product data from Open Food Facts (ODbL)")
                    Image(systemName: "arrow.up.right")
                }
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
            }
            .accessibilityLabel("Product data from Open Food Facts, opens the product page")
        case .usdaBranded:
            Text("USDA FoodData Central")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
        case .userSaved:
            Text("Saved by you")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(Color.rafeSub)
        }
    }
    private func reviewButton(_ product: BarcodeProduct) -> some View {
        Button {
            openReview(product.makeDraft(portionGrams: grams, mealType: MealDraft.guessedMealType()))
        } label: {
            outlinedLabel("Review & adjust")
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Review and adjust this product")
    }
    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if phase == .failed {
                Text("couldn't reach the food library — try again")
                    .font(.themeSerif(size: 19, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .fixedSize(horizontal: false, vertical: true)
                Text(failureDetail)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                Button { retry() } label: { primaryLabel("Try again") }
                if FeatureFlags.nutritionLabelOCR {
                    Button { showLabelCapture = true } label: {
                        outlinedLabel("Snap the nutrition label", symbol: "text.viewfinder")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Snap the nutrition label instead")
                }
                scanAnotherButton
            } else if let m = meal {
                Text(m.name).font(.themeSerif(size: 19, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                if let product, let subtitle = BarcodeProductMapper.subtitle(for: product) {
                    Text(subtitle).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                }
                Text("per 100 g · \(Int(m.kcalPer100)) kcal").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                Text("P \(Int(m.p.rounded())) g · C \(Int(m.c.rounded())) g · F \(Int(m.f.rounded())) g per 100 g")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(Color.rafeSub)
                if product?.needsReview == true {
                    Text("Numbers look unusual — check them on review.")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.rafeSub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 10) {
                    Button { grams = max(10, grams - 25) } label: { stepL("−") }
                    Text("\(Int(grams)) g").font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color.rafeStroke)
                    Button { grams = min(1000, grams + 25) } label: { stepL("＋") }
                }
                Button {
                    let f = grams / 100
                    BarcodeMemory.remember(code, m)
                    onAdd(m.name, m.kcalPer100 * f, m.p * f, m.c * f, m.f * f, grams)
                    onDismiss()
                } label: {
                    primaryLabel("Add to today")
                }
                if let product, onReview != nil {
                    reviewButton(product)
                }
                if let product {
                    sourceLine(product)
                }
            } else {
                missTitleView
                Text(missBody)
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.rafeSub)
                    .fixedSize(horizontal: false, vertical: true)
                if miss != .invalidCode {
                    if FeatureFlags.nutritionLabelOCR {
                        Button { showLabelCapture = true } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "text.viewfinder")
                                Text("Snap the nutrition label")
                            }
                            .font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(Color.rafeOnBrand)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Capsule().fill(Color.rafeBrand))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Snap the nutrition label")
                    }
                    Button { onDescribe(code); onDismiss() } label: {
                        outlinedLabel("Describe it in words")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Describe this product in words")
                    Button { activeSheet = .labelForm } label: {
                        outlinedLabel("Type the numbers")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Type the nutrition numbers yourself")
                }
                scanAnotherButton
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.rafeSurf))
        .padding(.horizontal, 20).padding(.bottom, 40)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
    private var manualEntrySheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Type the numbers beneath the barcode.")
                        .font(.system(size: 14, weight: .medium)).foregroundStyle(Color.rafeSub)
                    TextField("Barcode number", text: $manualCode)
                        .keyboardType(.numberPad)
                        .font(.system(.title3, design: .monospaced))
                        .padding(14)
                        .background(Color.rafeOat, in: RoundedRectangle(cornerRadius: 14))
                        .focused($manualFocused)
                        .onChange(of: manualCode) { _, _ in manualError = nil }
                    if let manualError {
                        Text(manualError)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.rafeBrand)
                            .fixedSize(horizontal: false, vertical: true)
                            .transition(.opacity)
                    }
                    Button { submitManualCode() } label: {
                        ZStack {
                            Text("Look up").opacity(manualBusy ? 0 : 1)
                            if manualBusy { ProgressView().tint(Color.rafeOnBrand) }
                        }
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand)
                        .frame(maxWidth: .infinity).padding(.vertical, 14)
                        .background(Capsule().fill(Color.rafeBrand))
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(manualBusy)
                    .accessibilityLabel("Look up this barcode")
                }
                .padding(20)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle("Enter barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { activeSheet = nil }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Look up") { submitManualCode() }
                        .disabled(manualBusy)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.rafeSurf)
        .interactiveDismissDisabled(manualBusy)
        .onAppear { manualFocused = true }
    }
    /// Keeps ASCII digits and converts Arabic-Indic (٠-٩) and Persian (۰-۹)
    /// digits; drops spaces, dashes and everything else.
    nonisolated static func normalizedBarcodeDigits(_ s: String) -> String {
        var out = ""
        for u in s.unicodeScalars {
            switch u.value {
            case 0x30...0x39: out.unicodeScalars.append(u)
            case 0x660...0x669: out += String(u.value - 0x660)
            case 0x6F0...0x6F9: out += String(u.value - 0x6F0)
            default: continue
            }
        }
        return out
    }
    private func submitManualCode() {
        let entered = Self.normalizedBarcodeDigits(manualCode)
        guard !entered.isEmpty else {
            manualError = "Type the numbers under the barcode."
            return
        }
        guard [8, 12, 13, 14].contains(entered.count) else {
            manualError = "Barcodes have 8, 12, 13 or 14 digits."
            return
        }
        guard GTINNormalizer.canonicalGTIN13(from: entered) != nil else {
            manualError = "That number doesn't add up — check the digits."
            return
        }
        manualError = nil
        manualFocused = false
        manualBusy = true
        lookupTask?.cancel()
        lookupTask = nil
        meal = nil
        product = nil
        miss = .notFound
        lookupFailure = nil
        code = entered
        phase = .scan // so resolve's guard passes
        resolve(entered)
        if isLookingUp {
            scheduleManualTimeout()
        } else {
            finishManual()
        }
    }
    /// Closes the manual sheet once its lookup has an answer.
    private func finishManual() {
        manualTimeout?.cancel()
        manualTimeout = nil
        manualBusy = false
        manualCode = ""
        if activeSheet == .manual { activeSheet = nil }
    }
    /// A lookup that never answers must never trap the user in the sheet.
    private func scheduleManualTimeout() {
        manualTimeout?.cancel()
        manualTimeout = Task { @MainActor in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            if manualBusy { finishManual() }
        }
    }
    private func stepL(_ t: String) -> some View {
        Text(t).font(.system(size: 16, weight: .bold)).foregroundStyle(Color.rafeStroke)
            .frame(width: 40, height: 40).background(Circle().fill(Color.rafeOat))
    }
}



// MARK: - Meal-photo camera capture session

/// Owns the photo-capture session; all AVFoundation capture types stay in
/// this camera module while the meal-photo UI remains in CameraCaptureView.
final class CameraSessionController: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {

    let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "rafe.meal.camera", qos: .userInitiated)
    private let captureLock = NSLock()
    private var captureCompletion: ((Data?) -> Void)?
    private var isConfigured = false
    private var isActiveRequested = false
    private var requestGeneration = 0

    @Published var isDenied = false
    @Published var isUnavailable = false
    @Published var isTorchOn = false
    @Published private(set) var hasTorch = false

    func start() {
        guard !isActiveRequested else { return }
        isActiveRequested = true
        requestGeneration &+= 1
        let generation = requestGeneration
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.isActiveRequested,
                          self.requestGeneration == generation else { return }
                    if granted {
                        self.configureAndStart()
                    } else {
                        self.isActiveRequested = false
                        self.isDenied = true
                    }
                }
            }
        default:
            isActiveRequested = false
            isDenied = true
        }
    }

    func stop() {
        isActiveRequested = false
        requestGeneration &+= 1
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.applyTorch(false)
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    private func configureAndStart() {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.isConfigured {
                if !self.session.isRunning { self.session.startRunning() }
                return
            }
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: device) else {
                self.publishUnavailable()
                return
            }
            self.session.beginConfiguration()
            self.session.sessionPreset = .photo
            guard self.session.canAddInput(input) else {
                self.session.commitConfiguration()
                self.publishUnavailable()
                return
            }
            self.session.addInput(input)
            guard self.session.canAddOutput(self.photoOutput) else {
                self.session.removeInput(input)
                self.session.commitConfiguration()
                self.publishUnavailable()
                return
            }
            self.session.addOutput(self.photoOutput)
            self.session.commitConfiguration()
            self.isConfigured = true
            DispatchQueue.main.async { [weak self] in
                self?.hasTorch = device.hasTorch
                self?.isDenied = false
                self?.isUnavailable = false
            }
            self.session.startRunning()
        }
    }

    private func publishUnavailable() {
        DispatchQueue.main.async { [weak self] in self?.isUnavailable = true }
    }

    func capture(completion: @escaping (Data?) -> Void) {
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            self.captureLock.lock()
            self.captureCompletion = completion
            self.captureLock.unlock()
            self.photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        captureLock.lock()
        let completion = captureCompletion
        captureCompletion = nil
        captureLock.unlock()
        DispatchQueue.main.async { completion?(data) }
    }

    func setTorch(_ on: Bool) {
        sessionQueue.async { [weak self] in self?.applyTorch(on) }
    }

    private func applyTorch(_ on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
            DispatchQueue.main.async { [weak self] in
                self?.hasTorch = false
                self?.isTorchOn = false
            }
            return
        }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
            DispatchQueue.main.async { [weak self] in
                self?.hasTorch = true
                self?.isTorchOn = on
            }
        } catch {
            DispatchQueue.main.async { [weak self] in self?.isTorchOn = false }
        }
    }

    deinit {
        let session = session
        sessionQueue.async {
            if session.isRunning { session.stopRunning() }
        }
    }
}

struct CameraPreviewLayerView: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        uiView.previewLayer.connection?.videoRotationAngle = 90
    }

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
