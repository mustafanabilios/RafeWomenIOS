//
//  BarcodeScannerController.swift
//  RafeWomen
//
//  The camera layer for barcode scanning, hidden behind the
//  BarcodeScanning protocol so the SwiftUI experience is shared.
//
//  Primary: VisionKit DataScannerViewController (gated on BOTH
//  isSupported and isAvailable, A12+). Fallback: AVCaptureSession +
//  AVCaptureMetadataOutput with the same symbologies behind the same
//  protocol. Scanning starts only after presentation completes, stops
//  immediately on the first checksum-valid code, and stops in
//  viewWillDisappear.
//

import SwiftUI
import UIKit
import Vision
import VisionKit
// @preconcurrency: AVCaptureSession predates Sendable; the session is
// only touched from its own serial dispatch queues.
@preconcurrency import AVFoundation

// MARK: - Shared interface

@MainActor
protocol BarcodeScanningDelegate: AnyObject {
    /// rect is in the scanner view's coordinate space when known.
    func barcodeScannerDidDetect(code: String, rect: CGRect?)
    func barcodeScannerDidFail()
}

@MainActor
protocol BarcodeScanning: UIViewController {
    var delegate: BarcodeScanningDelegate? { get set }
    /// The viewfinder rect; VisionKit uses it to cut processing.
    var regionOfInterest: CGRect? { get set }
}

/// Symbologies for the food flow. QR and non-product codes are ignored.
let barcodeSymbologies: [VNBarcodeSymbology] = [.ean13, .ean8, .upce, .code128, .itf14]

/// Builds the best scanner for this device, or nil when no camera exists
/// (the screen then offers manual entry only).
@MainActor
func makeBarcodeScannerController() -> BarcodeScanning? {
    if DataScannerViewController.isSupported, DataScannerViewController.isAvailable {
        return DataScannerBarcodeController()
    }
    if UIImagePickerController.isSourceTypeAvailable(.camera) {
        return CaptureSessionBarcodeController()
    }
    return nil
}

// MARK: - VisionKit (primary)

final class DataScannerBarcodeController: UIViewController, BarcodeScanning {

    weak var delegate: BarcodeScanningDelegate?
    var regionOfInterest: CGRect?

    private var dataScanner: DataScannerViewController?
    private var hasStarted = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        startIfNeeded()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        dataScanner?.stopScanning()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if let regionOfInterest {
            dataScanner?.regionOfInterest = regionOfInterest
        }
    }

    private func startIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true

        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: barcodeSymbologies)],
            qualityLevel: .fast,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isGuidanceEnabled: false,
            isHighlightingEnabled: false
        )
        scanner.delegate = self
        if let regionOfInterest {
            scanner.regionOfInterest = regionOfInterest
        }
        addChild(scanner)
        scanner.view.frame = view.bounds
        scanner.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(scanner.view)
        scanner.didMove(toParent: self)
        dataScanner = scanner

        do {
            try scanner.startScanning()
        } catch {
            delegate?.barcodeScannerDidFail()
        }
    }

    private func stopImmediately() {
        dataScanner?.stopScanning()
    }
}

extension DataScannerBarcodeController: DataScannerViewControllerDelegate {

    func dataScanner(
        _ dataScanner: DataScannerViewController,
        didAdd addedItems: [RecognizedItem],
        allItems: [RecognizedItem]
    ) {
        guard case let .barcode(barcode) = addedItems.first,
              let payload = Self.payloadString(from: barcode),
              GTINNormalizer.canonicalGTIN13(from: payload) != nil else {
            return
        }
        // Stop on the first checksum-valid code to prevent double fires.
        stopImmediately()
        // Bounds is normalized (0…1); convert to view points. The
        // struct's members have changed spelling across SDK revisions
        // (corner points vs a rect), so derive the rect dynamically.
        let boundsRect = Self.rect(from: barcode.bounds)
        let size = view.bounds.size
        let rect = CGRect(
            x: boundsRect.minX * size.width,
            y: boundsRect.minY * size.height,
            width: boundsRect.width * size.width,
            height: boundsRect.height * size.height
        )
        delegate?.barcodeScannerDidDetect(code: payload, rect: rect)
    }

    // MARK: SDK-tolerant payload access

    /// VisionKit's barcode payload accessor has changed spelling across
    /// SDK revisions (a plain string in some, a tagged value in others),
    /// so read it dynamically: this compiles against the current SDK and
    /// works on whichever shape the runtime ships.
    private static func payloadString(from barcode: RecognizedItem.Barcode) -> String? {
        for child in Mirror(reflecting: barcode).children {
            switch child.label {
            case "payloadString":
                return child.value as? String
            case "payload", "value":
                return stringInside(child.value)
            default:
                continue
            }
        }
        return nil
    }

