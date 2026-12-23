import AVFoundation
import SwiftUI
import UIKit


struct SessionCameraView: UIViewControllerRepresentable {
    let game: Game
    var onCapture: (Data) -> Void
    var onCancel: () -> Void
    var onUnavailable: () -> Void = {}

    func makeUIViewController(context: Context) -> SessionCameraViewController {
        let controller = SessionCameraViewController(game: game)
        controller.onCapture = onCapture
        controller.onCancel = onCancel
        controller.onUnavailable = onUnavailable
        return controller
    }

    func updateUIViewController(_ uiViewController: SessionCameraViewController, context: Context) {}
}

final class SessionCameraViewController: UIViewController {
    var onCapture: ((Data) -> Void)?
    var onCancel: (() -> Void)?
    var onUnavailable: (() -> Void)?

    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let sessionQueue = DispatchQueue(label: "com.tsubuzaki.DJDX.SessionCamera")
    private let previewLayer = AVCaptureVideoPreviewLayer()
    private let topGradient = CAGradientLayer()
    private let bottomGradient = CAGradientLayer()
    private let hintLabel = UILabel()
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var previewRotationObservation: NSKeyValueObservation?
    private var captureDelegate: PhotoCaptureDelegate?

    private let overlayView = UIView()
    private let shutterButton = UIButton(type: .custom)
    private let cancelButton = UIButton(type: .system)
    private let shutterHaptic = UIImpactFeedbackGenerator(style: .rigid)
    private var overlayAngle: CGFloat = .pi / 2
    private let isPortraitScreen: Bool

    init(game: Game) {
        isPortraitScreen = game == .soundVoltex
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        previewLayer.session = session
        previewLayer.videoGravity = .resizeAspect
        view.layer.addSublayer(previewLayer)
        topGradient.colors = [UIColor.black.withAlphaComponent(0.6).cgColor, UIColor.clear.cgColor]
        bottomGradient.colors = [UIColor.clear.cgColor, UIColor.black.withAlphaComponent(0.6).cgColor]
        view.layer.addSublayer(topGradient)
        view.layer.addSublayer(bottomGradient)
        overlayView.backgroundColor = .clear
        overlayView.isUserInteractionEnabled = false
        view.addSubview(overlayView)
        configureControls()
        sessionQueue.async { [weak self] in self?.configureSession() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        shutterHaptic.prepare()
        sessionQueue.async { [weak self] in
            guard let self, !self.session.isRunning else { return }
            self.session.startRunning()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        sessionQueue.async { [weak self] in
            guard let self, self.session.isRunning else { return }
            self.session.stopRunning()
        }
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            self?.applyPreviewRotation()
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = view.bounds
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = bounds
        let fade: CGFloat = 160
        topGradient.frame = CGRect(x: 0, y: 0, width: bounds.width, height: fade)
        bottomGradient.frame = CGRect(x: 0, y: bounds.height - fade, width: bounds.width, height: fade)
        CATransaction.commit()

        let isPortrait = bounds.height > bounds.width
        let isRotated = isPortrait && !isPortraitScreen
        overlayAngle = isRotated ? .pi / 2 : 0
        overlayView.bounds = isRotated
            ? CGRect(x: 0, y: 0, width: bounds.height, height: bounds.width)
            : bounds
        overlayView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        overlayView.transform = CGAffineTransform(rotationAngle: overlayAngle)

        layoutHintLabel()
        layoutControls()
        applyPreviewRotation()
    }

    private func layoutControls() {
        let bounds = view.bounds
        let safe = view.safeAreaInsets
        let landscape = bounds.width > bounds.height

        cancelButton.frame = CGRect(x: safe.left + 20, y: safe.top + 20, width: 48, height: 48)

        let shutter: CGFloat = 80
        if landscape {
            shutterButton.frame = CGRect(x: bounds.width - safe.right - 24 - shutter,
                                         y: bounds.midY - shutter / 2, width: shutter, height: shutter)
        } else {
            shutterButton.frame = CGRect(x: bounds.midX - shutter / 2,
                                         y: bounds.height - safe.bottom - 24 - shutter,
                                         width: shutter, height: shutter)
        }
    }

    private func overlaySafeInsets() -> UIEdgeInsets {
        let safe = view.safeAreaInsets
        if overlayAngle == 0 { return safe }
        return UIEdgeInsets(top: safe.right, left: safe.top, bottom: safe.left, right: safe.bottom)
    }

    private func layoutHintLabel() {
        let safe = overlayView.bounds.inset(by: overlaySafeInsets())
        let maxWidth = max(0, safe.width - 176)
        let size = hintLabel.sizeThatFits(CGSize(width: maxWidth, height: .greatestFiniteMagnitude))
        let width = min(size.width, maxWidth)
        hintLabel.frame = CGRect(x: safe.midX - width / 2, y: safe.minY + 36, width: width, height: size.height)
    }

    private func applyPreviewRotation() {
        guard let coordinator = rotationCoordinator, let connection = previewLayer.connection else { return }
        let angle = coordinator.videoRotationAngleForHorizonLevelPreview
        if connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input),
              session.canAddOutput(photoOutput) else {
            session.commitConfiguration()
            DispatchQueue.main.async { [weak self] in self?.onUnavailable?() }
            return
        }
        session.addInput(input)
        session.addOutput(photoOutput)
        session.commitConfiguration()
        session.startRunning()

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let coordinator = AVCaptureDevice.RotationCoordinator(
                device: device, previewLayer: self.previewLayer
            )
            self.rotationCoordinator = coordinator
            self.observeRotation(coordinator)
            self.shutterButton.isEnabled = true
            self.view.setNeedsLayout()
        }
    }

