import CoreGraphics
import Foundation
import QuartzCore
import Vision

/// Распознавание и отслеживание лиц в потоке кадров на Apple Vision.
///
/// В каждом кадре:
/// 1. `VNDetectFaceRectanglesRequest` находит лица и их положение (roll / yaw / pitch);
/// 2. `VNDetectFaceLandmarksRequest` строит ключевые точки по найденным лицам;
/// 3. лица сопоставляются с предыдущим кадром, чтобы у каждого был стабильный `id`;
/// 4. координаты и углы сглаживаются фильтром One Euro;
/// 5. если Vision на несколько кадров потерял лицо, удерживается последняя позиция.
///
/// Тяжёлая работа идёт на собственной очереди. Если кадр приходит, пока предыдущий
/// ещё обрабатывается, он пропускается, чтобы задержка не копилась.
/// Результат приходит в `onResult` на главной очереди.
public final class FaceTracker: @unchecked Sendable {

    public struct Configuration: Equatable, Sendable {
        /// Строить ключевые точки лица (глаза, брови, нос, губы, контур).
        public var detectsLandmarks = true
        /// Сглаживать координаты и углы.
        public var smoothing = true
        /// Максимум одновременно отслеживаемых лиц.
        public var maximumFaces = 4
        /// Сколько кадров подряд удерживать лицо, которое Vision не нашёл.
        public var holdFrames = 6
        /// Параметры One Euro для координат (в долях кадра).
        public var positionMinCutoff = 1.2
        public var positionBeta = 4.0
        /// Параметры One Euro для углов (в радианах).
        public var angleMinCutoff = 1.0
        public var angleBeta = 0.6

        public init() {}
    }

    /// Вызывается на главной очереди после каждого обработанного кадра.
    public var onResult: ((FaceTrackingResult) -> Void)?

    private let queue = DispatchQueue(label: "FaceTrackingCore.FaceTracker", qos: .userInitiated)
    private let busyLock = NSLock()
    private var isBusy = false

    // Всё ниже используется только на `queue`.
    private var configuration: Configuration
    private var tracks: [Track] = []
    private var nextID = 1
    private var lastTimestamp: TimeInterval?
    private let rectanglesRequest = VNDetectFaceRectanglesRequest()
    private let landmarksRequest = VNDetectFaceLandmarksRequest()

    public init(configuration: Configuration = Configuration()) {
        self.configuration = configuration
        #if targetEnvironment(simulator)
        // В симуляторе нет Neural Engine / GPU для Vision.
        rectanglesRequest.usesCPUOnly = true
        landmarksRequest.usesCPUOnly = true
        #endif
    }

    /// Меняет настройки и сбрасывает текущие треки.
    public func update(configuration: Configuration) {
        queue.async {
            self.configuration = configuration
            self.resetTracks()
        }
    }

    /// Забыть все отслеживаемые лица (например, при смене источника).
    public func reset() {
        queue.async { self.resetTracks() }
    }

    /// Отдать кадр на обработку. Можно вызывать с любой очереди.
    /// - Returns: `false`, если кадр пропущен, потому что предыдущий ещё обрабатывается.
    @discardableResult
    public func process(_ frame: VideoFrame) -> Bool {
        busyLock.lock()
        if isBusy {
            busyLock.unlock()
            return false
        }
        isBusy = true
        busyLock.unlock()

        queue.async { [weak self] in
            guard let self else { return }
            let result = self.analyze(frame)
            self.busyLock.lock()
            self.isBusy = false
            self.busyLock.unlock()
            DispatchQueue.main.async { self.onResult?(result) }
        }
        return true
    }

    // MARK: - Обработка кадра

    private struct Detection {
        var rect: CGRect
        var roll: Double?
        var yaw: Double?
        var pitch: Double?
        var confidence: Float
        var landmarks: [FaceLandmarkRegion]
    }

    private struct Track {
        let id: Int
        var face: TrackedFace
        var missed = 0
        var centerX: OneEuroFilter
        var centerY: OneEuroFilter
        var width: OneEuroFilter
        var height: OneEuroFilter
        var roll: OneEuroFilter
        var yaw: OneEuroFilter
        var pitch: OneEuroFilter
    }

    private func resetTracks() {
        tracks.removeAll()
        lastTimestamp = nil
    }

