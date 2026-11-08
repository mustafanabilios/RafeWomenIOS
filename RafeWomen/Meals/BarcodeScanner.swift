import SwiftUI
@preconcurrency import AVFoundation
import UIKit

final class ScannerVC: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: (String) -> Void = { _ in }
    private let session = AVCaptureSession()
    private let meta = AVCaptureMetadataOutput()
    private var preview: AVCaptureVideoPreviewLayer!
    private var stopped = false
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        preview = AVCaptureVideoPreviewLayer(session: session)
        preview.videoGravity = .resizeAspectFill
        preview.frame = view.bounds
        view.layer.addSublayer(preview)
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.configure(); self?.session.startRunning()
        }
    }
    private func configure() {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) else { return }
        session.addInput(input)
        guard session.canAddOutput(meta) else { return }
        session.addOutput(meta)                                   // FIRST add...
        meta.setMetadataObjectsDelegate(self, queue: DispatchQueue(label: "rafe.scan"))
        // AVFoundation reports UPC-A as EAN-13; UPC-E is named `.upce` in its API.
        let supportedTypes: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128, .code39, .qr]
        meta.metadataObjectTypes = meta.availableMetadataObjectTypes.filter { type in   // ...THEN types
            supportedTypes.contains { $0.rawValue == type.rawValue }
        }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview.frame = view.bounds
        let r = view.bounds.insetBy(dx: view.bounds.width * 0.16, dy: view.bounds.height * 0.30)
        meta.rectOfInterest = preview.metadataOutputRectConverted(fromLayerRect: r)  // sensor coords
    }
    func metadataOutput(_ o: AVCaptureMetadataOutput, didOutput objs: [AVMetadataObject],
                        from c: AVCaptureConnection) {
        guard !stopped, let m = objs.first as? AVMetadataMachineReadableCodeObject,
              let code = m.stringValue, !code.isEmpty else { return }
        stopped = true
        DispatchQueue.main.async { [weak self] in
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.5)
            self?.onCode(code)
        }
    }
    func arm() { stopped = false }
    deinit { session.stopRunning() }
}
struct ScannerPreview: UIViewControllerRepresentable {
    var onCode: (String) -> Void
    func makeUIViewController(context: Context) -> ScannerVC {
        let v = ScannerVC(); v.onCode = onCode; return v
    }
    func updateUIViewController(_ vc: ScannerVC, context: Context) {}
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
        req.setValue("Rafe/1.0 (gentle nutrition; contact: support@rafe.app)", forHTTPHeaderField: "User-Agent")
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
    @State private var phase: Phase = .scan
    @State private var code = ""
    @State private var grams: Double = 100
    @State private var meal: BarcodeMemory.Meal? = nil
    @State private var showingManualEntry = false
    @State private var manualCode = ""
    enum Phase { case scan, lookup, ready, unknown }
    var body: some View {
        ZStack {
            ScannerPreview { c in code = c; resolve(c) }
                .ignoresSafeArea()
            VStack {
                HStack { Button(action: onDismiss) { xIcon }; Spacer() }
                    .padding(16)
                Spacer()
                RoundedRectangle(cornerRadius: 24)
                    .fill(phase == .scan ? .clear : mintish.opacity(0.08))
                    .stroke(mintish, lineWidth: phase == .scan ? 2 : 3)
                    .frame(width: 250, height: 150)
                Text(hint).font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white).padding(.top, 14)
                Spacer()
                Button { showingManualEntry = true } label: {
                    Label("Enter code manually", systemImage: "character.viewfinder")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .background(Capsule().fill(.black.opacity(0.55)))
                }.padding(.bottom, 30)
            }
            if phase == .ready || phase == .unknown { resultCard }
        }
        .sheet(isPresented: $showingManualEntry) { manualEntrySheet }
    }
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
                       case .unknown: "the world doesn't know this code — yet" }
    }
    private func resolve(_ c: String) {
        guard phase == .scan else { return }
        if let m = BarcodeMemory.recall(c) { meal = m; grams = m.grams; phase = .ready; return }
        phase = .lookup
        Task {
            if let h = await ProductLookup.fetch(c) {
                let kcal = h.kcalPer100 ?? 0
                meal = BarcodeMemory.Meal(name: h.brand.map { "\(h.name) · \($0)" } ?? h.name,
                    kcalPer100: kcal, p: h.p ?? 0, c: h.c ?? 0, f: h.f ?? 0, grams: 100)
                grams = 100; phase = .ready
            } else { phase = .unknown }
        }
    }
    private var resultCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let m = meal {
                Text(m.name).font(.themeSerif(size: 19, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Text("per 100 g · \(Int(m.kcalPer100)) kcal").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.rafeSub)
                Text("P \(Int(m.p.rounded())) g · C \(Int(m.c.rounded())) g · F \(Int(m.f.rounded())) g per 100 g")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(Color.rafeSub)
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
                    Text("Add to today").font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand).frame(maxWidth: .infinity)
                        .padding(.vertical, 14).background(Capsule().fill(Color.rafeBrand))
                }
            } else {
                Text("We don't know this plate yet.").font(.themeSerif(size: 16, weight: .bold))
                    .foregroundStyle(Color.rafeStroke)
                Text("Describe it in words once — Rafe will remember it by its code forever.")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.rafeSub)
                Button { onDescribe(code); onDismiss() } label: {
                    Text("Describe it in words").font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Color.rafeOnBrand).frame(maxWidth: .infinity)
                        .padding(.vertical, 14).background(Capsule().fill(Color.rafeBrand))
                }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.rafeSurf))
        .padding(.horizontal, 20).padding(.bottom, 40)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
    private var manualEntrySheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Type the numbers beneath the barcode.")
                    .font(.system(size: 14, weight: .medium)).foregroundStyle(Color.rafeSub)
                TextField("Barcode number", text: $manualCode)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.system(.title3, design: .monospaced))
                    .padding(14)
                    .background(Color.rafeOat, in: RoundedRectangle(cornerRadius: 14))
                Button("Look up") { submitManualCode() }
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.rafeOnBrand)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Capsule().fill(Color.rafeBrand))
                    .disabled(manualCode.filter(\.isNumber).isEmpty)
                    .opacity(manualCode.filter(\.isNumber).isEmpty ? 0.5 : 1)
            }
            .padding(20)
            .navigationTitle("Enter barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showingManualEntry = false }
                }
            }
        }
        .presentationDetents([.height(250)])
        .presentationBackground(Color.rafeSurf)
    }
    private func submitManualCode() {
        let entered = String(manualCode.filter(\.isNumber))
        guard !entered.isEmpty else { return }
        showingManualEntry = false
        manualCode = ""
        phase = .scan
        resolve(entered)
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
    private var captureCompletion: ((Data?) -> Void)?

    @Published var isDenied = false
    @Published var isUnavailable = false
    @Published var isTorchOn = false

    var hasTorch: Bool {
        AVCaptureDevice.default(for: .video)?.hasTorch == true
    }

    func start() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.configureAndStart()
                    } else {
                        self?.isDenied = true
                    }
                }
            }
        default:
            isDenied = true
        }
    }

    func stop() {
        setTorch(false)
        let session = session
        DispatchQueue.global(qos: .utility).async {
            if session.isRunning { session.stopRunning() }
        }
    }

    private func configureAndStart() {
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else {
            isUnavailable = true
            return
        }
        session.beginConfiguration()
        session.sessionPreset = .photo
        if session.canAddInput(input) { session.addInput(input) }
        if session.canAddOutput(photoOutput) { session.addOutput(photoOutput) }
        session.commitConfiguration()
        let session = session
        DispatchQueue.global(qos: .userInitiated).async {
            if !session.isRunning { session.startRunning() }
        }
    }

    func capture(completion: @escaping (Data?) -> Void) {
        guard session.isRunning, !isDenied, !isUnavailable else {
            completion(nil)
            return
        }
        captureCompletion = completion
        photoOutput.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
    }

    nonisolated func photoOutput(
        _ output: AVCapturePhotoOutput,
        didFinishProcessingPhoto photo: AVCapturePhoto,
        error: Error?
    ) {
        let data = photo.fileDataRepresentation()
        let completion = captureCompletion
        captureCompletion = nil
        DispatchQueue.main.async {
            completion?(data)
        }
    }

    func setTorch(_ on: Bool) {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
            isTorchOn = on
        } catch {
            isTorchOn = false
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
