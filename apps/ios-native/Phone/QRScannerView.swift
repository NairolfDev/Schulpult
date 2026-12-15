import AVFoundation
import SwiftUI
import UIKit

/// The camera processes QR codes locally; neither frames nor payloads are persisted or logged.
struct QRScannerView: View {
    let language: String
    let onScan: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var message: String?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                QRScannerCamera(language: language, message: $message) { value in
                    onScan(value)
                    dismiss()
                }
                .ignoresSafeArea(edges: .bottom)
                Text(message ?? tr("Richte die Kamera auf den WebUntis-QR-Code.", "Point the camera at the WebUntis QR code."))
                    .multilineTextAlignment(.center)
                    .padding().frame(maxWidth: .infinity)
                    .background(.regularMaterial)
            }
            .navigationTitle(tr("QR-Code scannen", "Scan QR code"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(tr("Schließen", "Close")) { dismiss() } } }
        }
    }
}

private struct QRScannerCamera: UIViewControllerRepresentable {
    let language: String
    @Binding var message: String?
    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> ScannerController {
        ScannerController(language: language, onMessage: { message = $0 }, onScan: onScan)
    }
    func updateUIViewController(_ controller: ScannerController, context: Context) {}
    static func dismantleUIViewController(_ controller: ScannerController, coordinator: ()) { controller.stop() }
}

private final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "dev.nairolf.schulpult.qr-camera")
    private let language: String
    private let onMessage: (String?) -> Void
    private let onScan: (String) -> Void
    private var active = false // Accessed on the main thread.
    private var configured = false // Accessed on the capture queue.
    private var accepted = false // Accessed on the main thread.
    private var preview: AVCaptureVideoPreviewLayer?

    init(language: String, onMessage: @escaping (String?) -> Void, onScan: @escaping (String) -> Void) {
        self.language = language; self.onMessage = onMessage; self.onScan = onScan
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(layer)
        preview = layer
        NotificationCenter.default.addObserver(self, selector: #selector(backgrounded), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(foregrounded), name: UIApplication.willEnterForegroundNotification, object: nil)
    }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); preview?.frame = view.bounds }
    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); active = true; start() }
    override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); stop() }
    deinit { NotificationCenter.default.removeObserver(self) }

    @objc private func backgrounded() { stop() }
    @objc private func foregrounded() { if viewIfLoaded?.window != nil { active = true; start() } }
    func stop() { active = false; queue.async { [session] in if session.isRunning { session.stopRunning() } } }

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }
    private func start() {
        guard active, !accepted else { return }
        guard AVCaptureDevice.default(for: .video) != nil else {
            onMessage(tr("Keine Kamera verfügbar. Du kannst den QR-Link einfügen.", "No camera available. You can paste the QR link.")); return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configureAndStart()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.active else { return }
                    if granted { self.configureAndStart() } else { self.showDenied() }
                }
            }
        default: showDenied()
        }
    }
    private func showDenied() {
        onMessage(tr("Kamerazugriff ist deaktiviert. Erlaube ihn in den Einstellungen oder füge den QR-Link ein.", "Camera access is disabled. Allow it in Settings or paste the QR link."))
    }
    private func configureAndStart() {
        queue.async { [weak self] in
            guard let self else { return }
            if !self.configured {
                guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device), self.session.canAddInput(input) else { self.showUnavailable(); return }
                let output = AVCaptureMetadataOutput()
                guard self.session.canAddOutput(output) else { self.showUnavailable(); return }
                self.session.beginConfiguration()
                self.session.addInput(input)
                self.session.addOutput(output)
                guard output.availableMetadataObjectTypes.contains(.qr) else {
                    self.session.removeInput(input); self.session.removeOutput(output); self.session.commitConfiguration()
                    self.showUnavailable(); return
                }
                output.setMetadataObjectsDelegate(self, queue: .main)
                output.metadataObjectTypes = [.qr]
                self.session.commitConfiguration()
                self.configured = true
            }
            // A queued stop follows any start when the view is dismissed or backgrounded.
            if !self.session.isRunning { self.session.startRunning() }
        }
    }
    private func showUnavailable() {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.active else { return }
            self.onMessage(self.tr("Kamera konnte nicht gestartet werden. Du kannst den QR-Link einfügen.", "Could not start the camera. You can paste the QR link."))
        }
    }
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        guard active, !accepted, let value = metadataObjects.compactMap({ ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }).first else { return }
        guard (try? UntisQR.parse(value)) != nil else {
            onMessage(tr("Kein gültiger WebUntis-QR-Code. Bitte erneut versuchen.", "Not a valid WebUntis QR code. Please try again.")); return
        }
        accepted = true
        stop()
        onScan(value)
    }
}