    private func analyze(_ frame: VideoFrame) -> FaceTrackingResult {
        let started = CACurrentMediaTime()

        // Время пошло назад — видео начало новый круг. Старые треки больше не годятся.
        if let last = lastTimestamp, frame.timestamp + 0.001 < last {
            resetTracks()
        }
        lastTimestamp = frame.timestamp

        let detections = detect(in: frame)
        let faces = updateTracks(with: detections, time: frame.timestamp)

        return FaceTrackingResult(
            faces: faces,
            imageSize: frame.uprightSize,
            timestamp: frame.timestamp,
            processingDuration: CACurrentMediaTime() - started
        )
    }

    private func detect(in frame: VideoFrame) -> [Detection] {
        let handler = VNImageRequestHandler(cvPixelBuffer: frame.pixelBuffer, orientation: frame.orientation, options: [:])
        do {
            try handler.perform([rectanglesRequest])
        } catch {
            return []
        }
        let faces = (rectanglesRequest.results ?? [])
            .sorted { area($0.boundingBox) > area($1.boundingBox) }
            .prefix(configuration.maximumFaces)
        guard !faces.isEmpty else { return [] }

        var landmarkObservations: [VNFaceObservation] = []
        if configuration.detectsLandmarks {
            landmarksRequest.inputFaceObservations = Array(faces)
            if (try? handler.perform([landmarksRequest])) != nil {
                landmarkObservations = landmarksRequest.results ?? []
            }
        }

        return faces.map { face in
            let box = face.boundingBox
            // Результат landmarks-запроса с тем же лицом — ближайший по центру.
            let withLandmarks = landmarkObservations.min {
                distance(center($0.boundingBox), center(box)) < distance(center($1.boundingBox), center(box))
            }
            return Detection(
                rect: Self.topLeft(box),
                roll: face.roll?.doubleValue,
                yaw: face.yaw?.doubleValue,
                pitch: face.pitch?.doubleValue,
                confidence: face.confidence,
                landmarks: withLandmarks.map(Self.regions(of:)) ?? []
            )
        }
    }

    private func updateTracks(with detections: [Detection], time: TimeInterval) -> [TrackedFace] {
        // Жадное сопоставление «старый трек ↔ новое лицо» по пересечению рамок,
        // а при быстром движении — по расстоянию между центрами.
        var pairs: [(track: Int, detection: Int, score: CGFloat)] = []
        for (ti, track) in tracks.enumerated() {
            for (di, detection) in detections.enumerated() {
                let previous = track.face.boundingBox
                let iou = intersectionOverUnion(previous, detection.rect)
                let reach = max(previous.width, previous.height) * 0.75
                let dist = distance(center(previous), center(detection.rect))
                if iou > 0.1 {
                    pairs.append((ti, di, 1 + iou))
                } else if dist < reach {
                    pairs.append((ti, di, 1 - dist / reach))
                }
            }
        }
        pairs.sort { $0.score > $1.score }

        var usedTracks = Set<Int>()
        var usedDetections = Set<Int>()
        for pair in pairs where !usedTracks.contains(pair.track) && !usedDetections.contains(pair.detection) {
            usedTracks.insert(pair.track)
            usedDetections.insert(pair.detection)
            apply(detections[pair.detection], to: &tracks[pair.track], time: time)
        }

        // Потерянные лица удерживаем несколько кадров.
        for index in tracks.indices where !usedTracks.contains(index) {
            tracks[index].missed += 1
            tracks[index].face.isPredicted = true
        }
        tracks.removeAll { $0.missed > configuration.holdFrames }

        // Новые лица.
        for (di, detection) in detections.enumerated() where !usedDetections.contains(di) {
            guard tracks.count < configuration.maximumFaces else { break }
            var track = makeTrack(for: detection)
            apply(detection, to: &track, time: time)
            tracks.append(track)
        }

        return tracks.map(\.face).sorted { $0.id < $1.id }
    }

