import SwiftUI

/// Экран камеры, свёрстанный по скриншоту-референсу.
///
/// Экран ничего не знает о том, откуда берётся картинка: вместо красной области
/// референса показывается `surface` (превью камеры или видео), поверх неё — `overlay`
/// (например, `FaceOverlayView`, а в будущем — слой AR-маски).
///
/// Системная строка (время, сеть, Wi-Fi, батарея) — нативная iOS, экран её не рисует
/// и оставляет под неё безопасную зону сверху.
public struct TelegramCameraScreen<Surface: View, Overlay: View>: View {
    private let safeAreaOverride: EdgeInsets?
    private let galleryThumbnail: Image?
    private let isBlemishRemovalOn: Bool
    private let onBlemishRemovalToggle: () -> Void
    private let isSkinSmoothingOn: Bool
    private let onSkinSmoothingToggle: () -> Void
    private let capturePhase: CapturePhase
    private let capturedImage: Image?
    private let caption: Binding<String>
    private let selectedFilter: Int
    private let onSelectFilter: (Int) -> Void
    private let filterStrength: Binding<CGFloat>
    private let onShutter: () -> Void
    private let onEditorBack: () -> Void
    private let isShareSheetPresented: Bool
    private let onEditorNext: () -> Void
    private let onShareClose: () -> Void
    private let onSharePost: () -> Void
    private let isChatsPresented: Bool
    private let onNewStory: () -> Void
    private let onCloseCamera: () -> Void
    private let chatsAnimatesUpload: Bool
    private let storyImage: Image?
    @State private var flashOpacity: Double = 0
    private let surface: Surface
    private let overlay: Overlay

    /// - Parameters:
    ///   - safeAreaOverride: безопасные зоны вручную (например, для SwiftUI Preview).
    ///     `nil` — взять настоящие безопасные зоны устройства.
    ///   - galleryThumbnail: картинка для круглой миниатюры галереи слева внизу.
    ///   - isBlemishRemovalOn: включено ли удаление несовершенств кожи (вид кнопки).
    ///   - onBlemishRemovalToggle: нажатие на кнопку — включить или выключить функцию.
    ///   - isSkinSmoothingOn: включено ли сглаживание кожи (вид второй кнопки).
    ///   - onSkinSmoothingToggle: нажатие на вторую кнопку; функции включаются независимо.
    ///   - capturePhase: этап съёмки (анимация по присланному видео, см. `CapturePhase`).
    ///   - capturedImage: снятый кадр (только в памяти), показывается вместо видео после съёмки.
    ///   - caption: текст поля «Add a caption...» на экране после съёмки.
    ///   - selectedFilter: выбранный фильтр в ряду у кнопки съёмки (0 — без фильтра).
    ///   - onSelectFilter: выбор фильтра прокруткой или нажатием на кружок.
    ///   - filterStrength: сила выбранного фильтра 0…1 (вертикальный ползунок справа, виден только с фильтром).
    ///   - onShutter: нажатие на кнопку спуска.
    ///   - onEditorBack: «назад» на экране после съёмки — вернуться к камере.
    ///   - isShareSheetPresented: открыто ли окно «Share Story» (выезжает снизу по NEXT).
    ///   - onEditorNext / onShareClose / onSharePost: NEXT, крестик окна, «Post Story».
    ///   - isChatsPresented: показан ли список чатов (появляется после «Post Story», под уезжающим окном).
    ///   - onNewStory: кнопка новой истории на экране чатов — снова камера.
    ///   - onCloseCamera: крестик на живой камере (ничего не снято) — закрыть камеру и открыть чаты.
    ///   - chatsAnimatesUpload: чаты открыты после «Post Story» (кольцо загрузки), а не крестиком с камеры.
    ///   - storyImage: опубликованный снимок (только в памяти) — показывается по нажатию на «My Story».
    ///   - surface: видеоповерхность камеры.
    ///   - overlay: слой поверх видео, обрезается по той же форме.
    public init(
        safeAreaOverride: EdgeInsets? = nil,
        galleryThumbnail: Image? = nil,
        isBlemishRemovalOn: Bool = false,
        onBlemishRemovalToggle: @escaping () -> Void = {},
        isSkinSmoothingOn: Bool = false,
        onSkinSmoothingToggle: @escaping () -> Void = {},
        capturePhase: CapturePhase = .camera,
        capturedImage: Image? = nil,
        caption: Binding<String> = .constant(""),
        selectedFilter: Int = 0,
        onSelectFilter: @escaping (Int) -> Void = { _ in },
        filterStrength: Binding<CGFloat> = .constant(1),
        onShutter: @escaping () -> Void = {},
        onEditorBack: @escaping () -> Void = {},
        isShareSheetPresented: Bool = false,
        onEditorNext: @escaping () -> Void = {},
        onShareClose: @escaping () -> Void = {},
        onSharePost: @escaping () -> Void = {},
        isChatsPresented: Bool = false,
        onNewStory: @escaping () -> Void = {},
        onCloseCamera: @escaping () -> Void = {},
        chatsAnimatesUpload: Bool = true,
        storyImage: Image? = nil,
        @ViewBuilder surface: () -> Surface,
        @ViewBuilder overlay: () -> Overlay
    ) {
        self.safeAreaOverride = safeAreaOverride
        self.galleryThumbnail = galleryThumbnail
        self.isBlemishRemovalOn = isBlemishRemovalOn
        self.onBlemishRemovalToggle = onBlemishRemovalToggle
        self.isSkinSmoothingOn = isSkinSmoothingOn
        self.onSkinSmoothingToggle = onSkinSmoothingToggle
        self.capturePhase = capturePhase
        self.capturedImage = capturedImage
        self.caption = caption
        self.selectedFilter = selectedFilter
        self.onSelectFilter = onSelectFilter
        self.filterStrength = filterStrength
        self.onShutter = onShutter
        self.onEditorBack = onEditorBack
        self.isShareSheetPresented = isShareSheetPresented
        self.onEditorNext = onEditorNext
        self.onShareClose = onShareClose
        self.onSharePost = onSharePost
        self.isChatsPresented = isChatsPresented
        self.onNewStory = onNewStory
        self.onCloseCamera = onCloseCamera
        self.chatsAnimatesUpload = chatsAnimatesUpload
        self.storyImage = storyImage
        self.surface = surface()
        self.overlay = overlay()
    }

