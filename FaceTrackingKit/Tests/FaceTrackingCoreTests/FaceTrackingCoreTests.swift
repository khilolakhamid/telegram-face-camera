import CoreGraphics
import CoreImage
import XCTest
@testable import FaceTrackingCore

final class FaceTrackingCoreTests: XCTestCase {
    func testAspectFillPortraitVideoInPortraitArea() {
        // Видео 1080×1920 в области камеры 393×698 pt.
        let mapping = AspectFillMapping(imageSize: CGSize(width: 1080, height: 1920), viewSize: CGSize(width: 393, height: 698))
        XCTAssertEqual(mapping.imageRect.width, 393, accuracy: 0.5)
        XCTAssertEqual(mapping.imageRect.midX, 196.5, accuracy: 0.01)
        XCTAssertEqual(mapping.imageRect.midY, 349, accuracy: 0.01)
        let center = mapping.point(CGPoint(x: 0.5, y: 0.5))
        XCTAssertEqual(center.x, 196.5, accuracy: 0.01)
        XCTAssertEqual(center.y, 349, accuracy: 0.01)
    }

    func testAspectFillLandscapeFrameIsCroppedSideways() {
        // Альбомный кадр 1280×720 в портретной области: края по бокам обрезаются.
        let mapping = AspectFillMapping(imageSize: CGSize(width: 1280, height: 720), viewSize: CGSize(width: 393, height: 698))
        XCTAssertEqual(mapping.imageRect.height, 698, accuracy: 0.01)
        XCTAssertLessThan(mapping.imageRect.minX, 0)
    }

    func testOneEuroPassesFirstValueAndSmoothsNoise() {
        var filter = OneEuroFilter(minCutoff: 1.2, beta: 4)
        XCTAssertEqual(filter.filter(0.5, at: 0), 0.5)
        var maxDeviation = 0.0
        for i in 1...60 {
            let noisy = 0.5 + (i.isMultiple(of: 2) ? 0.01 : -0.01)
            maxDeviation = max(maxDeviation, abs(filter.filter(noisy, at: Double(i) / 30) - 0.5))
        }
        XCTAssertLessThan(maxDeviation, 0.01)
    }

    func testOneEuroResetsWhenTimeGoesBack() {
        var filter = OneEuroFilter(minCutoff: 1, beta: 0)
        _ = filter.filter(0, at: 10)
        XCTAssertEqual(filter.filter(1, at: 0), 1) // видео пошло на новый круг
    }

    func testAffineFromThreePoints() {
        let from = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 0, y: 10)]
        let move = CGAffineTransform(rotationAngle: 0.3).scaledBy(x: 1.2, y: 1.2).translatedBy(x: 5, y: -3)
        let to = from.map { $0.applying(move) }
        let solved = try XCTUnwrap(BlemishRemover.affine(from: from, to: to))
        let probe = CGPoint(x: 7, y: 4)
        XCTAssertEqual(probe.applying(solved).x, probe.applying(move).x, accuracy: 1e-6)
        XCTAssertEqual(probe.applying(solved).y, probe.applying(move).y, accuracy: 1e-6)
    }

    func testIoU() {
        let a = CGRect(x: 0, y: 0, width: 1, height: 1)
        XCTAssertEqual(intersectionOverUnion(a, a), 1, accuracy: 1e-9)
        XCTAssertEqual(intersectionOverUnion(a, CGRect(x: 2, y: 2, width: 1, height: 1)), 0)
    }

    // MARK: - Цветовой фильтр

    private func renderPixel(_ image: CIImage) -> [Int] {
        let ctx = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        var px = [UInt8](repeating: 0, count: 4)
        ctx.render(image, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        return px.map(Int.init)
    }

    func testColorLookLiftsBlackIntoDarkGreen() {
        // Чёрный становится тёмно-зелёным (тени «уходят в зелёный»): G > R и G > B.
        let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))
        let px = renderPixel(ColorLookFilter().apply(to: black))
        XCTAssertEqual(px[0], 30, accuracy: 3)
        XCTAssertEqual(px[1], 40, accuracy: 3)
        XCTAssertEqual(px[2], 35, accuracy: 3)
        XCTAssertGreaterThan(px[1], px[0])
        XCTAssertGreaterThan(px[1], px[2])
    }

    func testColorLookZeroIntensityLeavesFrameUntouched() {
        let grey = CIImage(color: CIColor(red: 0.5, green: 0.4, blue: 0.3)).cropped(to: CGRect(x: 0, y: 0, width: 1, height: 1))
        let filter = ColorLookFilter()
        filter.intensity = 0
        XCTAssertEqual(renderPixel(filter.apply(to: grey)), renderPixel(grey))
    }
}
