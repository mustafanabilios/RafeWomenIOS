import SwiftUI
@preconcurrency import AVFoundation
import UIKit
import PhotosUI

/// The scanner's camera. It reads codes, photographs nutrition labels through
/// the same session, and keeps running behind the result card. Every capture
/// call runs on `sessionQueue`.
final class ScannerVC: UIViewController, AVCaptureMetadataOutputObjectsDelegate, AVCapturePhotoCaptureDelegate {
    var onCode: (String) -> Void = { _ in }
    /// Codes are in view, but none of them is a food's: usually the QR beside it.
    var onOtherCode: () -> Void = {}
    private var lastOtherCode = Date.distantPast
    /// A short code read once. Eight digits are easily misread from a shiny
    /// pack, so they count when they are read twice.
    private var shortCode: String?
    private let session = AVCaptureSession()
    private let meta = AVCaptureMetadataOutput()
    private let photoOutput = AVCapturePhotoOutput()
    /// Labels are read from the moving picture, one look after the other.
    private let frameOutput = AVCaptureVideoDataOutput()
    private let frameQueue = DispatchQueue(label: "rafe.label.looks", qos: .userInitiated)
    private let looker = LabelLooker()
    var onLook: (LabelLook) -> Void = { _ in }
    private let sessionQueue = DispatchQueue(label: "rafe.barcode.capture", qos: .userInitiated)
    private var preview: AVCaptureVideoPreviewLayer!
    private var device: AVCaptureDevice?
    private var isActive = false
    private var isPaused = false
    private var readsCodes = true
    private var forLabels = false
    private var readsLabels = false
    /// Set when a code is read. Later codes are ignored until the screen arms
    /// again, while the camera itself keeps running behind the card.
    private var holding = false
    private var configured = false
    private var armToken: UUID?
    private var torchIsOn = false
    private var zoomForCodes: CGFloat = 1
    private var photoCompletion: ((Data?) -> Void)?
    private let rotation = RafeCameraRotation()

