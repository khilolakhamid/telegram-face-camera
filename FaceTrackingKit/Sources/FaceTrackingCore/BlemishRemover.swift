import CoreGraphics
import CoreImage
import Foundation

/// Удаление несовершенств кожи: убирает только отдельные мелкие точки (прыщи, небольшие пятна).
///
/// Кожа целиком не сглаживается и не размывается, черты лица не меняются:
/// 1. Маска кожи строится по точкам лица из `TrackedFace`: овал лица без краёв,
///    глаз, бровей, губ и носа. Поэтому обработка в каждом кадре следует за лицом.
/// 2. Пиксель — кандидат, если он заметно темнее или краснее своего окружения.
///    Там, где меняется освещение (крылья носа, скулы), кандидатов нет.
/// 3. Морфологическим «открытием» отбрасываются крупные области: остаются только мелкие пятна.
/// 4. Каждое пятно заполняется средним цветом здоровой кожи вокруг него (без самого пятна),
///    край пятна мягко растушёвывается. Всё остальное изображение не трогается.
/// 5. Линии и складки (тонкие вытянутые следы) отбрасываются: точка должна пережить сжатие на 1 px.
/// 6. Вокруг глаз — широкая защитная зона: веки, складка века, мешочки и линии под глазами не трогаются.
/// 7. Стабильность: маска ретуши копится между кадрами в `CIImageAccumulator`. Перед смешиванием
///    маска прошлого кадра переносится вслед за лицом (аффинное преобразование по глазам и подбородку),
///    поэтому ретушь едет вместе с лицом, плавно появляется и исчезает и не мигает от кадра к кадру.
///    Уже показанная точка держится по вдвое более мягкому порогу (гистерезис), поэтому
///    слабые точки на границе порога не мигают.
/// 8. Работает на всей коже лица (лоб, щёки, нос, подбородок), кроме зоны глаз.
///    Пряди волос, попавшие в овал лица, исключаются из маски с запасом: ретушь не выходит за кожу.
///
/// Только встроенные фильтры Core Image, работает на GPU. Ничего не сохраняет.
public final class BlemishRemover {

    public struct Settings: Sendable {
        /// Насколько точка должна быть темнее окружения (0…1 яркости).
        public var darkThreshold: CGFloat = 0.014
        /// Насколько точка должна быть краснее окружения.
        public var rednessThreshold: CGFloat = 0.024
        /// Порог перепада освещения, где точки не ищутся.
        public var lightingEdgeThreshold: CGFloat = 0.04
        public init() {}
    }

    public var settings = Settings()

    /// Маска ретуши прошлых кадров и опорные точки лица, к которым она привязана.
    private var accumulator: CIImageAccumulator?
    private var previousAnchors: [CGPoint]?

    public init() {}

    /// Забыть накопленную маску (смена источника, лицо потеряно).
    public func reset() {
        accumulator = nil
        previousAnchors = nil
    }

