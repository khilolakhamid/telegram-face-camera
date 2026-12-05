import SwiftUI

/// Этапы съёмки, по присланному видео (время — от нажатия на кнопку спуска).
public enum CapturePhase: Int, Comparable, Sendable {
    /// Обычная камера.
    case camera
    /// 0 мс: камера мгновенно темнеет, кнопка сжимается в серую точку (133 мс), затемнение уходит (230 мс).
    case shooting
    /// ~140 мс: кнопки спуска уже нет, показан снятый кадр.
    case shot
    /// ~550 мс: нижние кнопки камеры растворяются с размытием (200 мс).
    case controlsHidden
    /// ~800 мс: появляется экран с описанием (220 мс).
    case editor

    public static func < (a: CapturePhase, b: CapturePhase) -> Bool { a.rawValue < b.rawValue }

    /// Через сколько секунд после нажатия наступает этап.
    public var delayAfterShutter: TimeInterval {
        switch self {
        case .camera, .shooting: return 0
        case .shot: return 0.14
        case .controlsHidden: return 0.55
        case .editor: return 0.80
        }
    }
}

/// Нижняя часть экрана после съёмки (по присланному скриншоту): поле «Add a caption...»
/// с иконкой «24», Instagram справа, ниже — «назад», группа инструментов и синяя кнопка NEXT.
struct CaptureEditorBar: View {
    let width: CGFloat
    let cameraBottom: CGFloat
    @Binding var caption: String
    let onBack: () -> Void
    let onNext: () -> Void

    private typealias M = CameraScreenMetrics

    var body: some View {
        let captionWidth = width - M.captionLeading - M.captionTrailing
        let captionCenterY = cameraBottom - M.captionTopAboveCameraBottom + M.captionHeight / 2
        let rowCenterY = cameraBottom + M.editorRowTopBelowCameraBottom + M.editorRowHeight / 2
        let h = M.editorRowHeight

        ZStack(alignment: .topLeading) {
            // Поле описания: стеклянная подложка поверх снимка.
            ZStack {
                Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                Capsule().fill(Color(white: 34 / 255).opacity(0.34))
                Capsule().strokeBorder(rim, lineWidth: 0.67)
                TextField("", text: $caption, prompt: Text("Add a caption...").foregroundColor(Color.white.opacity(0.42)))
                    .font(.system(size: 17))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            .frame(width: captionWidth, height: M.captionHeight)
            .position(x: M.captionLeading + captionWidth / 2, y: captionCenterY)

            glyph(.editorTimer, size: CGSize(width: M.captionTimerFrame, height: M.captionTimerFrame))
                .position(x: width - M.captionTimerCenterFromTrailing, y: captionCenterY)
            glyph(.editorInstagram, size: CGSize(width: M.instagramFrame, height: M.instagramFrame))
                .position(x: width - M.instagramCenterFromTrailing, y: captionCenterY - 1)

            // Назад.
            Button(action: onBack) {
                ZStack {
                    Circle().fill(M.editorFill)
                    Circle().strokeBorder(rim, lineWidth: 0.67)
                    glyph(.editorBack, size: M.editorBackIcon.size)
                        .offset(x: M.editorBackIcon.x - (M.editorBackLeading + h / 2))
                }
            }
            .buttonStyle(.plain)
            .frame(width: h, height: h)
            .position(x: M.editorBackLeading + h / 2, y: rowCenterY)
            .accessibilityLabel("Назад")

            // Инструменты: рисование, текст, стикер, настройки (пока без действий).
            ZStack {
                Capsule().fill(M.editorFill)
                Capsule().strokeBorder(rim, lineWidth: 0.67)
            }
            .frame(width: M.editorToolsWidth, height: h)
            .position(x: M.editorToolsLeading + M.editorToolsWidth / 2, y: rowCenterY)
            ForEach(M.editorTools, id: \.icon) { tool in
                glyph(tool.icon, size: tool.size)
                    .position(x: tool.x, y: rowCenterY + tool.dy)
            }

            // NEXT.
            Button(action: onNext) {
                // По скриншоту: слово шириной 40 pt (заглавные 11.3 pt) с x = 14 pt, шеврон 17.6 pt с центром x = 65.8 pt.
                // Шрифт — скруглённый SF (SF Compact Rounded в оригинале; на iOS системный — SF Pro Rounded).
                ZStack(alignment: .topLeading) {
                    Capsule().fill(M.editorNextFill)
                    Text("NEXT").font(.system(size: 16, weight: .semibold, design: .rounded)).kerning(0.1)
                        .frame(width: 40, height: h)
                        .offset(x: 14)
                    CameraIcon.editorBack.image.resizable().aspectRatio(contentMode: .fit)
                        .frame(width: 17.6, height: 17.6)
                        .scaleEffect(x: -1, y: 1)
                        .offset(x: 57.04, y: 13.2)
                }
                .foregroundColor(.white)
                .frame(width: M.editorNextWidth, height: h)
            }
            .buttonStyle(.plain)
            .position(x: M.editorNextLeading + M.editorNextWidth / 2, y: rowCenterY)
        }
        .frame(width: width, alignment: .topLeading)
    }

    private func glyph(_ icon: CameraIcon, size: CGSize) -> some View {
        icon.image.resizable().aspectRatio(contentMode: .fit)
            .foregroundColor(.white)
            .frame(width: size.width, height: size.height)
    }

    private var rim: LinearGradient {
        LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.06), Color.white.opacity(0.1)],
                       startPoint: .top, endPoint: .bottom)
    }
}
