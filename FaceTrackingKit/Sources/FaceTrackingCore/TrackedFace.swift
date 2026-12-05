import CoreGraphics
import Foundation

/// Группа ключевых точек лица (контур, глаза, губы и т. д.).
public struct FaceLandmarkRegion: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case faceContour, leftEyebrow, rightEyebrow, leftEye, rightEye
        case nose, noseCrest, medianLine, outerLips, innerLips, leftPupil, rightPupil
    }

    public let kind: Kind
    /// Точки в нормализованных координатах кадра (0...1, начало — левый верхний угол).
    public let points: [CGPoint]
    public let isClosed: Bool

    public init(kind: Kind, points: [CGPoint], isClosed: Bool) {
        self.kind = kind
        self.points = points
        self.isClosed = isClosed
    }
}

/// Одно отслеживаемое лицо.
///
/// Все координаты нормализованы относительно *ровного* кадра (уже с учётом поворота
/// и зеркалирования источника): x и y в диапазоне 0...1, начало — левый верхний угол.
/// Перевод в точки экрана — `AspectFillMapping`.
public struct TrackedFace: Identifiable, Equatable, Sendable {
    /// Стабильный идентификатор: сохраняется, пока лицо отслеживается между кадрами.
    public let id: Int
    public var boundingBox: CGRect
    /// Наклон головы к плечу (радианы).
    public var roll: Double?
    /// Поворот головы влево/вправо (радианы).
    public var yaw: Double?
    /// Наклон головы вверх/вниз (радианы).
    public var pitch: Double?
    public var confidence: Float
    public var landmarks: [FaceLandmarkRegion]
    /// `true`, если в этом кадре Vision лицо не нашёл и показана удержанная позиция.
    public var isPredicted: Bool
    /// Сколько кадров подряд лицо отслеживается.
    public var trackedFrames: Int

    public var center: CGPoint { CGPoint(x: boundingBox.midX, y: boundingBox.midY) }

    public init(
        id: Int, boundingBox: CGRect, roll: Double?, yaw: Double?, pitch: Double?,
        confidence: Float, landmarks: [FaceLandmarkRegion], isPredicted: Bool, trackedFrames: Int
    ) {
        self.id = id
        self.boundingBox = boundingBox
        self.roll = roll
        self.yaw = yaw
        self.pitch = pitch
        self.confidence = confidence
        self.landmarks = landmarks
        self.isPredicted = isPredicted
        self.trackedFrames = trackedFrames
    }
}

/// Результат обработки одного кадра.
public struct FaceTrackingResult: Equatable, Sendable {
    public var faces: [TrackedFace]
    /// Размер ровного кадра в пикселях (после поворота).
    public var imageSize: CGSize
    /// Время кадра в секундах (время видео или камеры).
    public var timestamp: TimeInterval
    /// Сколько заняла обработка кадра в Vision.
    public var processingDuration: TimeInterval

    public init(faces: [TrackedFace], imageSize: CGSize, timestamp: TimeInterval, processingDuration: TimeInterval) {
        self.faces = faces
        self.imageSize = imageSize
        self.timestamp = timestamp
        self.processingDuration = processingDuration
    }

    public static let empty = FaceTrackingResult(faces: [], imageSize: .zero, timestamp: 0, processingDuration: 0)

    /// Основное (самое крупное) лицо.
    public var primaryFace: TrackedFace? {
        faces.max { $0.boundingBox.width * $0.boundingBox.height < $1.boundingBox.width * $1.boundingBox.height }
    }
}
