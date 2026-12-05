import AVFoundation
import Foundation

/// Кадры с камеры через `AVCaptureSession`.
///
/// Устройство выбирает вызывающий код (в приложении — фронтальная камера iPhone).
/// Кадры приходят уже повёрнутыми и (по желанию) отзеркаленными, поэтому
/// их ориентация всегда `.up`, и координаты лица совпадают с картинкой превью.
public final class CaptureFrameSource: NSObject, FrameSource, @unchecked Sendable {

    public enum SetupError: Error {
        case cannotAddInput
        case cannotAddOutput
    }

    public let session = AVCaptureSession()
    public let device: AVCaptureDevice
    public var onFrame: ((VideoFrame) -> Void)?

    /// Удалось ли отзеркалить кадры для анализа. Превью нужно зеркалить так же.
    public private(set) var isMirrored = false
    private let rotationAngle: CGFloat?

    private let sessionQueue = DispatchQueue(label: "FaceTrackingCore.Capture.session")
    private let videoQueue = DispatchQueue(label: "FaceTrackingCore.Capture.video", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()

    /// - Parameters:
    ///   - device: камера.
    ///   - rotationAngle: поворот кадра в градусах (90 — портрет на iPhone), `nil` — не поворачивать.
    ///   - mirrored: зеркалить ли кадр (как селфи-камера).
    ///   - preset: качество сессии.
    public init(
        device: AVCaptureDevice,
        rotationAngle: CGFloat? = nil,
        mirrored: Bool = true,
        preset: AVCaptureSession.Preset = .high
    ) throws {
        self.device = device
        self.rotationAngle = rotationAngle
        super.init()

        session.beginConfiguration()
        defer { session.commitConfiguration() }

        if session.canSetSessionPreset(preset) {
            session.sessionPreset = preset
        }

        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw SetupError.cannotAddInput }
        session.addInput(input)

        output.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: videoQueue)
        guard session.canAddOutput(output) else { throw SetupError.cannotAddOutput }
        session.addOutput(output)

        if let connection = output.connection(with: .video) {
            Self.apply(rotationAngle: rotationAngle, to: connection)
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = mirrored
                isMirrored = mirrored
            }
        }
    }

    /// Настроить соединение превью (`AVCaptureVideoPreviewLayer.connection`) так же,
    /// как кадры для анализа: тот же поворот и то же зеркалирование.
    public func configurePreviewConnection(_ connection: AVCaptureConnection?) {
        guard let connection else { return }
        Self.apply(rotationAngle: rotationAngle, to: connection)
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = isMirrored
        }
    }

    public func start() {
        sessionQueue.async {
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    public func stop() {
        sessionQueue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    /// Запросить доступ к камере.
    public static func requestAccess() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: .video)
        default: return false
        }
    }

    private static func apply(rotationAngle: CGFloat?, to connection: AVCaptureConnection) {
        guard let angle = rotationAngle else { return }
        if #available(iOS 17.0, *) {
            if connection.isVideoRotationAngleSupported(angle) {
                connection.videoRotationAngle = angle
            }
        } else if connection.isVideoOrientationSupported {
            switch angle {
            case 90: connection.videoOrientation = .portrait
            case 180: connection.videoOrientation = .landscapeLeft
            case 270: connection.videoOrientation = .portraitUpsideDown
            default: connection.videoOrientation = .landscapeRight
            }
        }
    }
}

extension CaptureFrameSource: AVCaptureVideoDataOutputSampleBufferDelegate {
    public func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        onFrame?(VideoFrame(pixelBuffer: pixelBuffer, orientation: .up, timestamp: time))
    }
}
