import FaceTrackingCore
import SwiftUI

/// Отладочный слой: рамка лица, центр, ключевые точки и подпись с углами.
/// Кладётся поверх видеоповерхности того же размера (заполнение aspect-fill).
public struct FaceOverlayView: View {
    public struct Options: Equatable {
        public var showsBox = true
        public var showsLandmarks = true
        public var showsLabel = true
        public init(showsBox: Bool = true, showsLandmarks: Bool = true, showsLabel: Bool = true) {
            self.showsBox = showsBox
            self.showsLandmarks = showsLandmarks
            self.showsLabel = showsLabel
        }
    }

    private let result: FaceTrackingResult
    private let options: Options

    public init(result: FaceTrackingResult, options: Options = Options()) {
        self.result = result
        self.options = options
    }

    public var body: some View {
        Canvas { context, size in
            let mapping = AspectFillMapping(imageSize: result.imageSize, viewSize: size)
            for face in result.faces {
                draw(face, mapping: mapping, in: &context)
            }
        }
        .allowsHitTesting(false)
    }

    private func draw(_ face: TrackedFace, mapping: AspectFillMapping, in context: inout GraphicsContext) {
        let color: Color = face.isPredicted ? .orange : Color(red: 0.25, green: 0.95, blue: 0.55)
        let box = mapping.rect(face.boundingBox)

        if options.showsBox {
            context.stroke(Path(roundedRect: box, cornerRadius: 6), with: .color(color), lineWidth: 2)
            let c = mapping.point(face.center)
            var cross = Path()
            cross.move(to: CGPoint(x: c.x - 6, y: c.y))
            cross.addLine(to: CGPoint(x: c.x + 6, y: c.y))
            cross.move(to: CGPoint(x: c.x, y: c.y - 6))
            cross.addLine(to: CGPoint(x: c.x, y: c.y + 6))
            context.stroke(cross, with: .color(color), lineWidth: 1.5)
        }

        if options.showsLandmarks {
            for region in face.landmarks {
                let points = region.points.map(mapping.point)
                if points.count == 1, let p = points.first {
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)), with: .color(.cyan))
                    continue
                }
                var path = Path()
                path.addLines(points)
                if region.isClosed { path.closeSubpath() }
                context.stroke(path, with: .color(Color.white.opacity(0.85)), lineWidth: 1)
            }
        }

        if options.showsLabel {
            let deg: (Double?) -> String = { $0.map { String(format: "%+.0f°", $0 * 180 / .pi) } ?? "—" }
            let text = Text("#\(face.id)  roll \(deg(face.roll))  yaw \(deg(face.yaw))  pitch \(deg(face.pitch))")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundColor(color)
            context.draw(text, at: CGPoint(x: box.midX, y: box.minY - 10), anchor: .bottom)
        }
    }
}
