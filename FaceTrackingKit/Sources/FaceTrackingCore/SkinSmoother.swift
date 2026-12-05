import CoreGraphics
import CoreImage
import Foundation

/// Сглаживание кожи лица. Отдельная функция, не связанная с `BlemishRemover`.
///
/// Как работает (только встроенные фильтры Core Image, на GPU, без накопления между кадрами):
/// 1. Маска кожи строится по точкам лица в каждом кадре: овал лица без самого края, без глаз,
///    бровей, губ и ноздрей. Край маски мягкий и идёт только внутрь, за пределы лица ретушь не выходит.
///    Пряди волос внутри овала (намного темнее кожи вокруг) исключаются с запасом.
/// 2. По яркости считается сохраняющий края фильтр (guided filter, ведущее изображение — сам кадр):
///    ровные участки с мелкими неровностями выравниваются, а резкие перепады (контур носа, губ, глаз,
///    тени, которые дают объём) сохраняются, поэтому черты, форма и объём лица не меняются.
/// 3. Поверх возвращается часть самой мелкой текстуры (поры, зерно), чтобы кожа не стала пластиковой.
/// 4. Поправка яркости добавляется ко всем трём каналам: оттенок кожи не меняется.
///
/// Маска пересчитывается по лицу каждого кадра, поэтому эффект сам следует за лицом при движениях
/// и поворотах головы; мягкий край маски скрывает небольшое дрожание точек.
public final class SkinSmoother {

    public struct Settings: Sendable {
        /// Сила эффекта внутри маски (0…1).
        public var strength: CGFloat = 0.8
        /// Порог «неровности» в долях яркости²: перепады слабее сглаживаются, сильнее — сохраняются.
        public var epsilon: CGFloat = 0.0017
        /// Какая доля самой мелкой текстуры возвращается (0 — пластик, 1 — без смягчения пор).
        public var grain: CGFloat = 0.45
        public init() {}
    }

    public var settings = Settings()

    public init() {}

    /// - Parameters:
    ///   - image: кадр (может быть уже после `BlemishRemover`), начало координат Core Image.
    ///   - face: лицо из `FaceTracker`.
    /// - Returns: кадр со сглаженной кожей лица. Без лица — исходный кадр.
    public func apply(to image: CIImage, face: TrackedFace?) -> CIImage {
        guard let face, !face.landmarks.isEmpty else { return image }
        let full = image.extent
        guard full.width > 0, full.height > 0 else { return image }

        let box = face.boundingBox
        let pad: CGFloat = 0.08
        let crop = CGRect(
            x: full.minX + (box.minX - box.width * pad) * full.width,
            y: full.minY + (1 - box.maxY - box.height * pad) * full.height,
            width: box.width * (1 + 2 * pad) * full.width,
            height: box.height * (1 + 2 * pad) * full.height
        ).integral.intersection(full)
        guard crop.width > 40, crop.height > 40, let baseMask = mask(face: face, imageExtent: full, crop: crop) else { return image }

        let faceWidth = box.width * full.width
        let r = max(3, faceWidth * 0.013)
        let region = image.cropped(to: crop)
        let lum = gray(region)

        // Волосы внутри овала: намного темнее средней кожи вокруг.
        let bigR = faceWidth * 0.25
        let skinLum = boxBlur(multiply(lum, baseMask), radius: bigR, crop: crop)
        let skinArea = boxBlur(baseMask, radius: bigR, crop: crop)
        let localSkin = divide(skinLum, by: skinArea, crop: crop)
        let mean1 = boxBlur(lum, radius: max(3, faceWidth * 0.02), crop: crop)
        let hair = multiply(threshold(subtract(scale(localSkin, by: 0.55), minus: mean1), at: 0.001), baseMask)
        let skin = multiply(baseMask, invert(morphologyMax(hair, radius: faceWidth * 0.04)))

        // Мягкий край только внутрь маски: m = маска · clamp(1.6·размытая − 0.3) · сила.
        let feather = linear(boxBlur(skin, radius: r * 1.2, crop: crop), k: 1.6, bias: -0.3, clamp: true)
        let weight = scale(multiply(skin, feather), by: settings.strength)

        // Guided filter по яркости: q = mean(a)·I + mean(b), где a = var / (var + ε), b = mean·(1 − a).
        // Знаковая арифметика (отрицательные поправки) — в двух маленьких цветовых ядрах:
        // встроенные «сложение/вычитание» Core Image складывают и альфу, что портит результат.
        let meanI = boxBlur(lum, radius: r, crop: crop)
        let meanII = boxBlur(multiply(lum, lum), radius: r, crop: crop)
        guard let abKernel = Self.abKernel, let outKernel = Self.outputKernel,
              let ab = abKernel.apply(extent: crop, arguments: [meanI, meanII, settings.epsilon])
        else { return image }
        let meanAB = boxBlur(ab, radius: r, crop: crop)
        let blur1 = boxBlur(lum, radius: 1, crop: crop)
        guard let output = outKernel.apply(extent: crop, arguments: [region, meanAB, blur1, weight, settings.grain])
        else { return image }
        return output.composited(over: image)
    }

    // MARK: - Ядра