    /// - Parameters:
    ///   - image: ровный кадр (та же ориентация, что у кадра для трекера), начало координат Core Image.
    ///   - face: лицо из `FaceTracker` для этого или предыдущего кадра.
    /// - Returns: кадр, где на коже убраны отдельные точки. Без лица — исходный кадр.
    public func apply(to image: CIImage, face: TrackedFace?) -> CIImage {
        guard let face, !face.landmarks.isEmpty else { reset(); return image }
        let full = image.extent
        guard full.width > 0, full.height > 0, let anchors = anchors(of: face, in: full) else { reset(); return image }

        // Область лица в пикселях (Core Image: начало внизу слева) с запасом.
        let box = face.boundingBox
        let pad: CGFloat = 0.08
        var crop = CGRect(
            x: full.minX + (box.minX - box.width * pad) * full.width,
            y: full.minY + (1 - box.maxY - box.height * pad) * full.height,
            width: box.width * (1 + 2 * pad) * full.width,
            height: box.height * (1 + 2 * pad) * full.height
        ).integral.intersection(full)
        guard crop.width > 40, crop.height > 40 else { return image }
        crop = crop.integral

        guard let baseSkin = skinMask(face: face, imageExtent: full, crop: crop) else { return image }
        let region = image.cropped(to: crop)
        let faceWidth = box.width * full.width
        let r1 = max(3, faceWidth * 0.02)

        // Яркость и «краснота» (R − (G+B)/2), обе в сером виде.
        // 3×3-сглаживание убирает шум сжатия видео; веснушки и точки при этом остаются.
        let lum = boxBlur(gray(region, r: 0.299, g: 0.587, b: 0.114, bias: 0), radius: 1, crop: crop)
        let red = boxBlur(gray(region, r: 0.5, g: -0.25, b: -0.25, bias: 0.5), radius: 1, crop: crop)
        let mean1 = boxBlur(lum, radius: r1, crop: crop)
        let mean2 = boxBlur(lum, radius: r1 * 3, crop: crop)
        let meanRed = boxBlur(red, radius: r1, crop: crop)

        // Волосы: пряди внутри овала лица намного темнее средней кожи вокруг. Убираем их из маски с запасом.
        let bigR = faceWidth * 0.25
        let skinLum = boxBlur(multiply(lum, baseSkin), radius: bigR, crop: crop)
        let skinArea = boxBlur(baseSkin, radius: bigR, crop: crop)
        let localSkin = skinLum.applyingFilter("CIDivideBlendMode", parameters: [
            kCIInputBackgroundImageKey: skinLum, kCIInputImageKey: skinArea,
        ]).cropped(to: crop)
        let hair = multiply(threshold(subtract(scale(localSkin, by: 0.55), minus: mean1), at: 0.001), baseSkin)
        let skin = multiply(baseSkin, invert(morphologyMax(hair, radius: r1 * 2)))

        // Темнее окружения / краснее окружения.
        let darkness = subtract(mean1, minus: lum)
        let dark = threshold(darkness, at: settings.darkThreshold)
        let weakDark = multiply(threshold(darkness, at: settings.darkThreshold * 0.5), skin)
        let redder = threshold(subtract(red, minus: meanRed), at: settings.rednessThreshold)
        var candidates = maximum(dark, redder)

        // Перепады освещения — это рельеф лица, а не точки.
        let edge = threshold(
            add(subtract(mean1, minus: mean2), subtract(mean2, minus: mean1)),
            at: settings.lightingEdgeThreshold
        )
        candidates = multiply(candidates, invert(edge))
        candidates = multiply(candidates, skin)

        // Оставляем только мелкие пятна: всё, что переживает сжатие на r1, — крупная деталь.
        let large = morphologyMax(morphologyMin(candidates, radius: r1 * 0.9), radius: r1 * 1.3)
        var spots = multiply(candidates, invert(large))
        // Линии и складки тоньше 2 px не переживают сжатие на 1 px — остаются только «точки».
        spots = multiply(spots, morphologyMax(morphologyMin(spots, radius: 1), radius: 2))

        // Пятно чуть расширяем и растушёвываем край. Во время удержания лица новых точек не ищем.
        let detected = face.isPredicted
            ? CIImage(color: .black).cropped(to: crop)
            : multiply(morphologyMax(spots, radius: 2).clampedToExtent().applyingGaussianBlur(sigma: 1.5).cropped(to: crop), skin)

        // Сглаживание во времени: прошлую маску переносим вслед за лицом и смешиваем с новой.
        let alpha = multiply(stabilized(detected, keep: weakDark, anchors: anchors, full: full).cropped(to: crop), skin)
        let grown = threshold(alpha, at: 0.02)

        // Заливка. Цвет — средний цвет чистой кожи в узком кольце вокруг пятна: большой радиус захватывал
        // блики (нос, скулы) и давал светлые кружки.
        let weight = multiply(skin, invert(grown))
        let radius = max(4, r1 * 0.6)
        let numerator = boxBlur(multiplyColor(region, by: weight), radius: radius, crop: crop)
        let denominator = boxBlur(weight, radius: radius, crop: crop)
        let clean = numerator.applyingFilter("CIDivideBlendMode", parameters: [
            kCIInputBackgroundImageKey: numerator,
            kCIInputImageKey: denominator,
        ]).cropped(to: crop)
        // Яркость заливки не выше средней яркости кожи этого места вместе с веснушками (mean1):
        // на коже с веснушками заливка не выглядит светлым пятном. k = min(1, mean1 / яркость заливки).
        let cleanLum = gray(clean, r: 0.299, g: 0.587, b: 0.114, bias: 0)
        let ratio = scale(mean1, by: 1.006).applyingFilter("CIDivideBlendMode", parameters: [
            kCIInputBackgroundImageKey: scale(mean1, by: 1.006),
            kCIInputImageKey: cleanLum,
        ]).applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
        ]).cropped(to: crop)
        // Родная текстура кожи (поры, зерно) с соседнего участка: заливка не плоская.
        let offset = max(4, r1 * 0.7)
        let grain = subtract(lum, minus: mean1)
            .transformed(by: CGAffineTransform(translationX: offset, y: 0))
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: -0.024, y: -0.024, z: -0.024, w: 1),
                "inputMaxComponents": CIVector(x: 0.024, y: 0.024, z: 0.024, w: 1),
            ])
        let fill = add(multiplyColor(clean, by: ratio), grain).cropped(to: crop)

        let retouched = fill.applyingFilter("CIBlendWithMask", parameters: [
            kCIInputBackgroundImageKey: region,
            kCIInputMaskImageKey: alpha,
        ]).cropped(to: crop)

        return retouched.composited(over: image)
    }

    // MARK: - Стабильность между кадрами

    /// Опорные точки лица в координатах Core Image: центры глаз и подбородок.
    private func anchors(of face: TrackedFace, in full: CGRect) -> [CGPoint]? {
        func ci(_ p: CGPoint) -> CGPoint { CGPoint(x: full.minX + p.x * full.width, y: full.minY + (1 - p.y) * full.height) }
        func center(_ kind: FaceLandmarkRegion.Kind) -> CGPoint? {
            guard let points = face.landmarks.first(where: { $0.kind == kind })?.points, !points.isEmpty else { return nil }
            let sum = points.reduce(CGPoint.zero) { CGPoint(x: $0.x + $1.x, y: $0.y + $1.y) }
            return ci(CGPoint(x: sum.x / CGFloat(points.count), y: sum.y / CGFloat(points.count)))
        }
        guard let left = center(.leftEye), let right = center(.rightEye),
              let contour = face.landmarks.first(where: { $0.kind == .faceContour })?.points, !contour.isEmpty
        else { return nil }
        return [left, right, ci(contour[contour.count / 2])]
    }

    /// Маска ретуши, сглаженная во времени: EMA в системе координат лица + мягкий порог.
    /// Точка, найденная в одном кадре, почти не видна; найденная 2–3 кадра подряд проявляется
    /// примерно за 100 мс; пропавшая — плавно гаснет примерно за 100–150 мс.
    private func stabilized(_ detected: CIImage, keep: CIImage, anchors: [CGPoint], full: CGRect) -> CIImage {
        let black = CIImage(color: .black).cropped(to: full)
        if accumulator == nil || accumulator?.extent != full {
            accumulator = CIImageAccumulator(extent: full, format: .RGBA8)
            accumulator?.setImage(black)
            previousAnchors = nil
        }
        guard let accumulator else { return detected }

        var previous = accumulator.image()
        if let from = previousAnchors, let move = Self.affine(from: from, to: anchors) {
            previous = previous.transformed(by: move).composited(over: black).cropped(to: full)
        }
        // Гистерезис: там, где точка уже видна, она остаётся, пока кожа хотя бы вдвое слабее темнее порога.
        let held = multiply(threshold(previous, at: 0.3), keep.composited(over: black).cropped(to: full))
        let current = maximum(detected.composited(over: black), held).cropped(to: full)
        let blended = add(scale(previous, by: 0.7), scale(current, by: 0.3)).cropped(to: full)
        accumulator.setImage(blended)
        previousAnchors = anchors

        // Мягкий порог: (x − 0.25) / 0.5, обрезанный в 0…1.
        let v = CIVector(x: 2, y: 0, z: 0, w: 0)
        return accumulator.image()
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": v, "inputGVector": v, "inputBVector": v,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: -0.5, y: -0.5, z: -0.5, w: 0),
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
            ])
    }

    /// Аффинное преобразование, переводящее три точки `from` в три точки `to`.
    static func affine(from p: [CGPoint], to q: [CGPoint]) -> CGAffineTransform? {
        guard p.count == 3, q.count == 3 else { return nil }
        let det = (p[1].x - p[0].x) * (p[2].y - p[0].y) - (p[2].x - p[0].x) * (p[1].y - p[0].y)
        guard abs(det) > 1e-6 else { return nil }
        func solve(_ v0: CGFloat, _ v1: CGFloat, _ v2: CGFloat) -> (CGFloat, CGFloat, CGFloat) {
            // v = m·x + n·y + t для трёх точек
            let m = ((v1 - v0) * (p[2].y - p[0].y) - (v2 - v0) * (p[1].y - p[0].y)) / det
            let n = ((p[1].x - p[0].x) * (v2 - v0) - (p[2].x - p[0].x) * (v1 - v0)) / det
            return (m, n, v0 - m * p[0].x - n * p[0].y)
        }
        let (a, c, tx) = solve(q[0].x, q[1].x, q[2].x)
        let (b, d, ty) = solve(q[0].y, q[1].y, q[2].y)
        return CGAffineTransform(a: a, b: b, c: c, d: d, tx: tx, ty: ty)
    }

    // MARK: - Маска кожи

    private func skinMask(face: TrackedFace, imageExtent full: CGRect, crop: CGRect) -> CIImage? {
        let w = Int(crop.width), h = Int(crop.height)
        guard let context = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        // Нормализованная точка (начало вверху слева) → пиксель внутри crop (начало внизу слева).
        func point(_ p: CGPoint) -> CGPoint {
            CGPoint(
                x: full.minX + p.x * full.width - crop.minX,
                y: full.minY + (1 - p.y) * full.height - crop.minY
            )
        }
        func path(_ kind: FaceLandmarkRegion.Kind) -> CGPath? {
            guard let region = face.landmarks.first(where: { $0.kind == kind }), region.points.count > 1 else { return nil }
            let p = CGMutablePath()
            p.addLines(between: region.points.map(point))
            if region.isClosed { p.closeSubpath() }
            return p
        }

        let faceWidth = face.boundingBox.width * full.width
        let box = face.boundingBox
        let topLeft = point(CGPoint(x: box.minX, y: box.minY))
        let bottomRight = point(CGPoint(x: box.maxX, y: box.maxY))
        let faceRect = CGRect(
            x: min(topLeft.x, bottomRight.x), y: min(topLeft.y, bottomRight.y),
            width: abs(bottomRight.x - topLeft.x), height: abs(bottomRight.y - topLeft.y)
        )

        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))

        // Овал лица без краёв (линия роста волос, контур щёк).
        context.setFillColor(gray: 1, alpha: 1)
        context.fillEllipse(in: faceRect.insetBy(dx: faceRect.width * 0.07, dy: faceRect.height * 0.06))

        // Вырезаем глаза, брови, губы и нос с запасом.
        context.setFillColor(gray: 0, alpha: 1)

        // Защитная зона глаза: эллипс от брови до середины скулы (веки, складка века,
        // мешочки и линии под глазом), повёрнутый вместе с глазом.
        for kind in [FaceLandmarkRegion.Kind.leftEye, .rightEye] {
            guard let points = face.landmarks.first(where: { $0.kind == kind })?.points.map(point), points.count > 2 else { continue }
            var far = (points[0], points[1])
            var best: CGFloat = 0
            for a in points { for b in points { let d = hypot(a.x - b.x, a.y - b.y); if d > best { best = d; far = (a, b) } } }
            if far.0.x > far.1.x { far = (far.1, far.0) } // слева направо, чтобы «вниз» не перевернулось
            let eyeWidth = best
            let angle = atan2(far.1.y - far.0.y, far.1.x - far.0.x)
            let mid = CGPoint(x: (far.0.x + far.1.x) / 2, y: (far.0.y + far.1.y) / 2)
            // «Вниз по лицу» в координатах CG (начало внизу) — это −y, повёрнутое вместе с глазом.
            let down = CGPoint(x: sin(angle), y: -cos(angle))
            let center = CGPoint(x: mid.x + down.x * eyeWidth * 0.08, y: mid.y + down.y * eyeWidth * 0.08)
            context.saveGState()
            context.translateBy(x: center.x, y: center.y)
            context.rotate(by: angle)
            // Веки, складка века и мешочки под глазом; щёки ниже — уже кожа для ретуши.
            context.fillEllipse(in: CGRect(x: -eyeWidth * 0.9, y: -eyeWidth * 0.72, width: eyeWidth * 1.8, height: eyeWidth * 1.44))
            context.restoreGState()
        }

        context.setStrokeColor(gray: 0, alpha: 1)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        let cutouts: [(FaceLandmarkRegion.Kind, CGFloat)] = [
            (.leftEye, 0.10), (.rightEye, 0.10),
            (.leftEyebrow, 0.08), (.rightEyebrow, 0.08),
            (.outerLips, 0.045), (.nose, 0.035), // нос не вырезаем целиком: только край ноздрей
        ]
        for (kind, width) in cutouts {
            guard let p = path(kind) else { continue }
            let isOpenLine = kind == .leftEyebrow || kind == .rightEyebrow || kind == .nose
            if !isOpenLine {
                context.addPath(p)
                context.fillPath()
            }
            context.addPath(p)
            context.setLineWidth(faceWidth * width)
            context.strokePath()
        }
        // Контур челюсти: всё, что ниже/снаружи него, — не кожа лица.
        if let jaw = path(.faceContour) {
            context.addPath(jaw)
            context.setLineWidth(faceWidth * 0.12)
            context.strokePath()
        }

        guard let cgImage = context.makeImage() else { return nil }
        return CIImage(cgImage: cgImage).transformed(by: CGAffineTransform(translationX: crop.minX, y: crop.minY))
    }

    // MARK: - Помощники Core Image

    private func gray(_ image: CIImage, r: CGFloat, g: CGFloat, b: CGFloat, bias: CGFloat) -> CIImage {
        let v = CIVector(x: r, y: g, z: b, w: 0)
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": v, "inputGVector": v, "inputBVector": v,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0),
        ])
    }

    private func boxBlur(_ image: CIImage, radius: CGFloat, crop: CGRect) -> CIImage {
        image.clampedToExtent()
            .applyingFilter("CIBoxBlur", parameters: [kCIInputRadiusKey: max(1, radius)])
            .cropped(to: crop)
    }

    /// a − b (отрицательное обрезается до 0).
    private func subtract(_ a: CIImage, minus b: CIImage) -> CIImage {
        b.applyingFilter("CISubtractBlendMode", parameters: [kCIInputBackgroundImageKey: a])
    }

    private func add(_ a: CIImage, _ b: CIImage) -> CIImage {
        a.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: b])
    }

    private func maximum(_ a: CIImage, _ b: CIImage) -> CIImage {
        a.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: b])
    }

    private func multiply(_ a: CIImage, _ b: CIImage) -> CIImage {
        a.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: b])
    }

    private func multiplyColor(_ image: CIImage, by mask: CIImage) -> CIImage {
        mask.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: image])
    }

    private func scale(_ image: CIImage, by k: CGFloat) -> CIImage {
        image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ])
    }

    private func invert(_ image: CIImage) -> CIImage {
        image.applyingFilter("CIColorInvert")
    }

    /// Плавный порог: 0 ниже `value`, 1 чуть выше.
    private func threshold(_ image: CIImage, at value: CGFloat) -> CIImage {
        let k: CGFloat = 40
        let v = CIVector(x: k, y: 0, z: 0, w: 0)
        return image
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": v, "inputGVector": v, "inputBVector": v,
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: -value * k, y: -value * k, z: -value * k, w: 0),
            ])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
            ])
    }

    private func morphologyMin(_ image: CIImage, radius: CGFloat) -> CIImage {
        let extent = image.extent
        return image.clampedToExtent()
            .applyingFilter("CIMorphologyMinimum", parameters: [kCIInputRadiusKey: max(1, radius)])
            .cropped(to: extent)
    }

    private func morphologyMax(_ image: CIImage, radius: CGFloat) -> CIImage {
        let extent = image.extent
        return image.clampedToExtent()
            .applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: max(1, radius)])
            .cropped(to: extent)
    }
}
