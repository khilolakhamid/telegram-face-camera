import AVFoundation
import CameraScreenUI
import CoreImage
import FaceTrackingCore
import SwiftUI
import UIKit

/// Что показывает видеоповерхность.
enum CameraSurfaceContent {
    case none
    case camera(CaptureFrameSource)
    case video(VideoFileFrameSource)
}

/// Запускает фронтальную камеру и отдаёт кадры трекеру.
///
/// Результат трекинга (`result`) — точка интеграции для эффектов: координаты, размер,
/// углы поворота головы и ключевые точки для каждого кадра.
final class CameraController: ObservableObject {
    @Published private(set) var surface: CameraSurfaceContent = .none
    @Published private(set) var result: FaceTrackingResult = .empty
    @Published private(set) var isBlemishRemovalOn = false
    @Published private(set) var isSkinSmoothingOn = false
    /// Выбранный фильтр в ряду у кнопки съёмки: 0 — без фильтра, 1 — «Фильтр 1».
    @Published private(set) var selectedFilter = 0
    /// Сила выбранного фильтра 0…1 (вертикальный ползунок).
    @Published var filterStrength: CGFloat = 1 {
        didSet { stateLock.lock(); strength = filterStrength; stateLock.unlock() }
    }
    /// Съёмка: этап анимации и снятый кадр. Кадр хранится только в памяти, на устройство не сохраняется.
    @Published private(set) var capturePhase: CapturePhase = .camera
    @Published private(set) var capturedImage: UIImage?
    @Published var caption = ""
    /// Окно «Share Story» (по NEXT на экране после съёмки).
    @Published var isShareSheetPresented = false
    /// Список чатов после «Post Story».
    @Published var isChatsPresented = false
    /// Чаты открыты после «Post Story» (кольцо загрузки), а не крестиком с камеры.
    @Published private(set) var chatsAnimatesUpload = true
    /// Опубликованный снимок — только в памяти, для просмотра «My Story».
    @Published private(set) var storyImage: UIImage?

    /// Поверхность для обработанных кадров (видна, только пока включён эффект).
    let effectView = FilteredFrameView()

    private let tracker = FaceTracker()
    private let blemishRemover = BlemishRemover()
    private let skinSmoother = SkinSmoother()
    private let colorLook = ColorLookFilter()
    private var source: FrameSource?

    // Читается на очереди кадров, пишется на главной.
    private let stateLock = NSLock()
    private var latestFace: TrackedFace?
    private var blemishEnabled = false
    private var smoothingEnabled = false
    private var filterIndex = 0
    private var strength: CGFloat = 1
    /// Последний показанный кадр (с эффектами, если они включены) — из него делается снимок.
    private var lastShownFrame: CIImage?
    private let captureContext = CIContext(options: [.workingColorSpace: NSNull()])
    private var captureWork: [DispatchWorkItem] = []

    init() {
        tracker.onResult = { [weak self] result in
            guard let self else { return }
            self.result = result
            self.stateLock.lock()
            self.latestFace = result.primaryFace
            self.stateLock.unlock()
        }
    }

    /// Нажатие на кнопку: включить или выключить удаление несовершенств кожи.
    func toggleBlemishRemoval() {
        isBlemishRemovalOn.toggle()
        stateLock.lock()
        blemishEnabled = isBlemishRemovalOn
        blemishRemover.reset() // накопленная маска начинается заново
        stateLock.unlock()
    }

    /// Вторая кнопка: сглаживание кожи. Включается независимо от удаления точек.
    func toggleSkinSmoothing() {
        isSkinSmoothingOn.toggle()
        stateLock.lock()
        smoothingEnabled = isSkinSmoothingOn
        stateLock.unlock()
    }

    /// Выбор фильтра в ряду у кнопки съёмки (0 — без фильтра).
    func selectFilter(_ index: Int) {
        guard index != selectedFilter else { return }
        selectedFilter = index
        stateLock.lock()
        filterIndex = index
        stateLock.unlock()
    }

    /// Кнопка спуска: снимок последнего показанного кадра и анимация по присланному видео.
    func capture() {
        guard capturePhase == .camera else { return }
        stateLock.lock()
        let frame = lastShownFrame
        stateLock.unlock()
        guard let frame, let cg = captureContext.createCGImage(frame, from: frame.extent) else { return }
        capturedImage = UIImage(cgImage: cg)
        capturePhase = .shooting
        for phase in [CapturePhase.shot, .controlsHidden, .editor] {
            let work = DispatchWorkItem { [weak self] in self?.capturePhase = phase }
            captureWork.append(work)
            DispatchQueue.main.asyncAfter(deadline: .now() + phase.delayAfterShutter, execute: work)
        }
    }