    public var body: some View {
        if let insets = safeAreaOverride {
            GeometryReader { proxy in
                layout(size: proxy.size, safe: insets)
            }
        } else {
            GeometryReader { safeProxy in
                let insets = safeProxy.safeAreaInsets
                GeometryReader { full in
                    layout(size: full.size, safe: insets)
                }
                .ignoresSafeArea()
            }
        }
    }

    // MARK: - Раскладка

    private typealias M = CameraScreenMetrics

    private func layout(size: CGSize, safe: EdgeInsets) -> some View {
        let width = size.width
        let height = size.height
        let controlsCenterY = height - max(safe.bottom, 14) - M.controlsCenterAboveSafeBottom
        let cameraTop = safe.top
        let cameraBottom = controlsCenterY - M.controlHeight / 2 - M.cameraToControlsGap
        let cameraHeight = max(cameraBottom - cameraTop, 0)

        let scene = ZStack(alignment: .topLeading) {
            Color.black

            // Видеоповерхность камеры вместо красной области референса.
            ZStack {
                Color.black
                surface
                overlay
                // Снятый кадр поверх живого видео, пока идёт съёмка и открыт экран описания.
                if capturePhase > .camera, let capturedImage {
                    capturedImage.resizable().aspectRatio(contentMode: .fill)
                }
                // Затемнение камеры при съёмке: мгновенно чёрное, затем плавно уходит за 230 мс.
                Color.black.opacity(flashOpacity).allowsHitTesting(false)
            }
            .frame(width: width, height: cameraHeight)
            .clipShape(RoundedRectangle(cornerRadius: M.cameraCornerRadius, style: .continuous))
            .position(x: width / 2, y: cameraTop + cameraHeight / 2)

            // Кнопки камеры растворяются с размытием, когда открывается экран описания.
            Group {
                topIcons(width: width, cameraTop: cameraTop)

                // Группа из двух кнопок по вертикальному центру области камеры.
                retouchButton(.blemish, isOn: isBlemishRemovalOn, label: "Удаление несовершенств кожи", action: onBlemishRemovalToggle)
                    .position(x: M.blemishCenterX, y: cameraTop + cameraHeight / 2 - M.retouchButtonSpacing / 2)
                retouchButton(.smooth, isOn: isSkinSmoothingOn, label: "Сглаживание кожи", action: onSkinSmoothingToggle)
                    .position(x: M.blemishCenterX, y: cameraTop + cameraHeight / 2 + M.retouchButtonSpacing / 2)

                // Ползунок силы фильтра: справа, симметрично кнопкам ретуши, по центру области камеры.
                FilterStrengthSlider(value: filterStrength)
                    .position(x: width - M.blemishCenterX, y: cameraTop + cameraHeight / 2)
                    .opacity(selectedFilter > 0 ? 1 : 0)
                    .allowsHitTesting(selectedFilter > 0)
                    .animation(.easeInOut(duration: 0.2), value: selectedFilter > 0)

                bottomControls(width: width, centerY: controlsCenterY)
            }
            .opacity(capturePhase >= .controlsHidden ? 0 : 1)
            .blur(radius: capturePhase >= .controlsHidden ? 8 : 0)
            .allowsHitTesting(capturePhase == .camera)
            .animation(.easeInOut(duration: 0.2), value: capturePhase)

            // Закрыть: на живой камере — закрыть камеру и перейти к чатам; на экране описания — «назад».
            Button(action: { if capturePhase > .camera { onEditorBack() } else { onCloseCamera() } }) {
                CameraIcon.close.image.resizable().aspectRatio(contentMode: .fit)
                    .foregroundColor(.white)
                    .frame(width: M.closeFrame.width, height: M.closeFrame.height)
            }
            .buttonStyle(.plain)
            .position(x: width - M.closeOrigin.x + M.closeFrame.width / 2, y: cameraTop + M.closeOrigin.y + M.closeFrame.height / 2)

            // Кнопка съёмки вместе с рядом фильтров (полоса по ширине экрана, центр — на месте кнопки).
            FilterCarousel(
                filterCount: 1,
                selected: selectedFilter,
                shooting: capturePhase >= .shooting,
                onSelect: onSelectFilter,
                onShutter: { if capturePhase == .camera { onShutter() } }
            )
            .frame(width: width, height: 110)
            .clipped()
            .position(x: width / 2, y: cameraBottom - M.shutterCenterFromCameraBottom)
            .opacity(capturePhase >= .controlsHidden ? 0 : 1)
            .blur(radius: capturePhase >= .controlsHidden ? 8 : 0)
            .animation(.easeInOut(duration: 0.2), value: capturePhase)

            CaptureEditorBar(width: width, cameraBottom: cameraBottom, caption: caption, onBack: onEditorBack, onNext: onEditorNext)
                .frame(width: width, height: height, alignment: .topLeading)
                .opacity(capturePhase == .editor ? 1 : 0)
                .blur(radius: capturePhase == .editor ? 0 : 8)
                .scaleEffect(capturePhase == .editor ? 1 : 0.96, anchor: UnitPoint(x: 0.5, y: 0.92))
                .allowsHitTesting(capturePhase == .editor)
                .animation(.timingCurve(0.2, 0.9, 0.3, 1, duration: 0.22), value: capturePhase)
        }
        .frame(width: width, height: height)
        .onChange(of: capturePhase) { phase in
            guard phase == .shooting else { return }
            var instant = Transaction(); instant.disablesAnimations = true
            withTransaction(instant) { flashOpacity = 1 }
            DispatchQueue.main.async {
                withAnimation(.timingCurve(0.45, 0, 0.55, 1, duration: 0.23)) { flashOpacity = 0 }
            }
        }

        // Окно «Share Story»: выезжает снизу, экран под ним уходит назад (масштаб 0.93 от верха камеры) и темнеет,
        // сверху остаётся видна его полоска — как на присланном скриншоте.
        let sheetTop = safe.top + ShareStorySheet.topOnScreen - 59 // 59 — верх камеры на скриншоте (iPhone 393 × 852)
        return ZStack(alignment: .topLeading) {
            Color.black
            scene
                .clipShape(RoundedRectangle(cornerRadius: isShareSheetPresented ? 38 : 0, style: .continuous))
                .scaleEffect(isShareSheetPresented ? 0.93 : 1, anchor: UnitPoint(x: 0.5, y: cameraTop / max(height, 1)))
            // Список чатов: появляется после «Post Story» под окном, которое уезжает вниз.
            if isChatsPresented {
                ChatsScreen(storyImage: storyImage, showsMyStory: storyImage != nil,
                            animatesUpload: chatsAnimatesUpload, onNewStory: onNewStory)
                    .frame(width: width, height: height)
                    .transition(.opacity.animation(.easeInOut(duration: 0.35)))
            }
            Color.black.opacity(isShareSheetPresented ? 0.7 : 0)
                .padding(.top, max(safe.top - 12, 0))
                .allowsHitTesting(isShareSheetPresented)
                .onTapGesture(perform: onShareClose)
            if isShareSheetPresented {
                ShareStorySheet(onClose: onShareClose, onPost: onSharePost)
                    .frame(width: width, height: height - sheetTop, alignment: .top)
                    .offset(y: sheetTop)
                    .transition(.move(edge: .bottom))
            }
        }
        .frame(width: width, height: height)
        .animation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.5), value: isShareSheetPresented)
        .animation(.easeInOut(duration: 0.35), value: isChatsPresented)
    }

    @ViewBuilder
    private func topIcons(width: CGFloat, cameraTop: CGFloat) -> some View {
        icon(CameraIcon.grid.image, frame: M.gridFrame, origin: M.gridOrigin, width: width, cameraTop: cameraTop)
        icon(CameraIcon.portrait.image, frame: M.portraitFrame, origin: M.portraitOrigin, width: width, cameraTop: cameraTop)
        FlashOffIcon()
            .position(
                x: width - M.flashOrigin.x + M.flashFrame.width / 2,
                y: cameraTop + M.flashOrigin.y + M.flashFrame.height / 2
            )
    }

    private func icon(_ image: Image, frame: CGSize, origin: CGPoint, width: CGFloat, cameraTop: CGFloat) -> some View {
        image
            .resizable()
            .aspectRatio(contentMode: .fit)
            .foregroundColor(.white)
            .frame(width: frame.width, height: frame.height)
            .position(x: width - origin.x + frame.width / 2, y: cameraTop + origin.y + frame.height / 2)
    }

    /// Переключатель ретуши (1.svg — удаление точек, 2.svg — сглаживание кожи).
    /// Активное состояние у обеих кнопок одинаковое: белый круг, иконка чёрная.
    private func retouchButton(_ icon: CameraIcon, isOn: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                // Белый круг активного состояния плавно проявляется и чуть «вырастает» (0.6 → 1).
                Circle()
                    .fill(Color.white)
                    .frame(width: M.blemishActiveDiameter, height: M.blemishActiveDiameter)
                    .scaleEffect(isOn ? 1 : 0.6)
                    .opacity(isOn ? 1 : 0)
                icon.image
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .foregroundColor(isOn ? .black : .white)
                    .frame(width: M.blemishIconFrame, height: M.blemishIconFrame)
            }
            .frame(width: 42, height: 42) // область нажатия не перекрывает соседнюю кнопку
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.25, dampingFraction: 0.82), value: isOn)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder
    private func bottomControls(width: CGFloat, centerY: CGFloat) -> some View {
        let h = M.controlHeight
        let pillWidth = width - M.pillLeading - M.pillTrailing

        // Миниатюра галереи.
        Group {
            if let galleryThumbnail {
                galleryThumbnail.resizable().aspectRatio(contentMode: .fill)
            } else {
                M.thumbnailPlaceholder
            }
        }
        .frame(width: h, height: h)
        .clipShape(Circle())
        .position(x: M.thumbnailLeading + h / 2, y: centerY)

        // Переключатель режимов LIVE / VIDEO / PHOTO.
        modePill(width: pillWidth)
            .frame(width: pillWidth, height: h)
            .position(x: M.pillLeading + pillWidth / 2, y: centerY)

        // Смена камеры: иконка из присланного SVG, повёрнута как на референсе.
        ZStack {
            Circle().fill(M.switchFill)
            Circle().strokeBorder(rim, lineWidth: 0.67)
            CameraIcon.switchCamera.image
                .resizable()
                .aspectRatio(contentMode: .fit)
                .foregroundColor(.white)
                .frame(width: M.switchIconFrame, height: M.switchIconFrame)
                .scaleEffect(x: -1, y: 1)
                .rotationEffect(.degrees(90))
        }
        .frame(width: h, height: h)
        .position(x: width - M.switchTrailing - h / 2, y: centerY)
    }

    private func modePill(width: CGFloat) -> some View {
        let h = M.controlHeight
        let selectedHeight = h - M.pillSelectedInset * 2
        let selectedCenterX = width - M.pillSelectedInset - M.pillSelectedWidth / 2
        return ZStack(alignment: .topLeading) {
            Capsule().fill(M.pillFill)
            Capsule().strokeBorder(rim, lineWidth: 0.67)
            Capsule().fill(M.pillSelectedFill)
                .frame(width: M.pillSelectedWidth, height: selectedHeight)
                .position(x: selectedCenterX, y: h / 2)
            Text(verbatim: "LIVE").font(M.modeFont).foregroundColor(.white)
                .fixedSize()
                .position(x: M.liveCenterX, y: h / 2)
            Text(verbatim: "VIDEO").font(M.modeFont).foregroundColor(.white)
                .fixedSize()
                .position(x: M.videoCenterX, y: h / 2)
            Text(verbatim: "PHOTO").font(M.modeFont).foregroundColor(M.modeSelected)
                .fixedSize()
                .position(x: selectedCenterX, y: h / 2)
        }
    }

    private var rim: LinearGradient {
        LinearGradient(
            colors: [Color.white.opacity(0.28), Color.white.opacity(0.06), Color.white.opacity(0.13)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

public extension TelegramCameraScreen where Overlay == EmptyView {
    init(
        safeAreaOverride: EdgeInsets? = nil,
        galleryThumbnail: Image? = nil,
        isBlemishRemovalOn: Bool = false,
        onBlemishRemovalToggle: @escaping () -> Void = {},
        isSkinSmoothingOn: Bool = false,
        onSkinSmoothingToggle: @escaping () -> Void = {},
        capturePhase: CapturePhase = .camera,
        capturedImage: Image? = nil,
        caption: Binding<String> = .constant(""),
        selectedFilter: Int = 0,
        onSelectFilter: @escaping (Int) -> Void = { _ in },
        filterStrength: Binding<CGFloat> = .constant(1),
        onShutter: @escaping () -> Void = {},
        onEditorBack: @escaping () -> Void = {},
        isShareSheetPresented: Bool = false,
        onEditorNext: @escaping () -> Void = {},
        onShareClose: @escaping () -> Void = {},
        onSharePost: @escaping () -> Void = {},
        isChatsPresented: Bool = false,
        onNewStory: @escaping () -> Void = {},
        onCloseCamera: @escaping () -> Void = {},
        chatsAnimatesUpload: Bool = true,
        storyImage: Image? = nil,
        @ViewBuilder surface: () -> Surface
    ) {
        self.init(
            safeAreaOverride: safeAreaOverride,
            galleryThumbnail: galleryThumbnail,
            isBlemishRemovalOn: isBlemishRemovalOn,
            onBlemishRemovalToggle: onBlemishRemovalToggle,
            isSkinSmoothingOn: isSkinSmoothingOn,
            onSkinSmoothingToggle: onSkinSmoothingToggle,
            capturePhase: capturePhase,
            capturedImage: capturedImage,
            caption: caption,
            selectedFilter: selectedFilter,
            onSelectFilter: onSelectFilter,
            filterStrength: filterStrength,
            onShutter: onShutter,
            onEditorBack: onEditorBack,
            isShareSheetPresented: isShareSheetPresented,
            onEditorNext: onEditorNext,
            onShareClose: onShareClose,
            onSharePost: onSharePost,
            isChatsPresented: isChatsPresented,
            onNewStory: onNewStory,
            onCloseCamera: onCloseCamera,
            chatsAnimatesUpload: chatsAnimatesUpload,
            storyImage: storyImage,
            surface: surface
        ) {
            EmptyView()
        }
    }
}
