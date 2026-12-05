import CoreVideo
import Foundation
import ImageIO

/// Кадр от любого источника (камера или видеофайл).
public struct VideoFrame: @unchecked Sendable {
    public let pixelBuffer: CVPixelBuffer
    /// Как повернуть буфер, чтобы получить ровное изображение (то, что видит пользователь).
    public let orientation: CGImagePropertyOrientation
    /// Время кадра в секундах.
    public let timestamp: TimeInterval

    public init(pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, timestamp: TimeInterval) {
        self.pixelBuffer = pixelBuffer
        self.orientation = orientation
        self.timestamp = timestamp
    }

    /// Размер ровного кадра в пикселях.
    public var uprightSize: CGSize {
        let w = CGFloat(CVPixelBufferGetWidth(pixelBuffer))
        let h = CGFloat(CVPixelBufferGetHeight(pixelBuffer))
        switch orientation {
        case .left, .leftMirrored, .right, .rightMirrored: return CGSize(width: h, height: w)
        default: return CGSize(width: w, height: h)
        }
    }
}

/// Источник кадров. Обработчик `onFrame` вызывается на фоновой очереди источника.
public protocol FrameSource: AnyObject {
    var onFrame: ((VideoFrame) -> Void)? { get set }
    func start()
    func stop()
}