    /// (mean, mean²) → (a, b) guided filter в каналах R и G.
    private static let abKernel = CIColorKernel(source: """
        kernel vec4 guidedAB(__sample m, __sample mm, float eps) {
            float v = max(mm.r - m.r * m.r, 0.0);
            float a = v / (v + eps);
            return vec4(a, m.r * (1.0 - a), 0.0, 1.0);
        }
        """)

    /// Итог: яркость после фильтра + часть мелкой текстуры; поправка · маска ко всем каналам.
    private static let outputKernel = CIColorKernel(source: """
        kernel vec4 smoothSkin(__sample src, __sample ab, __sample blur1, __sample w, float grain) {
            float I = dot(src.rgb, vec3(0.299, 0.587, 0.114));
            float q = ab.r * I + ab.g + (I - blur1.r) * grain;
            return vec4(clamp(src.rgb + (q - I) * w.r, 0.0, 1.0), src.a);
        }
        """)

    // MARK: - Маска кожи

    private func mask(face: TrackedFace, imageExtent full: CGRect, crop: CGRect) -> CIImage? {
        let w = Int(crop.width), h = Int(crop.height)
        guard let context = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        func point(_ p: CGPoint) -> CGPoint {
            CGPoint(x: full.minX + p.x * full.width - crop.minX, y: full.minY + (1 - p.y) * full.height - crop.minY)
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
        let a = point(CGPoint(x: box.minX, y: box.minY)), b = point(CGPoint(x: box.maxX, y: box.maxY))
        let faceRect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(b.x - a.x), height: abs(b.y - a.y))

        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: w, height: h))
        // Овал лица: ближе к краю, чем у удаления точек, но край лица и волосы не входят.
        context.setFillColor(gray: 1, alpha: 1)
        context.fillEllipse(in: faceRect.insetBy(dx: faceRect.width * 0.04, dy: faceRect.height * 0.03))

        context.setFillColor(gray: 0, alpha: 1)
        context.setStrokeColor(gray: 0, alpha: 1)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        let cutouts: [(FaceLandmarkRegion.Kind, CGFloat, Bool)] = [
            (.leftEye, 0.075, true), (.rightEye, 0.075, true),
            (.leftEyebrow, 0.06, false), (.rightEyebrow, 0.06, false),
            (.outerLips, 0.03, true), (.nose, 0.03, false),
        ]
        for (kind, width, fill) in cutouts {
            guard let p = path(kind) else { continue }
            if fill { context.addPath(p); context.fillPath() }
            context.addPath(p)
            context.setLineWidth(faceWidth * width)
            context.strokePath()
        }
        if let jaw = path(.faceContour) {
            context.addPath(jaw)
            context.setLineWidth(faceWidth * 0.07)
            context.strokePath()
        }

        guard let cgImage = context.makeImage() else { return nil }
        return CIImage(cgImage: cgImage).transformed(by: CGAffineTransform(translationX: crop.minX, y: crop.minY))
    }

    // MARK: - Помощники Core Image

    private func gray(_ image: CIImage) -> CIImage {
        let v = CIVector(x: 0.299, y: 0.587, z: 0.114, w: 0)
        return image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": v, "inputGVector": v, "inputBVector": v,
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ])
    }

    private func boxBlur(_ image: CIImage, radius: CGFloat, crop: CGRect) -> CIImage {
        image.clampedToExtent()
            .applyingFilter("CIBoxBlur", parameters: [kCIInputRadiusKey: max(1, radius)])
            .cropped(to: crop)
    }

    private func multiply(_ a: CIImage, _ b: CIImage) -> CIImage {
        a.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: b])
    }

    /// a − b, отрицательное обрезается до 0.
    private func subtract(_ a: CIImage, minus b: CIImage) -> CIImage {
        b.applyingFilter("CISubtractBlendMode", parameters: [kCIInputBackgroundImageKey: a])
    }

    private func divide(_ a: CIImage, by b: CIImage, crop: CGRect) -> CIImage {
        b.applyingFilter("CIDivideBlendMode", parameters: [kCIInputBackgroundImageKey: a]).cropped(to: crop)
    }

    private func scale(_ image: CIImage, by k: CGFloat) -> CIImage {
        linear(image, k: k, bias: 0, clamp: false)
    }

    /// k·x + bias по цветовым каналам (альфа = 1), по желанию обрезка в 0…1.
    private func linear(_ image: CIImage, k: CGFloat, bias: CGFloat, clamp: Bool) -> CIImage {
        let out = image.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0),
        ])
        guard clamp else { return out }
        return out.applyingFilter("CIColorClamp", parameters: [
            "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
        ])
    }

    private func invert(_ image: CIImage) -> CIImage {
        linear(image, k: -1, bias: 1, clamp: false)
    }

    private func threshold(_ image: CIImage, at value: CGFloat) -> CIImage {
        linear(image, k: 40, bias: -value * 40, clamp: true)
    }

    private func morphologyMax(_ image: CIImage, radius: CGFloat) -> CIImage {
        let extent = image.extent
        return image.clampedToExtent()
            .applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: max(1, radius)])
            .cropped(to: extent)
    }
}