    /// Whether the back camera has a torch.
    static let hasTorch: Bool =
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)?.hasTorch ?? false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        // The barcode window is measured through the picture, so it is
        // measured again whenever the picture turns.
        rotation.onChange = { [weak self] in self?.view.setNeedsLayout() }
        rotation.follow(preview)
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
        // QR only for the new packs that carry the product number in one.
        let supportedTypes: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .itf14, .code128, .qr]
        meta.metadataObjectTypes = meta.availableMetadataObjectTypes.filter { type in
            supportedTypes.contains { $0.rawValue == type.rawValue }
        }
        // Nutrition labels are photographed through this same camera. A phone
        // that can't add the photo output still scans codes.
        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
        }
        // A phone that can't add the moving picture still photographs labels.
        if session.canAddOutput(frameOutput) {
            session.addOutput(frameOutput)
            // One look takes longer than one frame: the frames in between are
            // dropped, never queued.
            frameOutput.alwaysDiscardsLateVideoFrames = true
            // Small print needs the whole picture, not the preview's size.
            frameOutput.automaticallyConfiguresOutputBufferDimensions = false
            frameOutput.deliversPreviewSizedOutputBuffers = false
            looker.onLook = { [weak self] look in
                DispatchQueue.main.async { self?.onLook(look) }
            }
            frameOutput.setSampleBufferDelegate(looker, queue: frameQueue)
            frameOutput.connection(with: .video)?.isEnabled = false
        }
        self.device = device
        focusOnPacks(device)
        return true
    }

    /// Everything read here is in her hand: the lens doesn't have to look for
    /// the far wall first.
    private func focusOnPacks(_ device: AVCaptureDevice) {
        guard (try? device.lockForConfiguration()) != nil else { return }
        defer { device.unlockForConfiguration() }
        if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
    }

    /// Phones whose main camera can't focus close (most Pro models since the
    /// iPhone 13 Pro) get a little zoom for codes: held where the lens can
    /// focus, a pack still fills the frame. Labels always get the full view.
    private func codeZoom(for device: AVCaptureDevice) -> CGFloat {
        let minimumFocus = CGFloat(device.minimumFocusDistance) // millimetres, -1 when unknown
        guard minimumFocus > 100 else { return 1 }
        return min(minimumFocus / 100, 2, device.activeFormat.videoMaxZoomFactor)
    }

    private func applyZoom(_ factor: CGFloat) {
        guard let device else { return }
        let target = min(max(1, factor), device.activeFormat.videoMaxZoomFactor)
        guard abs(device.videoZoomFactor - target) > 0.01 else { return }
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = target
            device.unlockForConfiguration()
        } catch {}
    }

    private func applyTorch(_ on: Bool) {
        guard let device, device.hasTorch, device.isTorchModeSupported(.on), torchIsOn != on else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
            torchIsOn = on
        } catch {
            torchIsOn = false
        }
    }

    /// Looks at labels only while she aims at one, and turns each picture the
    /// way she holds the phone. Camera queue only.
    private func lookAtLabels(_ wanted: Bool) {
        guard let connection = frameOutput.connection(with: .video) else { return }
        let angle = rotation.angle
        if connection.isVideoRotationAngleSupported(angle), connection.videoRotationAngle != angle {
            connection.videoRotationAngle = angle
        }
        if connection.isEnabled != wanted { connection.isEnabled = wanted }
    }

    func updateCamera(active: Bool, paused: Bool, armToken: UUID, readsCodes: Bool = true,
                      forLabels: Bool = false, readsLabels: Bool = false, torch: Bool = false) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if self.armToken != armToken {
                self.armToken = armToken
                self.holding = false
                self.shortCode = nil
            }
            let modeChanged = self.forLabels != forLabels
            self.isActive = active
            self.isPaused = paused
            self.readsCodes = readsCodes
            self.forLabels = forLabels
            self.readsLabels = readsLabels

            guard active, !paused else {
                self.applyTorch(false)
                self.lookAtLabels(false)
                if self.session.isRunning { self.session.stopRunning() }
                return
            }
            if !self.configured {
                self.configured = self.configure()
                guard self.configured, let device = self.device else { return }
                self.zoomForCodes = self.codeZoom(for: device)
                self.applyZoom(forLabels ? 1 : self.zoomForCodes)
            } else if modeChanged {
                self.applyZoom(forLabels ? 1 : self.zoomForCodes)
            }
            if !self.session.isRunning {
                self.session.startRunning()
                // Where codes are looked for is measured through the running
                // picture; before it runs there is nothing to measure.
                DispatchQueue.main.async { [weak self] in self?.view.setNeedsLayout() }
            }
            self.applyTorch(torch)
            self.lookAtLabels(readsLabels)
        }
    }

    /// Photographs the frame for the label reader. Answers nil when the
    /// camera can't take a picture right now.
    func capturePhoto(_ completion: @escaping (Data?) -> Void) {
        sessionQueue.async { [weak self] in
            guard let self else { return }
            guard self.configured, self.session.isRunning, self.photoCompletion == nil,
                  self.session.outputs.contains(self.photoOutput) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            let angle = self.rotation.angle
            if let connection = self.photoOutput.connection(with: .video),
               connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
            self.photoCompletion = completion
            self.photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
        }
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        sessionQueue.async { [weak self] in
            guard let self else { return }
            let completion = self.photoCompletion
            self.photoCompletion = nil
            DispatchQueue.main.async { completion?(data) }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview.frame = view.bounds
        let rect = preview.metadataOutputRectConverted(
            fromLayerRect: view.bounds.insetBy(dx: view.bounds.width * 0.06,
                                                dy: view.bounds.height * 0.20)
        )
        sessionQueue.async { [weak self] in
            guard let self, self.configured else { return }
            // The picture may have turned with the phone.
            self.lookAtLabels(self.readsLabels && self.isActive && !self.isPaused)
            guard rect.width > 0.1, rect.height > 0.1 else { return }
            self.meta.rectOfInterest = rect
        }
    }

    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject],
                        from connection: AVCaptureConnection) {
        guard isActive, !isPaused, readsCodes, !holding else { return }
        let seen = objects.compactMap { object -> ScannedCode.Seen? in
            guard let text = (object as? AVMetadataMachineReadableCodeObject)?.stringValue, !text.isEmpty else { return nil }
            return ScannedCode.Seen(text: text, distance: hypot(object.bounds.midX - 0.5, object.bounds.midY - 0.5))
        }
        guard let code = ScannedCode.food(among: seen) else {
            if !seen.isEmpty, Date().timeIntervalSince(lastOtherCode) > 2 {
                lastOtherCode = Date()
                DispatchQueue.main.async { [weak self] in self?.onOtherCode() }
            }
            return
        }
        if code.count == 8, code != shortCode {
            shortCode = code
            return
        }
        holding = true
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
    var onOtherCode: () -> Void = {}
    var isActive: Bool = true
    var isPaused: Bool = false
    var armToken: UUID
    var readsCodes: Bool = true
    var forLabels: Bool = false
    var readsLabels: Bool = false
    var torchOn: Bool = false
    /// A new value takes one photo through the scanner's camera.
    var shotToken: UUID? = nil
    var onPhoto: (Data?) -> Void = { _ in }
    var onLook: (LabelLook) -> Void = { _ in }

    final class Coordinator {
        var lastShot: UUID?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> ScannerVC {
        let viewController = ScannerVC()
        context.coordinator.lastShot = shotToken
        apply(to: viewController)
        return viewController
    }

    func updateUIViewController(_ viewController: ScannerVC, context: Context) {
        apply(to: viewController)
        if let shotToken, context.coordinator.lastShot != shotToken {
            context.coordinator.lastShot = shotToken
            let deliver = onPhoto
            viewController.capturePhoto { data in deliver(data) }
        }
    }

    private func apply(to viewController: ScannerVC) {
        viewController.onCode = onCode
        viewController.onOtherCode = onOtherCode
        viewController.onLook = onLook
        viewController.updateCamera(active: isActive, paused: isPaused, armToken: armToken,
                                    readsCodes: readsCodes, forLabels: forLabels, readsLabels: readsLabels,
                                    torch: torchOn)
    }

    static func dismantleUIViewController(_ viewController: ScannerVC, coordinator: Coordinator) {
        viewController.updateCamera(active: false, paused: true, armToken: UUID(),
                                    readsCodes: false, forLabels: false, torch: false)
    }
}

enum BarcodeMemory {
    /// `grams` is what she had last time, in `unit` ("ml" for a drink, nil or "g" otherwise).
    struct Meal: Codable, Equatable {
        var name: String; var kcalPer100: Double; var p: Double; var c: Double; var f: Double; var grams: Double
        var unit: String? = nil

        /// 100 g can't hold more than this. Older versions could store the
        /// numbers of two servings as one; such an entry is looked up again.
        var isPossible: Bool {
            (0...950).contains(kcalPer100) && (0...105).contains(p + c + f)
        }
    }
    private static var all: [String: Meal] {
        get { (UserDefaults.standard.data(forKey: "rafe.barcode.memory").flatMap {
            try? JSONDecoder().decode([String: Meal].self, from: $0) }) ?? [:] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "rafe.barcode.memory") }
    }
    static func recall(_ code: String) -> Meal? { all[code].flatMap { $0.isPossible ? $0 : nil } }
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

/// One camera, two modes: barcodes and nutrition labels. Every outcome lands
/// in one card at the bottom while the camera keeps running behind it.
struct ScannerScreen: View {
    var onDismiss: () -> Void
    var onAdd: (ScannedFood) -> Void
    var onDescribe: (String) -> Void                                      // code -> words flow
    /// Optional review hand-off. Present only where the caller owns a review
    /// flow, so every existing call site keeps compiling.
    var onReview: ((MealDraft) -> Void)? = nil
    /// The meal the food joins, so the button can say "Add to Lunch".
    var mealType: MealType? = nil

    enum Mode { case barcode, label }
    enum Phase { case scan, lookup, ready, unknown, failed, reading, label }

    @State private var mode: Mode = .barcode
    @State private var phase: Phase = .scan
    @State private var code = ""
    @State private var meal: BarcodeMemory.Meal? = nil
    @State private var manualCode = ""
    @State private var manualError: String?
    @State private var manualBusy = false
    @State private var manualTimeout: Task<Void, Never>? = nil
    @FocusState private var manualFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var lookupTask: Task<Void, Never>? = nil
    @State private var scanToken = UUID()
    /// The full record behind the card, when it came from a library.
    @State private var product: BarcodeProduct? = nil
    @State private var lookupFailure: BarcodeLookupError? = nil
    @State private var miss: Miss = .notFound
    @State private var torchOn = false
    /// The numbers are her own from last time, not the library's.
    @State private var isRemembered = false
    /// What she had of it last time.
    @State private var usual: Double? = nil
    @State private var scanHelp: ScanHelp? = nil
    @State private var lookupStart = Date()
    // The portion the card counts.
    @State private var portion: PortionChoice = .hundred
    @State private var servings: Double = 1
    @State private var customGramsText = ""
    @FocusState private var customFocused: Bool
    // The label reader.
    @State private var shotToken: UUID? = nil
    @State private var pickerItem: PhotosPickerItem? = nil
    @State private var labelTask: Task<Void, Never>? = nil
    @State private var labelReading: ParsedNutritionLabel? = nil
    @State private var labelImage: UIImage? = nil
    /// Everything the camera has read of the label so far.
    @State private var evidence = LabelEvidence()
    @State private var labelStart = Date()
    @State private var labelProductName = ""
    @State private var labelError: String? = nil
    @State private var isShooting = false
    @FocusState private var nameFocused: Bool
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
    private enum PortionChoice: Equatable {
        case offered(BarcodePortion.Kind)
        case custom

        static let hundred = PortionChoice.offered(.hundred)
    }
    /// Said while nothing is read yet.
    private enum ScanHelp { case otherCode, takesLong }
    /// Calories and macros for one portion.
    private struct Portion {
        var kcal: Double
        var p: Double
        var c: Double
        var f: Double
    }

    var body: some View {
        ZStack {
            ScannerPreview(
                onCode: { c in code = c; resolve(c) },
                onOtherCode: { if phase == .scan { scanHelp = .otherCode } },
                isActive: scenePhase == .active && activeSheet == nil,
                isPaused: activeSheet != nil,
                armToken: scanToken,
                readsCodes: mode == .barcode && phase == .scan,
                forLabels: mode == .label,
                readsLabels: readsLabels,
                torchOn: torchOn,
                shotToken: shotToken,
                onPhoto: { data in handleLabelPhoto(data) },
                onLook: { look in take(look) }
            )
            .ignoresSafeArea()
            cameraChrome
            if showsCard { cardLayer }
            if phase == .reading { readingOverlay }
        }
        .background(Color.black.ignoresSafeArea())
        .animation(cardAnimation, value: phase)
        .animation(cardAnimation, value: mode)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    nameFocused = false
                    customFocused = false
                }
            }
        }
        .rafePageSheet(item: $activeSheet) { sheet in
            switch sheet {
            case .manual:
                manualEntrySheet
            case .labelForm:
                NutritionLabelFormView(
                    code: code,
                    initialName: formName,
                    initialBrand: labelBrand,
                    parsed: labelReading ?? ParsedNutritionLabel(),
                    labelImage: labelImage,
                    mealType: mealType ?? MealDraft.guessedMealType(),
                    onReview: { draft in openReview(draft) },
                    onAdd: { food in
                        Gatekeeper.shared.consume(.barcode)
                        onAdd(food)
                    }
                )
            }
        }
        .onChange(of: isLookingUp) { _, busy in
            if !busy && manualBusy { finishManual() }
        }
        .onChange(of: pickerItem) { _, item in
            guard let item else { return }
            pickerItem = nil
            lookAgain()
            Task { @MainActor in
                let data = try? await item.loadTransferable(type: Data.self)
                handleLabelPhoto(data)
            }
        }
        .task(id: [waiting, mode == .label]) {
            // Six seconds without a code or a number: say what helps, instead
            // of saying the same thing again.
            guard waiting else { return }
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, scanHelp == nil else { return }
            scanHelp = .takesLong
        }
        .onAppear {
            #if DEBUG
            switch RafeRehearsal.screen {
            case .scanned: apply(.found(RafeRehearsal.drink))
            case .unknownCode: apply(.notFound)
            case .labelAim, .labelRead:
                code = RafeRehearsal.drink.gtin
                mode = .label
                evidence.add(RafeRehearsal.label(whole: RafeRehearsal.screen == .labelRead))
                if RafeRehearsal.screen == .labelRead, let best = evidence.best { showLabel(best, image: nil, by: "looks") }
            default: break
            }
            #endif
        }
        .onDisappear {
            lookupTask?.cancel()
            labelTask?.cancel()
            manualTimeout?.cancel()
        }
    }

    // MARK: - State

    private var waiting: Bool { phase == .scan && activeSheet == nil && scenePhase == .active }
    /// The label is read while she aims, until the shutter takes over.
    private var readsLabels: Bool { mode == .label && waiting && !isShooting }

    private var isLookingUp: Bool { phase == .lookup }
    private var showsCard: Bool { [.ready, .unknown, .failed, .label].contains(phase) }
    private var cardAnimation: Animation? { reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.86) }
    private var mintish: Color { Color(red: 0.561, green: 0.839, blue: 0.729) }
    private var addTitle: String { mealType.map { "Add to \($0.title)" } ?? "Add to today" }

    // MARK: - Camera chrome

    private var cameraChrome: some View {
        VStack(spacing: 0) {
            topBar
            if showsCard {
                if mode == .barcode {
                    reticle.padding(.top, 20)
                }
                Spacer()
            } else {
                Spacer(minLength: 16)
                if mode == .label {
                    reticle.layoutPriority(1)
                } else {
                    reticle
                }
                hintLine
                if mode == .label { LabelTicks(evidence: evidence).padding(.top, 12) }
                Spacer(minLength: 16)
                bottomControls
            }
        }
    }

    private var topBar: some View {
        HStack {
            Button { close() } label: { chromeCircle("xmark") }
                .buttonStyle(.rafePress)
                .accessibilityLabel("Close the scanner")
            Spacer()
            if ScannerVC.hasTorch {
                Button {
                    torchOn.toggle()
                    RafeFeedback.haptic(.selection)
                } label: {
                    chromeCircle(torchOn ? "flashlight.on.fill" : "flashlight.off.fill", active: torchOn)
                }
                .buttonStyle(.rafePress)
                .accessibilityLabel(torchOn ? "Turn the torch off" : "Turn the torch on")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func chromeCircle(_ symbol: String, active: Bool = false) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(active ? Color.black : mintish)
            .frame(width: 44, height: 44)
            .background(Circle().fill(active ? mintish : Color.black.opacity(0.45)))
            .contentShape(Circle())
    }

    private var reticle: some View {
        let found = showsCard
        let isLabel = mode == .label
        return RoundedRectangle(cornerRadius: 24, style: .continuous)
            .fill(found ? mintish.opacity(0.08) : .clear)
            .stroke(mintish, lineWidth: found ? 3 : 2)
            // A table is taller than a code, and a small phone has less room.
            .frame(width: isLabel ? 290 : 250)
            .frame(minHeight: isLabel ? 130 : 150, maxHeight: isLabel ? 320 : 150)
            .accessibilityHidden(true)
    }

    private var hintLine: some View {
        Text(hint)
            .font(.themeSans(size: 14, weight: .semibold))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(.black.opacity(0.45)))
            .padding(.top, 14)
            .padding(.horizontal, 24)
    }

    private var hint: String {
        if mode == .label { return labelError ?? labelHint }
        switch phase {
        case .lookup: return "looking it up…"
        default: break
        }
        switch scanHelp {
        case .otherCode: return "that's another code. Rafe needs the stripes with the numbers under them"
        case .takesLong: return ScannerVC.hasTorch
            ? "hold it a hand away and flat. In the dark, the light at the top helps"
            : "hold it a hand away and flat"
        case nil: return "point at the code — Rafe reads it herself"
        }
    }

    /// Says the one thing that helps now, from what was read so far.
    private var labelHint: String {
        guard evidence.hasNumbers else {
            return scanHelp == nil ? "point at the nutrition table. Rafe reads it herself"
                : "come closer, until the table fills the frame"
        }
        let missing = evidence.missing
        if missing.isEmpty {
            return evidence.needsServing ? "now show the serving size, so Rafe knows what this counts"
                : "hold it still, checking the sum"
        }
        if missing.count > 2 { return "hold it still, reading…" }
        return "hold it still, looking for the \(ListFormatter.localizedString(byJoining: missing.map(\.title)))"
    }

    private var bottomControls: some View {
        VStack(spacing: 18) {
            if mode == .label {
                labelCaptureRow
            } else {
                Button { activeSheet = .manual } label: {
                    Label("Enter code manually", systemImage: "character.viewfinder")
                        .font(.themeSans(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(.black.opacity(0.55)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.rafePress)
            }
            if FeatureFlags.nutritionLabelOCR {
                modeSwitch
            }
        }
        .padding(.bottom, 20)
    }

    private var modeSwitch: some View {
        HStack(spacing: 4) {
            modeButton("Barcode", systemImage: "barcode.viewfinder", target: .barcode)
            modeButton("Nutrition label", systemImage: "text.viewfinder", target: .label)
        }
        .padding(4)
        .background(Capsule().fill(.black.opacity(0.55)))
    }

    private func modeButton(_ title: String, systemImage: String, target: Mode) -> some View {
        let selected = mode == target
        return Button { switchMode(to: target) } label: {
            Label(title, systemImage: systemImage)
                .font(.themeSans(size: 14, weight: .semibold))
                .foregroundStyle(selected ? Color.black.opacity(0.85) : Color.white)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Capsule().fill(selected ? Color.white : Color.clear))
                .contentShape(Capsule())
        }
        .buttonStyle(.rafePress)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var labelCaptureRow: some View {
        HStack {
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(.black.opacity(0.55)))
            }
            .accessibilityLabel("Choose a photo of the nutrition label")
            Spacer()
            Button { takeLabelPhoto() } label: {
                ZStack {
                    PetalRing()
                    Circle().fill(Color.white).frame(width: 58, height: 58)
                }
                .frame(width: 86, height: 86)
            }
            .buttonStyle(.plain)
            .disabled(phase != .scan || isShooting)
            .accessibilityLabel("Photograph the nutrition label")
            Spacer()
            Color.clear.frame(width: 52, height: 52)
        }
        .padding(.horizontal, 36)
    }

    private var readingOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView().tint(mintish)
                Text("Reading the label…")
                    .font(.themeSerif(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                Text("On this phone — nothing is uploaded.")
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(24)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(.black.opacity(0.6)))
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Card

    private var cardLayer: some View {
        ViewThatFits(in: .vertical) {
            cardSurface
            ScrollView { cardSurface }
                .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
    }

    private var cardSurface: some View {
        resultCard
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.rafeOat))
            .shadow(color: .black.opacity(0.25), radius: 20, y: -4)
    }

    @ViewBuilder
    private var resultCard: some View {
        switch phase {
        case .ready:
            if let meal { portionCard(header: AnyView(productHeader(meal)), isLabel: false) }
        case .label:
            if labelPer100 != nil {
                portionCard(header: AnyView(labelHeader), isLabel: true)
            } else {
                labelIncompleteCard
            }
        case .unknown:
            missCard
        case .failed:
            failedCard
        case .scan, .lookup, .reading:
            EmptyView()
        }
    }

    private func portionCard(header: AnyView, isLabel: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let values = nutrition(for: portionGrams) {
                heroLine(values)
                macroLine(values)
            }
            if let note = cardNote(isLabel: isLabel) {
                Text(note)
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            portionChips
            if repeatable != nil { servingsRow }
            if portion == .custom { customRow }
            addButton(isLabel: isLabel)
            secondaryRow(isLabel: isLabel)
        }
    }

    private func productHeader(_ meal: BarcodeMemory.Meal) -> some View {
        HStack(alignment: .top, spacing: 12) {
            productWords(meal)
            Spacer(minLength: 0)
            // The pack itself: one look says it is the right one.
            if let photo = product?.imageURL, !typeSize.isAccessibilitySize {
                AsyncImage(url: photo, transaction: Transaction(animation: .easeOut(duration: 0.2))) { state in
                    if let image = state.image {
                        image.resizable().scaledToFit()
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 60, height: 60)
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white))
                .accessibilityHidden(true)
            }
        }
    }

    private func productWords(_ meal: BarcodeMemory.Meal) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(meal.name)
                .font(.themeSerif(size: 21, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
            if let product, !isRemembered || isAsInLibrary(meal, product) {
                subtitle(for: product)
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                    .tint(Color.rafeBrand)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Remembered on this phone")
                    .font(.themeSans(size: 13, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
            }
        }
    }

    /// She may have corrected the numbers. Then they are hers, and the library
    /// isn't named as their source.
    private func isAsInLibrary(_ meal: BarcodeMemory.Meal, _ product: BarcodeProduct) -> Bool {
        abs(meal.kcalPer100 - BarcodeProductMapper.memoryMeal(from: product).kcalPer100) <= max(2, meal.kcalPer100 * 0.02)
    }

    /// "<brand> · <quantity> · <source>", the source linked where it has a page.
    private func subtitle(for product: BarcodeProduct) -> Text {
        // The name often ends with the brand already; once is enough.
        var product = product
        if let brand = product.brand, meal?.name.localizedCaseInsensitiveContains(brand) == true { product.brand = nil }
        let base = BarcodeProductMapper.subtitle(for: product)
        switch product.source {
        case .openFoodFacts:
            var line = AttributedString(base.map { "\($0) · " } ?? "")
            var source = AttributedString("Open Food Facts (ODbL)")
            source.link = URL(string: "https://world.openfoodfacts.org/product/\(product.gtin)") ?? RafeLegal.openFoodFactsURL
            line.append(source)
            return Text(line)
        case .usdaBranded:
            return Text(verbatim: [base, "USDA FoodData Central"].compactMap { $0 }.joined(separator: " · "))
        case .userSaved:
            return Text(verbatim: [base, "Saved by you"].compactMap { $0 }.joined(separator: " · "))
        }
    }

    private var labelHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Name it, if you like", text: $labelProductName)
                .font(.themeSerif(size: 20, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .focused($nameFocused)
                .submitLabel(.done)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.rafeSurf))
                .accessibilityLabel("Product name")
            Text(code.isEmpty ? "Read from the label on this phone"
                              : "Read from the label on this phone · remembered by its code")
                .font(.themeSans(size: 13, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func cardNote(isLabel: Bool) -> String? {
        if isLabel {
            guard let reading = labelReading else { return nil }
            if let field = reading.workedOut.flatMap(LabelEvidence.Field.init(rawValue:)) {
                return field == .kcal
                    ? "The calories weren't readable, so Rafe counted them from the rest. Tap Check the numbers to compare."
                    : "The \(field.title) wasn't readable, so Rafe worked it out from the calories. Tap Check the numbers to compare."
            }
            if !reading.lowConfidence.isEmpty { return "Some numbers were hard to read. Tap Check the numbers to compare." }
            if reading.isBasisGuessed {
                return "The label doesn't show what amount this is for, so Rafe counts it per 100 \(measure.rawValue)."
            }
            return reading.addsUp ? nil : "These numbers don't quite match the calories. Tap Check the numbers to compare."
        }
        guard let product, !isRemembered else { return nil }
        let missing = product.missingMacros
        if !missing.isEmpty {
            return "The library doesn't list its \(ListFormatter.localizedString(byJoining: missing)), so 0 is counted."
        }
        return product.needsReview ? "Numbers look unusual — check them on review." : nil
    }

    private func heroLine(_ values: Portion) -> some View {
        let number = Text(Self.wholeNumber(values.kcal))
            .font(.themeSerif(size: 42, weight: .semibold))
            .foregroundStyle(Color.rafeStroke)
        let unit = Text("kcal")
            .font(.themeSans(size: 16, weight: .semibold))
            .foregroundStyle(Color.rafeSub)
        let phrase = Text(portionPhrase)
            .font(.themeSans(size: 14, weight: .medium))
            .foregroundStyle(Color.rafeSub)
        return Text("\(number) \(unit)  \(phrase)")
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Self.wholeNumber(values.kcal)) kilocalories \(portionPhrase)")
    }

    private func macroLine(_ values: Portion) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { macroItems(values) }
            VStack(alignment: .leading, spacing: 6) { macroItems(values) }
        }
    }

    @ViewBuilder
    private func macroItems(_ values: Portion) -> some View {
        macroItem("Protein", values.p, Color.rafeBrand)
        macroItem("Carbs", values.c, Color.rafeButter)
        macroItem("Fat", values.f, Color.rafePeri)
    }

    private func macroItem(_ title: String, _ grams: Double, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text("\(title) \(Self.wholeNumber(grams)) g")
                .font(.themeSans(size: 14, weight: .medium))
                .foregroundStyle(Color.rafeStroke)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    private var portionChips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { chipButtons }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) { chipButtons }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Portion")
    }

    @ViewBuilder
    private var chipButtons: some View {
        ForEach(portions) { offered in
            chip(chipTitle(offered), .offered(offered.kind))
        }
        chip("Custom", .custom)
    }

    private func chipTitle(_ offered: BarcodePortion) -> String {
        let amount = "\(Self.gramsText(offered.amount)) \(measure.rawValue)"
        switch offered.kind {
        case .usual: return "Your usual · \(amount)"
        case .serving: return "1 serving · \(amount)"
        case .pack: return "All of it · \(amount)"
        case .hundred: return amount
        }
    }

    private func chip(_ title: String, _ choice: PortionChoice) -> some View {
        let selected = portion == choice
        return Button { select(choice) } label: {
            Text(title)
                .font(.themeSans(size: 14, weight: .semibold))
                .foregroundStyle(selected ? Color.rafeOnBrand : Color.rafeStroke)
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(selected ? Color.rafeBrand : Color.rafeSurf))
                .contentShape(Capsule())
        }
        .buttonStyle(.rafePress)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var servingsRow: some View {
        HStack(spacing: 12) {
            Text(repeatable?.kind == .serving ? "Servings" : "Times")
                .font(.themeSans(size: 15, weight: .semibold))
                .foregroundStyle(Color.rafeStroke)
            Spacer()
            stepButton("minus", label: "Less", enabled: servings > 0.5) {
                servings = max(0.5, servings - 0.5)
            }
            Text(Self.gramsText(servings))
                .font(.themeSans(size: 17, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Color.rafeStroke)
                .frame(minWidth: 32)
                .accessibilityLabel("\(Self.gramsText(servings)) \(repeatable?.kind == .serving ? "servings" : "times")")
            stepButton("plus", label: "More", enabled: servings < 10) {
                servings = min(10, servings + 0.5)
            }
        }
    }

    private func stepButton(_ symbol: String, label: String, enabled: Bool,
                            action: @escaping () -> Void) -> some View {
        Button {
            action()
            RafeFeedback.haptic(.selection)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.rafeSurf))
                .opacity(enabled ? 1 : 0.4)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private var customRow: some View {
        HStack(spacing: 12) {
            Text("Amount")
                .font(.themeSans(size: 15, weight: .semibold))
                .foregroundStyle(Color.rafeStroke)
            Spacer()
            HStack(spacing: 6) {
                TextField("100", text: $customGramsText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.themeSans(size: 17, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                    .focused($customFocused)
                    .frame(width: 72)
                    .accessibilityLabel("Amount in \(measure.spoken)")
                Text(measure.rawValue).lineLimit(1).minimumScaleFactor(0.8)
                    .font(.themeSans(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeSub)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Capsule().fill(Color.rafeSurf))
        }
    }

    private func addButton(isLabel: Bool) -> some View {
        Button {
            if isLabel { addFromLabel() } else { addFromBarcode() }
        } label: {
            Text(addTitle).lineLimit(1).minimumScaleFactor(0.8)
                .font(.themeSans(size: 17, weight: .bold))
                .foregroundStyle(Color.rafeOnBrand)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 52)
                .background(Capsule().fill(Color.rafeBrand))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func secondaryRow(isLabel: Bool) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 28) { secondaryButtons(isLabel: isLabel) }
            VStack(spacing: 0) { secondaryButtons(isLabel: isLabel) }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func secondaryButtons(isLabel: Bool) -> some View {
        if isLabel {
            textButton("Check the numbers", tint: Color.rafeBrand) { activeSheet = .labelForm }
            textButton("Retake", tint: Color.rafeSub) { retakeLabel() }
        } else {
            if let reviewable, onReview != nil {
                textButton("Review & adjust", tint: Color.rafeBrand) { review(reviewable) }
            }
            textButton("Scan another", tint: Color.rafeSub) { scanAnother() }
        }
    }

    private func textButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.themeSans(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.rafePress)
    }

    private func primaryButton(_ title: String, symbol: String? = nil,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.themeSans(size: 16, weight: .semibold))
            .foregroundStyle(Color.rafeOnBrand)
            .frame(maxWidth: .infinity)
            .frame(minHeight: 50)
            .background(Capsule().fill(Color.rafeBrand))
            .contentShape(Capsule())
        }
        .buttonStyle(.rafePress)
    }

    private func outlinedButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.themeSans(size: 15, weight: .semibold))
                .foregroundStyle(Color.rafeBrand)
                .frame(maxWidth: .infinity)
                .frame(minHeight: 48)
                .background(Capsule().strokeBorder(Color.rafeBrand, lineWidth: 1.4))
                .contentShape(Capsule())
        }
        .buttonStyle(.rafePress)
    }

    private var labelIncompleteCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Some numbers didn't come through.")
                .font(.themeSerif(size: 20, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
            Text(missingLabelLine)
                .font(.themeSans(size: 14, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .fixedSize(horizontal: false, vertical: true)
            primaryButton("Fill in the rest") { activeSheet = .labelForm }
            textButton("Retake", tint: Color.rafeSub) { retakeLabel() }
                .frame(maxWidth: .infinity)
        }
    }

    private var missingLabelLine: String {
        guard let reading = labelReading else { return "" }
        var missing: [String] = []
        if reading.kcal == nil { missing.append("energy") }
        if reading.protein == nil { missing.append("protein") }
        if reading.carbs == nil { missing.append("carbs") }
        if reading.fat == nil { missing.append("fat") }
        if reading.basis == .perServing, reading.servingGrams == nil { missing.append("the serving size") }
        guard !missing.isEmpty else { return "Check what Rafe read, then add it." }
        return "Rafe couldn't read \(ListFormatter.localizedString(byJoining: missing)). Type them in and it's done."
    }

    private var missCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            missTitleView
            Text(missBody)
                .font(.themeSans(size: 14, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .fixedSize(horizontal: false, vertical: true)
            if miss != .invalidCode {
                if FeatureFlags.nutritionLabelOCR {
                    primaryButton("Read its label", symbol: "text.viewfinder") { scanLabelForCode() }
                }
                outlinedButton("Describe it in words") { onDescribe(code); onDismiss() }
                outlinedButton("Type the numbers") { activeSheet = .labelForm }
            }
            textButton("Scan another", tint: Color.rafeSub) { scanAnother() }
                .frame(maxWidth: .infinity)
        }
    }

    private var failedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("couldn't reach the food library — try again")
                .font(.themeSerif(size: 20, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
            Text(failureDetail)
                .font(.themeSans(size: 14, weight: .medium))
                .foregroundStyle(Color.rafeSub)
                .fixedSize(horizontal: false, vertical: true)
            primaryButton("Try again") { retry() }
            if FeatureFlags.nutritionLabelOCR {
                outlinedButton("Read its label") { scanLabelForCode() }
            }
            textButton("Scan another", tint: Color.rafeSub) { scanAnother() }
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var missTitleView: some View {
        switch miss {
        case .notFound:
            Text("We don't know this one yet.")
                .font(.themeSerif(size: 20, weight: .bold))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
        case .partial(let name, _):
            Text(partialTitle(name))
                .font(.themeSerif(size: 20))
                .foregroundStyle(Color.rafeStroke)
                .fixedSize(horizontal: false, vertical: true)
        case .invalidCode:
            Text("That code isn't a food barcode.")
                .font(.themeSerif(size: 20, weight: .bold))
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
            "Point at its nutrition table once. Rafe reads it on your phone and knows this pack next time."
        case .invalidCode:
            "Point at the black-and-white barcode on the pack."
        }
    }

    private var failureDetail: String {
        switch lookupFailure {
        case .offline: "you look offline — the product library needs a connection"
        case .timeout: "the library took too long to answer"
        case .rateLimited: "the library is busy right now. Give it a moment"
        case .network, .none: "the connection dropped on the way"
        }
    }

    private var labelName: String {
        if case .partial(let name, _) = miss { return name }
        return ""
    }

    private var labelBrand: String {
        if case .partial(_, let brand) = miss { return brand ?? "" }
        return ""
    }

    /// The name the label form starts with: what she typed, or the library's.
    private var formName: String {
        let typed = labelProductName.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? labelName : typed
    }

    // MARK: - Portion

    private var measure: FoodMeasure {
        if phase == .label { return labelReading?.isLiquid == true ? .milliliters : .grams }
        return product?.measure ?? FoodMeasure(unit: meal?.unit) ?? .grams
    }

    private var portions: [BarcodePortion] {
        if phase == .label {
            return BarcodePortions.choices(serving: labelReading?.servingGrams.map { min($0, 1000) },
                                           pack: nil, usual: nil, measure: measure)
        }
        return BarcodePortions.choices(serving: product?.statedServing, pack: product?.singlePack,
                                       usual: usual, measure: measure)
    }

    /// The chosen portion when it can be had more than once: not 100, not a typed amount.
    private var repeatable: BarcodePortion? {
        guard case .offered(let kind) = portion, kind != .hundred else { return nil }
        return portions.first { $0.kind == kind }
    }

    /// Grams, or ml for a drink.
    private var portionGrams: Double {
        if portion == .custom { return customGrams ?? 100 }
        return repeatable.map { $0.amount * servings } ?? 100
    }

    /// The product as the review page should open it: with her own numbers
    /// when they are the ones on the card.
    private var reviewable: BarcodeProduct? {
        isRemembered ? BarcodeLookupService.shared.savedProduct(for: code) : product
    }

    private var customGrams: Double? {
        guard let value = Double(Self.normalizedDecimal(customGramsText)), value > 0 else { return nil }
        return min(value, 2000)
    }

    private var portionPhrase: String {
        let amount = "\(Self.gramsText(portionGrams)) \(measure.rawValue)"
        let times = Self.gramsText(servings)
        switch repeatable?.kind {
        case .usual:
            return servings == 1 ? "for your usual (\(amount))" : "for \(times) × your usual (\(amount))"
        case .serving:
            return servings == 1 ? "for 1 serving (\(amount))" : "for \(times) servings (\(amount))"
        case .pack:
            return servings == 1 ? "for all of it (\(amount))"
                : servings == 0.5 ? "for half of it (\(amount))" : "for \(times) of them (\(amount))"
        case .hundred, nil:
            return "for \(amount)"
        }
    }

    /// Calories and macros for a portion. Library products prefer their own
    /// per-serving numbers, nutrient by nutrient, like the review screen.
    private func nutrition(for grams: Double) -> Portion? {
        let factor = grams / 100
        if phase == .label {
            guard let per100 = labelPer100 else { return nil }
            return Portion(kcal: per100.kcal * factor, p: per100.p * factor,
                           c: per100.c * factor, f: per100.f * factor)
        }
        guard let meal else { return nil }
        var values = Portion(kcal: meal.kcalPer100 * factor, p: meal.p * factor,
                             c: meal.c * factor, f: meal.f * factor)
        if let product, !isRemembered {
            let exact = BarcodeProductMapper.nutrition(for: product, portionGrams: grams)
            if let kcal = exact.kcal { values.kcal = kcal }
            if let protein = exact.proteinGrams { values.p = protein }
            if let carbs = exact.carbohydrateGrams { values.c = carbs }
            if let fat = exact.fatGrams { values.f = fat }
        }
        return values
    }

    /// The label's numbers per 100 g, once every one of them was read.
    private var labelPer100: Portion? {
        guard let reading = labelReading,
              let kcal = reading.kcal, let protein = reading.protein,
              let carbs = reading.carbs, let fat = reading.fat else { return nil }
        var factor = 1.0
        if reading.basis == .perServing {
            guard let servingGrams = reading.servingGrams, servingGrams > 0 else { return nil }
            factor = 100 / servingGrams
        }
        let clean = BarcodeQuality.sanitized(BarcodeNutrition(
            kcal: kcal * factor,
            proteinGrams: protein * factor,
            carbohydrateGrams: carbs * factor,
            fatGrams: fat * factor
        ))
        guard let cleanKcal = clean.kcal, let cleanProtein = clean.proteinGrams,
              let cleanCarbs = clean.carbohydrateGrams, let cleanFat = clean.fatGrams else { return nil }
        return Portion(kcal: cleanKcal, p: cleanProtein, c: cleanCarbs, f: cleanFat)
    }

    private func preparePortion() {
        servings = 1
        customGramsText = ""
        portion = .offered(BarcodePortions.first(among: portions, usual: phase == .label ? nil : usual, measure: measure))
    }

    private func select(_ choice: PortionChoice) {
        guard portion != choice else { return }
        RafeFeedback.haptic(.selection)
        if choice == .custom, customGrams == nil {
            customGramsText = Self.gramsText(portionGrams)
        }
        servings = 1
        portion = choice
    }

    // MARK: - Actions

    private func close() {
        lookupTask?.cancel()
        labelTask?.cancel()
        onDismiss()
    }

    private func addFromBarcode() {
        guard var remembered = meal, let values = nutrition(for: portionGrams) else { return }
        let grams = portionGrams
        remembered.grams = grams
        remembered.unit = measure.rawValue
        BarcodeMemory.remember(code, remembered)
        // The same pack typed in by hand can have one digit less.
        if let gtin = GTINNormalizer.canonicalGTIN13(from: code), gtin != code {
            BarcodeMemory.remember(gtin, remembered)
        }
        commitAdd(name: remembered.name, values, grams: grams)
    }

    private func addFromLabel() {
        // A name helps her find it later, but it is never in the way.
        let typed = labelProductName.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = typed.isEmpty ? "Packaged food" : typed
        guard let per100 = labelPer100,
              let values = nutrition(for: portionGrams) else { return }
        let grams = portionGrams
        if !code.isEmpty {
            BarcodeLookupService.shared.saveUserProduct(
                BarcodeMemory.Meal(name: name, kcalPer100: per100.kcal, p: per100.p,
                                   c: per100.c, f: per100.f, grams: grams, unit: measure.rawValue),
                rawCode: code
            )
        }
        commitAdd(name: name, values, grams: grams)
    }

    /// A free scan is spent only here, when food is actually added.
    private func commitAdd(name: String, _ values: Portion, grams: Double) {
        nameFocused = false
        customFocused = false
        Gatekeeper.shared.consume(.barcode)
        onAdd(ScannedFood(name: name, kcal: values.kcal, protein: values.p, carbs: values.c, fat: values.f,
                          amount: grams, measure: measure))
        onDismiss()
    }

    private func review(_ product: BarcodeProduct) {
        openReview(product.makeDraft(portionGrams: portionGrams,
                                     mealType: mealType ?? MealDraft.guessedMealType()))
    }

    /// Hands the draft to the caller's review flow and leaves the scanner.
    private func openReview(_ draft: MealDraft) {
        activeSheet = nil
        Gatekeeper.shared.consume(.barcode)
        let action = onReview
        onDismiss()
        action?(draft)
    }

    private func switchMode(to target: Mode, keepCode: Bool = false) {
        guard mode != target else { return }
        RafeFeedback.haptic(.selection)
        lookupTask?.cancel()
        labelTask?.cancel()
        nameFocused = false
        customFocused = false
        lookAgain()
        if !keepCode {
            code = ""
            miss = .notFound
        }
        mode = target
        phase = .scan
        if target == .barcode { scanToken = UUID() }
    }

    /// From a code the libraries don't know: photograph its label, keeping the
    /// code so Rafe remembers the product next time.
    private func scanLabelForCode() {
        if labelProductName.isEmpty { labelProductName = labelName }
        switchMode(to: .label, keepCode: true)
    }

    /// One more look at the label, while she aims. As soon as the looks agree
    /// the card opens by itself.
    private func take(_ look: LabelLook) {
        guard readsLabels else { return }
        let before = evidence.missing.count
        evidence.add(look.reading)
        if evidence.missing.count < before {
            labelError = nil
            RafeFeedback.haptic(.soft(0.4))
        }
        if let settled = evidence.settled {
            showLabel(settled, image: look.still.map { UIImage(cgImage: $0) }, by: "looks")
        }
    }

    private func lookAgain() {
        evidence = LabelEvidence()
        labelError = nil
        scanHelp = nil
        labelStart = Date()
    }

    private func takeLabelPhoto() {
        guard phase == .scan, !isShooting else { return }
        isShooting = true
        labelError = nil
        RafeFeedback.haptic(.rigid(0.4))
        shotToken = UUID()
    }

    private func handleLabelPhoto(_ data: Data?) {
        isShooting = false
        guard mode == .label, phase == .scan else { return }
        guard let data else {
            labelError = "that photo didn't come through — try once more"
            return
        }
        labelError = nil
        phase = .reading
        labelTask?.cancel()
        labelTask = Task { @MainActor in
            let prepared = await Task.detached(priority: .userInitiated) {
                ScannerScreen.prepareLabelPhoto(data)
            }.value
            guard !Task.isCancelled else { return }
            guard let prepared else {
                failLabel("that photo couldn't be read — try another one")
                return
            }
            do {
                let readings = try await NutritionLabelOCR.labels(in: prepared.cgImage, orientation: prepared.orientation)
                guard !Task.isCancelled else { return }
                for reading in readings { evidence.add(reading) }
                guard let best = evidence.best else {
                    failLabel("no numbers found. Fill the frame with the table and try again")
                    return
                }
                showLabel(best, image: prepared.image, by: "photo")
            } catch is CancellationError {
                if phase == .reading { phase = .scan }
            } catch {
                failLabel("Rafe couldn't read that label. Try again, or type the numbers")
            }
        }
    }

    private func showLabel(_ reading: ParsedNutritionLabel, image: UIImage?, by way: String) {
        reportLabel(reading, by: way)
        labelReading = reading
        labelImage = image
        if labelProductName.isEmpty { labelProductName = labelName }
        RafeFeedback.haptic(.success)
        phase = .label
        preparePortion()
        if let values = nutrition(for: portionGrams) {
            AccessibilityNotification.Announcement(
                "Label read. \(Self.wholeNumber(values.kcal)) kilocalories \(portionPhrase)"
            ).post()
        }
    }

    /// How a label was read, so the share Rafe can't read is a number too.
    /// Never the code, never the product, never its numbers.
    private func reportLabel(_ reading: ParsedNutritionLabel, by way: String) {
        var missing = LabelEvidence.Field.allCases.filter { $0.value(in: reading) == nil }.map(\.rawValue)
        if reading.basis == .perServing, reading.servingGrams == nil { missing.append("serving") }
        RafeAnalytics.capture("label_read", [
            "by": way,
            "complete": missing.isEmpty,
            "missing": missing.joined(separator: ","),
            "worked_out": reading.workedOut ?? "none",
            "adds_up": reading.addsUp,
            "looks": evidence.looks,
            "ms": Int(Date().timeIntervalSince(labelStart) * 1000),
        ])
    }

    private func failLabel(_ message: String) {
        RafeFeedback.haptic(.warning)
        labelError = message
        phase = .scan
    }

    private func retakeLabel() {
        labelTask?.cancel()
        labelReading = nil
        labelImage = nil
        lookAgain()
        nameFocused = false
        customFocused = false
        phase = .scan
    }

    private func resolve(_ c: String) {
        guard phase == .scan || phase == .failed else { return }
        guard FeatureFlags.barcodePipelineV2 else {
            resolveLegacy(c)
            return
        }
        code = c
        scanHelp = nil
        lookupStart = Date()
        if let m = BarcodeMemory.recall(c) {
            showRemembered(m)
            return
        }
        phase = .lookup
        lookupFailure = nil
        lookupTask?.cancel()
        lookupTask = Task { @MainActor in
            let outcome = await BarcodeLookupService.shared.lookup(c)
            guard !Task.isCancelled else { return }
            apply(outcome)
        }
    }

    /// She has had this one: her numbers and her amount at once. What the
    /// library knows about the pack joins from the phone a moment later.
    private func showRemembered(_ m: BarcodeMemory.Meal) {
        meal = m
        product = nil
        isRemembered = true
        usual = m.grams
        preparePortion()
        phase = .ready
        announce()
        report("remembered")
        let asked = code
        lookupTask?.cancel()
        lookupTask = Task { @MainActor in
            guard let record = await BarcodeLookupService.shared.libraryRecord(for: asked),
                  !Task.isCancelled, code == asked, phase == .ready else { return }
            product = record
        }
    }

    /// Said aloud with VoiceOver, where the card can't be seen coming up.
    private func announce() {
        guard let meal, let values = nutrition(for: portionGrams) else { return }
        UIAccessibility.post(notification: .announcement,
                             argument: "\(meal.name), \(Self.wholeNumber(values.kcal)) kilocalories \(portionPhrase)")
    }

    /// How a scan ended, so the share of packs nobody knows is a number and
    /// not a guess. Never the code, never the product.
    private func report(_ outcome: String, source: BarcodeSourceID? = nil) {
        var properties: [String: Any] = [
            "outcome": outcome,
            "ms": Int(Date().timeIntervalSince(lookupStart) * 1000),
        ]
        if let source { properties["source"] = source.rawValue }
        RafeAnalytics.capture("barcode_scanned", properties)
    }

    /// The pre-flag path.
    private func resolveLegacy(_ c: String) {
        if let m = BarcodeMemory.recall(c) {
            meal = m
            preparePortion()
            phase = .ready
            return
        }
        phase = .lookup
        Task {
            if let h = await ProductLookup.fetch(c) {
                let kcal = h.kcalPer100 ?? 0
                meal = BarcodeMemory.Meal(name: h.brand.map { "\(h.name) · \($0)" } ?? h.name,
                    kcalPer100: kcal, p: h.p ?? 0, c: h.c ?? 0, f: h.f ?? 0, grams: 100)
                preparePortion()
                phase = .ready
            } else {
                RafeFeedback.haptic(.warning)
                phase = .unknown
            }
        }
    }

    private func apply(_ outcome: BarcodeLookupOutcome) {
        switch outcome {
        case .found(let found) where found.source == .userSaved:
            RafeFeedback.haptic(.success)
            showRemembered(BarcodeProductMapper.memoryMeal(from: found))
        case .found(let found):
            RafeFeedback.haptic(.success)
            product = found
            isRemembered = false
            usual = nil
            meal = BarcodeProductMapper.memoryMeal(from: found)
            preparePortion()
            phase = .ready
            announce()
            report(found.isComplete ? "found" : "found_part", source: found.source)
        case .partial(let name, let brand):
            RafeFeedback.haptic(.warning)
            product = nil
            meal = nil
            miss = .partial(name: name, brand: brand)
            phase = .unknown
            report("no_numbers")
        case .notFound:
            RafeFeedback.haptic(.warning)
            product = nil
            meal = nil
            miss = .notFound
            phase = .unknown
            report("not_found")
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
            report("failed_\(error)")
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
        labelTask?.cancel()
        meal = nil
        product = nil
        lookupFailure = nil
        isRemembered = false
        usual = nil
        scanHelp = nil
        miss = .notFound
        activeSheet = nil
        code = ""
        manualCode = ""
        labelReading = nil
        labelImage = nil
        labelProductName = ""
        labelError = nil
        nameFocused = false
        customFocused = false
        portion = .hundred
        servings = 1
        customGramsText = ""
        phase = .scan
        scanToken = UUID()
    }

    // MARK: - Manual code entry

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
                            Text("Look up").opacity(manualBusy ? 0 : 1).lineLimit(1).minimumScaleFactor(0.8)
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
        .rafeHalfSheet(canGrow: true)
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.rafeSurf)
        .interactiveDismissDisabled(manualBusy)
        .onAppear { manualFocused = true }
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

    // MARK: - Formatting and parsing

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

    /// A typed amount with Arabic-Indic or Persian digits and either decimal
    /// mark ("١٢٫٥", "12,5") read as a plain number string ("12.5").
    nonisolated static func normalizedDecimal(_ s: String) -> String {
        var out = ""
        for u in s.unicodeScalars {
            switch u.value {
            case 0x30...0x39: out.unicodeScalars.append(u)
            case 0x660...0x669: out += String(u.value - 0x660)
            case 0x6F0...0x6F9: out += String(u.value - 0x6F0)
            case 0x2E, 0x2C, 0x66B: out += "."
            default: continue
            }
        }
        return out
    }

    nonisolated static func wholeNumber(_ value: Double) -> String {
        String(Int(value.rounded()))
    }

    /// "45", "12.5": at most one decimal, none when it's a whole number.
    nonisolated static func gramsText(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
    }

    /// Downscales to 2000 px on the long edge and keeps the picture upright.
    nonisolated static func prepareLabelPhoto(_ data: Data)
        -> (cgImage: CGImage, orientation: CGImagePropertyOrientation, image: UIImage)? {
        guard let image = UIImage(data: data) else { return nil }
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        if longest <= 2000, let cgImage = image.cgImage {
            return (cgImage, cgOrientation(image.imageOrientation), image)
        }
        let scale = 2000 / longest
        let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        // Drawing bakes the orientation in, so the result is already upright.
        guard let cgImage = rendered.cgImage else { return nil }
        return (cgImage, .up, rendered)
    }

    nonisolated private static func cgOrientation(_ orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .upMirrored: return .upMirrored
        case .down: return .down
        case .downMirrored: return .downMirrored
        case .left: return .left
        case .leftMirrored: return .leftMirrored
        case .right: return .right
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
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
    /// True once a photo has been taken with the picture turned, on an open
    /// iPhone Duo or an iPad. Phones in portrait never touch the angle.
    private var hasTurnedPhotos = false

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
            self.matchPhotoToPreview()
            // It is read at 768 points: what counts is having it now, not one
            // more pass over the noise.
            let settings = AVCapturePhotoSettings()
            settings.photoQualityPrioritization = .speed
            self.photoOutput.capturePhoto(with: settings, delegate: self)
        }
    }

    /// The photo comes out the way the preview showed it.
    private func matchPhotoToPreview() {
        guard let shown = session.connections.first(where: { $0.videoPreviewLayer != nil })?.videoRotationAngle,
              shown != 90 || hasTurnedPhotos,
              let connection = photoOutput.connection(with: .video),
              connection.isVideoRotationAngleSupported(shown) else { return }
        connection.videoRotationAngle = shown
        hasTurnedPhotos = true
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
        uiView.rotation.follow(uiView.previewLayer)
    }

    final class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        let rotation = RafeCameraRotation()

        /// Every turn lays the view out again.
        override func layoutSubviews() {
            super.layoutSubviews()
            rotation.follow(previewLayer)
        }
    }
}