    private func makeTrack(for detection: Detection) -> Track {
        defer { nextID += 1 }
        let p = { OneEuroFilter(minCutoff: self.configuration.positionMinCutoff, beta: self.configuration.positionBeta) }
        let a = { OneEuroFilter(minCutoff: self.configuration.angleMinCutoff, beta: self.configuration.angleBeta) }
        let face = TrackedFace(
            id: nextID, boundingBox: detection.rect, roll: nil, yaw: nil, pitch: nil,
            confidence: detection.confidence, landmarks: [], isPredicted: false, trackedFrames: 0
        )
        return Track(
            id: nextID, face: face,
            centerX: p(), centerY: p(), width: p(), height: p(),
            roll: a(), yaw: a(), pitch: a()
        )
    }

    private func apply(_ detection: Detection, to track: inout Track, time: TimeInterval) {
        let raw = detection.rect
        var rect = raw
        var roll = detection.roll
        var yaw = detection.yaw
        var pitch = detection.pitch

        if configuration.smoothing {
            let cx = track.centerX.filter(raw.midX, at: time)
            let cy = track.centerY.filter(raw.midY, at: time)
            let w = track.width.filter(raw.width, at: time)
            let h = track.height.filter(raw.height, at: time)
            rect = CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
            roll = roll.map { track.roll.filter($0, at: time) }
            yaw = yaw.map { track.yaw.filter($0, at: time) }
            pitch = pitch.map { track.pitch.filter($0, at: time) }
        }

        // Ключевые точки переносим из «сырой» рамки в сглаженную, чтобы они не дрожали отдельно.
        let landmarks = detection.landmarks.map { region in
            FaceLandmarkRegion(
                kind: region.kind,
                points: region.points.map { point in
                    CGPoint(
                        x: rect.minX + (point.x - raw.minX) / max(raw.width, .ulpOfOne) * rect.width,
                        y: rect.minY + (point.y - raw.minY) / max(raw.height, .ulpOfOne) * rect.height
                    )
                },
                isClosed: region.isClosed
            )
        }

        track.missed = 0
        track.face = TrackedFace(
            id: track.id,
            boundingBox: rect,
            roll: roll,
            yaw: yaw,
            pitch: pitch,
            confidence: detection.confidence,
            landmarks: landmarks,
            isPredicted: false,
            trackedFrames: track.face.trackedFrames + 1
        )
    }

    // MARK: - Перевод координат Vision

    /// Vision отдаёт нормализованные координаты с началом в левом нижнем углу.
    private static func topLeft(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.maxY, width: rect.width, height: rect.height)
    }

    private static func regions(of observation: VNFaceObservation) -> [FaceLandmarkRegion] {
        guard let landmarks = observation.landmarks else { return [] }
        let box = observation.boundingBox
        let all: [(FaceLandmarkRegion.Kind, VNFaceLandmarkRegion2D?, Bool)] = [
            (.faceContour, landmarks.faceContour, false),
            (.leftEyebrow, landmarks.leftEyebrow, false),
            (.rightEyebrow, landmarks.rightEyebrow, false),
            (.leftEye, landmarks.leftEye, true),
            (.rightEye, landmarks.rightEye, true),
            (.nose, landmarks.nose, true),
            (.noseCrest, landmarks.noseCrest, false),
            (.medianLine, landmarks.medianLine, false),
            (.outerLips, landmarks.outerLips, true),
            (.innerLips, landmarks.innerLips, true),
            (.leftPupil, landmarks.leftPupil, false),
            (.rightPupil, landmarks.rightPupil, false),
        ]
        return all.compactMap { kind, region, closed in
            guard let region, region.pointCount > 0 else { return nil }
            let points = region.normalizedPoints.map { p in
                CGPoint(
                    x: box.minX + CGFloat(p.x) * box.width,
                    y: 1 - (box.minY + CGFloat(p.y) * box.height)
                )
            }
            return FaceLandmarkRegion(kind: kind, points: points, isClosed: closed)
        }
    }
}

// MARK: - Геометрия

private func area(_ r: CGRect) -> CGFloat { r.width * r.height }
private func center(_ r: CGRect) -> CGPoint { CGPoint(x: r.midX, y: r.midY) }
private func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }

func intersectionOverUnion(_ a: CGRect, _ b: CGRect) -> CGFloat {
    let i = a.intersection(b)
    guard !i.isNull, !i.isEmpty else { return 0 }
    let inter = i.width * i.height
    return inter / (a.width * a.height + b.width * b.height - inter)
}
