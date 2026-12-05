import CoreGraphics

/// Перевод нормализованных координат кадра в координаты view, где кадр показан
/// с заполнением (`resizeAspectFill`), как в `AVCaptureVideoPreviewLayer` и `AVPlayerLayer`.
public struct AspectFillMapping: Equatable, Sendable {
    /// Прямоугольник всего кадра в координатах view (может выходить за границы view).
    public let imageRect: CGRect

    public init(imageSize: CGSize, viewSize: CGSize) {
        guard imageSize.width > 0, imageSize.height > 0, viewSize.width > 0, viewSize.height > 0 else {
            imageRect = CGRect(origin: .zero, size: viewSize)
            return
        }
        let scale = max(viewSize.width / imageSize.width, viewSize.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        imageRect = CGRect(
            x: (viewSize.width - size.width) / 2,
            y: (viewSize.height - size.height) / 2,
            width: size.width,
            height: size.height
        )
    }

    public func point(_ normalized: CGPoint) -> CGPoint {
        CGPoint(
            x: imageRect.minX + normalized.x * imageRect.width,
            y: imageRect.minY + normalized.y * imageRect.height
        )
    }

    public func rect(_ normalized: CGRect) -> CGRect {
        CGRect(
            x: imageRect.minX + normalized.minX * imageRect.width,
            y: imageRect.minY + normalized.minY * imageRect.height,
            width: normalized.width * imageRect.width,
            height: normalized.height * imageRect.height
        )
    }
}
