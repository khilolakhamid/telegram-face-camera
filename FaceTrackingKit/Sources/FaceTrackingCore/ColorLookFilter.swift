import CoreImage
import Foundation

/// Цветовой фильтр «Фильтр 1» (по присланному примеру «до/после»): тёплые розово-красные тона и более яркие губы
/// без отдельной маски на губы, светлые участки остаются кремовыми, тёмные чуть уходят в тёмно-зелёный.
///
/// Как работает (так же, как в веб-превью):
/// 1. Матрица 3×3 в пространстве «яркость / красный−зелёный / жёлтый−синий»:
///    красно-зелёная ось усилена в 1.12 раза, жёлто-синяя ослаблена до 0.72, яркость не меняется.
/// 2. Тоновые кривые по каналам (33 точки, линейно между ними): тени приподняты и уведены в зелёный,
///    света чуть приглушены.
/// Обе операции собраны в одну 3D-таблицу (`CIColorCube`, 32³), поэтому на GPU это один проход.
/// `intensity` смешивает результат с исходным кадром (0 — без фильтра, 1 — полный эффект).
public final class ColorLookFilter {

    /// Сила эффекта 0…1 (настройка фильтра появится на экране позже).
    public var intensity: CGFloat = 1

    private static let matrix: [Double] = [1.0800, -0.1003, 0.0202, -0.0400, 1.0197, 0.0202, 0.1600, 0.0997, 0.7402]
    private static let curveR: [Double] = [0.1176, 0.1247, 0.1311, 0.1378, 0.1459, 0.1566, 0.1747, 0.2022, 0.2355, 0.2708, 0.3046, 0.3371, 0.3709, 0.4055, 0.4403, 0.4746, 0.5078, 0.5403, 0.5732, 0.6060, 0.6383, 0.6697, 0.6998, 0.7282, 0.7545, 0.7785, 0.8007, 0.8216, 0.8417, 0.8615, 0.8807, 0.8991, 0.9176]
    private static let curveG: [Double] = [0.1569, 0.1632, 0.1689, 0.1749, 0.1823, 0.1919, 0.2089, 0.2352, 0.2671, 0.3007, 0.3322, 0.3615, 0.3914, 0.4217, 0.4520, 0.4821, 0.5119, 0.5416, 0.5718, 0.6021, 0.6322, 0.6617, 0.6902, 0.7174, 0.7428, 0.7663, 0.7882, 0.8090, 0.8294, 0.8499, 0.8701, 0.8899, 0.9098]
    private static let curveB: [Double] = [0.1373, 0.1436, 0.1493, 0.1553, 0.1627, 0.1723, 0.1892, 0.2155, 0.2472, 0.2809, 0.3126, 0.3423, 0.3729, 0.4040, 0.4351, 0.4659, 0.4962, 0.5264, 0.5573, 0.5885, 0.6193, 0.6491, 0.6775, 0.7037, 0.7273, 0.7479, 0.7660, 0.7830, 0.8000, 0.8183, 0.8380, 0.8582, 0.8784]

    private let cube: CIFilter?

    public init() {
        let n = 32
        var data = [Float](repeating: 0, count: n * n * n * 4)
        let m = Self.matrix
        func curve(_ c: [Double], _ v: Double) -> Double {
            let x = min(max(v, 0), 1) * Double(c.count - 1)
            let i = min(Int(x), c.count - 2), f = x - Double(i)
            return c[i] + (c[i + 1] - c[i]) * f
        }
        var k = 0
        for b in 0..<n { for g in 0..<n { for r in 0..<n {
            let R = Double(r) / Double(n - 1), G = Double(g) / Double(n - 1), B = Double(b) / Double(n - 1)
            data[k] = Float(curve(Self.curveR, m[0] * R + m[1] * G + m[2] * B))
            data[k + 1] = Float(curve(Self.curveG, m[3] * R + m[4] * G + m[5] * B))
            data[k + 2] = Float(curve(Self.curveB, m[6] * R + m[7] * G + m[8] * B))
            data[k + 3] = 1
            k += 4
        } } }
        // Контексты приложения работают без управления цветом (значения пикселей sRGB как есть),
        // поэтому достаточно обычной CIColorCube: таблица применяется прямо к значениям sRGB, как в превью.
        let filter = CIFilter(name: "CIColorCube")
        filter?.setValue(n, forKey: "inputCubeDimension")
        filter?.setValue(data.withUnsafeBufferPointer { Data(buffer: $0) }, forKey: "inputCubeData")
        cube = filter
    }

    public func apply(to image: CIImage) -> CIImage {
        guard intensity > 0, let cube else { return image }
        cube.setValue(image, forKey: kCIInputImageKey)
        guard let out = cube.outputImage?.cropped(to: image.extent) else { return image }
        if intensity >= 1 { return out }
        // Смешивание с исходным кадром: out·k + image·(1−k).
        let k = intensity
        let faded = out.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: k)])
        return faded.composited(over: image)
    }
}