    /// «Post Story»: показываем список чатов, а камеру под ним тихо возвращаем в исходное состояние.
    /// Снимок нигде не сохраняется.
    func postStory() {
        storyImage = capturedImage
        chatsAnimatesUpload = true
        isChatsPresented = true
        discardCapture()
    }

    /// Крестик на живой камере: ничего не снято и не выложено — просто закрыть камеру и открыть чаты.
    /// Если история уже выложена раньше, «My Story» видна сразу, без загрузки; иначе её нет.
    func closeCamera() {
        guard capturePhase == .camera else { return }
        chatsAnimatesUpload = false
        isChatsPresented = true
    }

    /// «Назад» на экране после съёмки: снимок забывается, снова живая камера.
    func discardCapture() {
        captureWork.forEach { $0.cancel() }
        captureWork.removeAll()
        isShareSheetPresented = false
        capturePhase = .camera
        capturedImage = nil
        caption = ""
    }

    func start() {
        guard source == nil else { return }
        UIApplication.shared.isIdleTimerDisabled = true

        #if DEBUG
        // Только для разработки в симуляторе, где нет камеры: путь к локальному видео
        // задаётся переменной окружения FACE_TEST_VIDEO в схеме Xcode. Видео в проект не входит.
        if let path = ProcessInfo.processInfo.environment["FACE_TEST_VIDEO"], !path.isEmpty,
           FileManager.default.fileExists(atPath: path) {
            let video = VideoFileFrameSource(url: URL(fileURLWithPath: path))
            attach(video)
            surface = .video(video)
            return
        }
        #endif

        Task {
            let granted = await CaptureFrameSource.requestAccess()
            await MainActor.run { granted ? self.startFrontCamera() : print("FaceCamera: нет доступа к камере") }
        }
    }

    func stop() {
        source?.stop()
        source = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func startFrontCamera() {
        guard source == nil else { return }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            print("FaceCamera: фронтальная камера не найдена (в симуляторе задайте FACE_TEST_VIDEO)")
            return
        }
        do {
            // Портретная ориентация и зеркальное изображение, как у селфи-камеры.
            let camera = try CaptureFrameSource(device: device, rotationAngle: 90, mirrored: true, preset: .high)
            attach(camera)
            surface = .camera(camera)
        } catch {
            print("FaceCamera: не удалось запустить камеру: \(error)")
        }
    }

    private func attach(_ newSource: FrameSource) {
        newSource.onFrame = { [weak self] frame in self?.handle(frame) }
        source = newSource
        newSource.start()
    }

    /// Очередь кадров источника.
    private func handle(_ frame: VideoFrame) {
        tracker.process(frame)

        stateLock.lock()
        let removeBlemishes = blemishEnabled
        let smooth = smoothingEnabled
        let look = filterIndex > 0 && strength > 0
        let lookStrength = strength
        let face = latestFace
        stateLock.unlock()
        guard removeBlemishes || smooth || look else {
            let plain = CIImage(cvPixelBuffer: frame.pixelBuffer).oriented(frame.orientation)
            stateLock.lock(); lastShownFrame = plain; stateLock.unlock()
            return
        }

        // Лицо берётся из последнего готового результата трекера (отставание — не больше кадра).
        // BlemishRemover хранит маску между кадрами, поэтому вызывается под тем же замком, что и reset().
        // Порядок: сначала убираются отдельные точки, затем сглаживается кожа, затем цветовой фильтр.
        var output = CIImage(cvPixelBuffer: frame.pixelBuffer).oriented(frame.orientation)
        if removeBlemishes {
            stateLock.lock()
            output = blemishRemover.apply(to: output, face: face)
            stateLock.unlock()
        }
        if smooth { output = skinSmoother.apply(to: output, face: face) }
        // Цветовой фильтр — последним, на весь кадр; попадает и в снимок (снимок берётся из lastShownFrame).
        if look { colorLook.intensity = lookStrength; output = colorLook.apply(to: output) }
        stateLock.lock(); lastShownFrame = output; stateLock.unlock()
        effectView.display(output)
    }
}
