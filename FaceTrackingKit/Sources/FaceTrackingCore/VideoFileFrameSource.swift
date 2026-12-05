import AVFoundation
import Foundation
import ImageIO
import QuartzCore

/// Зацикленное воспроизведение видеофайла и выдача его кадров для анализа.
///
/// Видео показывается через `player` (например, в `AVPlayerLayer`), а кадры для
/// Vision снимаются тем же плеером через `AVPlayerItemVideoOutput`, поэтому
/// картинка и координаты лица всегда соответствуют друг другу.
/// Звук выключен. Файл только читается — ничего не записывается.
public final class VideoFileFrameSource: NSObject, FrameSource, @unchecked Sendable {

    public let url: URL
    public let player: AVPlayer
    public var onFrame: ((VideoFrame) -> Void)?

    private let item: AVPlayerItem
    private let output: AVPlayerItemVideoOutput
    private let pollQueue = DispatchQueue(label: "FaceTrackingCore.VideoFile.poll", qos: .userInitiated)
    private var timer: DispatchSourceTimer?
    private var endObserver: NSObjectProtocol?
    private var orientation: CGImagePropertyOrientation = .up

    public init(url: URL) {
        self.url = url
        item = AVPlayerItem(url: url)
        output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        item.add(output)
        player = AVPlayer(playerItem: item)
        player.isMuted = true
        player.actionAtItemEnd = .none
        super.init()

        // Зацикливание: в конце возвращаемся к началу и продолжаем.
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main
        ) { [weak self] _ in
            self?.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            self?.player.play()
        }

        // Учесть поворот из метаданных (видео с iPhone часто хранится «лёжа»).
        Task { [weak self] in
            guard let self,
                  let track = try? await AVURLAsset(url: url).loadTracks(withMediaType: .video).first,
                  let transform = try? await track.load(.preferredTransform)
            else { return }
            let orientation = Self.orientation(for: transform)
            self.pollQueue.async { self.orientation = orientation }
        }
    }

    deinit {
        timer?.cancel()
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
    }

    public func start() {
        player.play()
        guard timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: pollQueue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(8), leeway: .milliseconds(2))
        timer.setEventHandler { [weak self] in self?.poll() }
        timer.resume()
        self.timer = timer
    }

    public func stop() {
        player.pause()
        timer?.cancel()
        timer = nil
    }

    private func poll() {
        let time = output.itemTime(forHostTime: CACurrentMediaTime())
        guard output.hasNewPixelBuffer(forItemTime: time),
              let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil)
        else { return }
        onFrame?(VideoFrame(pixelBuffer: buffer, orientation: orientation, timestamp: time.seconds))
    }

    private static func orientation(for t: CGAffineTransform) -> CGImagePropertyOrientation {
        let degrees = Int((atan2(t.b, t.a) * 180 / .pi).rounded())
        switch degrees {
        case 90: return .right
        case -90: return .left
        case 180, -180: return .down
        default: return .up
        }
    }
}
