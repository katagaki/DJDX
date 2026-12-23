@preconcurrency import AVFoundation
import SwiftUI

struct LampTransferScannerView: View {

    @Environment(\.dismiss) private var dismiss

    let onScan: (String) -> Void
    @State private var cameraStatus = AVCaptureDevice.authorizationStatus(for: .video)

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if cameraStatus == .authorized {
                    LampTransferCameraView { code in
                        onScan(code)
                        dismiss()
                    }
                    .ignoresSafeArea()
                } else if cameraStatus == .denied || cameraStatus == .restricted {
                    ContentUnavailableView("Lamp.Receive.CameraDenied", systemImage: "camera.fill")
                        .foregroundStyle(.white)
                }
            }
            .overlay(alignment: .bottom) {
                if cameraStatus == .authorized {
                    Text("Lamp.Receive.Hint")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16.0)
                        .padding(.vertical, 10.0)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20.0))
                        .padding(24.0)
                }
            }
            .navigationTitle("Lamp.Receive")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .task {
            if cameraStatus == .notDetermined {
                cameraStatus = await AVCaptureDevice.requestAccess(for: .video) ? .authorized : .denied
            }
        }
    }
}

private struct LampTransferCameraView: UIViewControllerRepresentable {

    let onScan: (String) -> Void

    func makeUIViewController(context: Context) -> LampTransferCameraViewController {
        LampTransferCameraViewController(onScan: onScan)
    }

    func updateUIViewController(_ controller: LampTransferCameraViewController, context: Context) {
    }
}

private final class LampTransferCameraViewController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {

    private let onScan: (String) -> Void
    private let session = AVCaptureSession()
    private let sessionQueue = DispatchQueue(label: "com.tsubuzaki.DJDX.LampTransfer")
    private let previewLayer = AVCaptureVideoPreviewLayer()
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?
    private var hasScanned = false

    init(onScan: @escaping (String) -> Void) {
        self.onScan = onScan
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        previewLayer.session = session
        previewLayer.videoGravity = .resizeAspectFill
        view.layer.addSublayer(previewLayer)

        let output = AVCaptureMetadataOutput()
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input), session.canAddOutput(output) else { return }
        session.addInput(input)
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = output.availableMetadataObjectTypes.filter { $0 == .qr }

        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        rotationCoordinator = coordinator
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview,
                                                  options: [.initial, .new]) { [weak self] _, change in
            guard let angle = change.newValue else { return }
            Task { @MainActor in self?.rotatePreview(to: angle) }
        }
        let session = session
        sessionQueue.async { session.startRunning() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        previewLayer.frame = view.bounds
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        stop()
    }

    private func rotatePreview(to angle: CGFloat) {
        guard let connection = previewLayer.connection, connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    private func stop() {
        let session = session
        sessionQueue.async {
            if session.isRunning { session.stopRunning() }
        }
    }

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput,
                                    didOutput metadataObjects: [AVMetadataObject],
                                    from connection: AVCaptureConnection) {
        let codes = metadataObjects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }
        guard let code = codes.first else { return }
        MainActor.assumeIsolated {
            guard !hasScanned else { return }
            hasScanned = true
            stop()
            onScan(code)
        }
    }
}