    private func observeRotation(_ coordinator: AVCaptureDevice.RotationCoordinator) {
        previewRotationObservation = coordinator.observe(
            \.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]
        ) { [weak self] _, _ in
            Task { @MainActor in self?.applyPreviewRotation() }
        }
    }

    private func configureControls() {
        shutterButton.isEnabled = false
        var shutterConfig = UIButton.Configuration.clearGlass()
        shutterConfig.cornerStyle = .fixed
        shutterConfig.background.cornerRadius = 40
        shutterConfig.contentInsets = .zero
        shutterConfig.image = circleImage(diameter: 72)
        shutterButton.configuration = shutterConfig
        shutterButton.addTarget(self, action: #selector(capture), for: .touchUpInside)

        var cancelConfig = glassButtonConfiguration()
        cancelConfig.image = UIImage(systemName: "xmark",
                                     withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .semibold))
        cancelConfig.cornerStyle = .fixed
        cancelConfig.background.cornerRadius = 24
        cancelButton.configuration = cancelConfig
        cancelButton.accessibilityLabel = NSLocalizedString("Shared.Cancel", comment: "")
        cancelButton.addTarget(self, action: #selector(cancel), for: .touchUpInside)

        hintLabel.text = NSLocalizedString("Sessions.Camera.Guide", comment: "")
        hintLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        hintLabel.textColor = .white
        hintLabel.textAlignment = .center
        hintLabel.numberOfLines = 2
        hintLabel.shadowColor = UIColor.black.withAlphaComponent(0.6)
        hintLabel.shadowOffset = CGSize(width: 0, height: 1)

        overlayView.addSubview(hintLabel)
        view.addSubview(shutterButton)
        view.addSubview(cancelButton)
    }

    private func circleImage(diameter: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: diameter, height: diameter)).image { _ in
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(x: 0, y: 0, width: diameter, height: diameter)).fill()
        }.withRenderingMode(.alwaysOriginal)
    }

    private func glassButtonConfiguration() -> UIButton.Configuration {
        var config: UIButton.Configuration
        config = .glass()
        config.baseForegroundColor = .white
        config.cornerStyle = .capsule
        return config
    }

    @objc private func capture() {
        shutterButton.isEnabled = false
        shutterHaptic.impactOccurred()
        let settings: AVCapturePhotoSettings
        if photoOutput.availablePhotoCodecTypes.contains(.jpeg) {
            settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        } else {
            settings = AVCapturePhotoSettings()
        }
        if let coordinator = rotationCoordinator,
           let connection = photoOutput.connection(with: .video) {
            let angle = coordinator.videoRotationAngleForHorizonLevelCapture
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        }
        let delegate = PhotoCaptureDelegate { [weak self] data in
            self?.handleCaptured(data)
        }
        captureDelegate = delegate
        photoOutput.capturePhoto(with: settings, delegate: delegate)
    }

    @objc private func cancel() {
        onCancel?()
    }

    private func handleCaptured(_ data: Data?) {
        captureDelegate = nil
        if let data {
            onCapture?(data)
        } else {
            shutterButton.isEnabled = true
        }
    }
}

private final class PhotoCaptureDelegate: NSObject, AVCapturePhotoCaptureDelegate {
    private let completion: @MainActor (Data?) -> Void

    init(completion: @escaping @MainActor (Data?) -> Void) {
        self.completion = completion
    }

    func photoOutput(_ output: AVCapturePhotoOutput,
                     didFinishProcessingPhoto photo: AVCapturePhoto,
                     error: Error?) {
        let data = error == nil ? photo.fileDataRepresentation() : nil
        let completion = self.completion
        Task { @MainActor in completion(data) }
    }
}
