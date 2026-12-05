import CoreImage
import MetalKit
import UIKit

/// Показывает обработанные кадры (Core Image → Metal) с заполнением, как превью камеры.
/// Используется, пока включён эффект: превью камеры не умеет показывать изменённые пиксели.
final class FilteredFrameView: MTKView {
    private let commandQueue: MTLCommandQueue?
    private let ciContext: CIContext?
    private let lock = NSLock()
    private var pendingImage: CIImage?

    init() {
        let device = MTLCreateSystemDefaultDevice()
        commandQueue = device?.makeCommandQueue()
        // Без управления цветом: пороги BlemishRemover подобраны в значениях пикселей sRGB.
        ciContext = device.map { CIContext(mtlDevice: $0, options: [.workingColorSpace: NSNull(), .cacheIntermediates: false]) }
        super.init(frame: .zero, device: device)
        framebufferOnly = false
        isPaused = true
        enableSetNeedsDisplay = false
        colorPixelFormat = .bgra8Unorm
        backgroundColor = .black
        isUserInteractionEnabled = false
    }

    required init(coder: NSCoder) { fatalError("init(coder:) не используется") }

    /// Можно вызывать с любой очереди: кадр будет нарисован на главной.
    func display(_ image: CIImage) {
        lock.lock()
        pendingImage = image
        lock.unlock()
        DispatchQueue.main.async { [weak self] in self?.draw() }
    }

    override func draw(_ rect: CGRect) {
        lock.lock()
        let image = pendingImage
        pendingImage = nil
        lock.unlock()
        guard let image, let ciContext, let drawable = currentDrawable,
              let buffer = commandQueue?.makeCommandBuffer() else { return }

        // Заполнение (aspect-fill) по центру.
        let target = drawableSize
        let extent = image.extent
        let scale = max(target.width / extent.width, target.height / extent.height)
        let scaled = image
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let offset = CGAffineTransform(
            translationX: (target.width - extent.width * scale) / 2,
            y: (target.height - extent.height * scale) / 2
        )
        ciContext.render(
            scaled.transformed(by: offset),
            to: drawable.texture,
            commandBuffer: buffer,
            bounds: CGRect(origin: .zero, size: target),
            colorSpace: CGColorSpaceCreateDeviceRGB()
        )
        buffer.present(drawable)
        buffer.commit()
    }
}