    private static func stringInside(_ value: Any) -> String? {
        if let string = value as? String { return string }
        let mirror = Mirror(reflecting: value)
        guard mirror.displayStyle == .enum,
              let child = mirror.children.first,
              let string = child.value as? String,
              !string.isEmpty else {
            return nil
        }
        return string
    }

    /// Reads the item bounds however this SDK spells them (corner
    /// points, an origin/size pair, or a plain rect).
    private static func rect(from bounds: Any) -> CGRect {
        var xs: [CGFloat] = []
        var ys: [CGFloat] = []
        for child in Mirror(reflecting: bounds).children {
            if let rect = child.value as? CGRect {
                return rect
            }
            if let point = child.value as? CGPoint {
                xs.append(point.x)
                ys.append(point.y)
            }
        }
        guard let minX = xs.min(), let minY = ys.min(),
              let maxX = xs.max(), let maxY = ys.max() else {
            return .zero
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

// MARK: - AVCapture fallback

final class CaptureSessionBarcodeController: UIViewController, BarcodeScanning {

    weak var delegate: BarcodeScanningDelegate?
    var regionOfInterest: CGRect?

    private let session = AVCaptureSession()
    private let previewLayer = AVCaptureVideoPreviewLayer()
    private let metadataOutput = AVCaptureMetadataOutput()
    private var isConfigured = false
    private var isStopped = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Theme.background)
        configureIfNeeded()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isStopped = false
        if !session.isRunning {
            let session = self.session
            DispatchQueue.global(qos: .userInitiated).async {
                session.startRunning()
            }
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if session.isRunning {
            let session = self.session
            DispatchQueue.global(qos: .userInitiated).async {
                session.stopRunning()
            }
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer.frame = view.bounds
        if let regionOfInterest {
            metadataOutput.rectOfInterest = previewLayer.metadataOutputRectConverted(fromLayerRect: regionOfInterest)
        }
    }

    private func configureIfNeeded() {
        guard !isConfigured,
              let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else {
            delegate?.barcodeScannerDidFail()
            return
        }
        isConfigured = true
        session.beginConfiguration()
        session.addInput(input)
        if session.canAddOutput(metadataOutput) {
            session.addOutput(metadataOutput)
            let requested: [AVMetadataObject.ObjectType] = [.ean13, .ean8, .upce, .code128, .itf14]
            metadataOutput.metadataObjectTypes = requested.filter { metadataOutput.availableMetadataObjectTypes.contains($0) }
            metadataOutput.setMetadataObjectsDelegate(self, queue: .main)
        }
        session.commitConfiguration()
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.frame = view.bounds
        view.layer.addSublayer(previewLayer)
    }
}

extension CaptureSessionBarcodeController: AVCaptureMetadataOutputObjectsDelegate {

    /// Callbacks arrive on the main queue we registered, so this can hop
    /// onto the Main Actor safely.
    nonisolated func metadataOutput(
        _ output: AVCaptureMetadataOutput,
        didOutput metadataObjects: [AVMetadataObject],
        from connection: AVCaptureConnection
    ) {
        MainActor.assumeIsolated {
            guard !isStopped else { return }
            guard let object = metadataObjects.compactMap({ $0 as? AVMetadataMachineReadableCodeObject }).first,
                  let payload = object.stringValue,
                  GTINNormalizer.canonicalGTIN13(from: payload) != nil else {
                return
            }
            isStopped = true
            let session = self.session
            DispatchQueue.global(qos: .userInitiated).async {
                session.stopRunning()
            }
            let rect = previewLayer.layerRectConverted(fromMetadataOutputRect: object.bounds)
            delegate?.barcodeScannerDidDetect(code: payload, rect: rect)
        }
    }
}

// MARK: - SwiftUI bridge

struct BarcodeScannerView: UIViewControllerRepresentable {

    var onDetect: (String, CGRect?) -> Void
    var onFailure: () -> Void

    func makeUIViewController(context: Context) -> UIViewController {
        guard let controller = makeBarcodeScannerController() else {
            // No camera: an empty view; the screen shows manual entry.
            return UIViewController()
        }
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {
        (uiViewController as? BarcodeScanning)?.delegate = context.coordinator
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onDetect: onDetect, onFailure: onFailure)
    }

    final class Coordinator: BarcodeScanningDelegate, @unchecked Sendable {
        let onDetect: (String, CGRect?) -> Void
        let onFailure: () -> Void

        init(onDetect: @escaping (String, CGRect?) -> Void, onFailure: @escaping () -> Void) {
            self.onDetect = onDetect
            self.onFailure = onFailure
        }

        func barcodeScannerDidDetect(code: String, rect: CGRect?) {
            onDetect(code, rect)
        }

        func barcodeScannerDidFail() {
            onFailure()
        }
    }
}
