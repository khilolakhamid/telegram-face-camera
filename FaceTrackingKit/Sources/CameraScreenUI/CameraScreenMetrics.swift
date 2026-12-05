import CoreGraphics
import SwiftUI

/// Размеры и цвета, снятые по пикселям со скриншота-референса
/// (1179 × 2556 px, @3x, то есть экран 393 × 852 pt — iPhone 15 / 16 Pro).
/// Все величины — в точках (pt).
public enum CameraScreenMetrics {
    /// Размер экрана референса.
    public static let referenceScreen = CGSize(width: 393, height: 852)
    /// Безопасные зоны устройства референса (для SwiftUI Preview).
    public static let referenceSafeArea = EdgeInsets(top: 59, leading: 0, bottom: 34, trailing: 0)

    // Область камеры (на референсе — красная).
    static let cameraCornerRadius: CGFloat = 27
    /// От нижней границы области камеры до верха нижней панели.
    static let cameraToControlsGap: CGFloat = 16.33

    // Иконки сверху. Отступы — от верха области камеры и от правого края экрана до рамки иконки.
    static let gridFrame = CGSize(width: 15.2, height: 19.6)
    static let gridOrigin = CGPoint(x: 187.7, y: 22.0)
    static let portraitFrame = CGSize(width: 15.4, height: 21.6)
    static let portraitOrigin = CGPoint(x: 135.7, y: 20.0)
    static let flashFrame = CGSize(width: 14.0, height: 18.35)
    static let flashOrigin = CGPoint(x: 86.0, y: 21.9)
    static let closeFrame = CGSize(width: 19.5, height: 19.5)
    static let closeOrigin = CGPoint(x: 38.76, y: 21.9)

    // Кнопки ретуши слева в поле камеры: «Удаление точек» и под ней «Сглаживание кожи».
    // Обе кнопки — одна вертикальная группа, выровненная по вертикальному центру области камеры.
    static let blemishCenterX: CGFloat = 24
    /// Расстояние между центрами двух кнопок (29 pt круг + 13 pt зазор).
    static let retouchButtonSpacing: CGFloat = 42
    static let blemishIconFrame: CGFloat = 24 // визуально как верхние иконки (сетка, портрет, вспышка, закрыть)
    /// Активное состояние: белый круг, иконка чёрная (как на присланном примере).
    static let blemishActiveDiameter: CGFloat = 29

    // Экран после съёмки: измерено по присланному скриншоту и видео (@3x), отсчёт от нижней границы камеры.
    static let captionLeading: CGFloat = 8.67
    static let captionTrailing: CGFloat = 41.67          // справа от поля — иконка Instagram
    static let captionHeight: CGFloat = 39.67
    static let captionTopAboveCameraBottom: CGFloat = 49.33
    static let captionTimerCenterFromTrailing: CGFloat = 61.33 // центр иконки «24» от правого края экрана
    static let captionTimerFrame: CGFloat = 21.1
    static let instagramCenterFromTrailing: CGFloat = 21.33
    static let instagramFrame: CGFloat = 29.7
    static let editorRowTopBelowCameraBottom: CGFloat = 7.67
    static let editorRowHeight: CGFloat = 43.67
    static let editorBackLeading: CGFloat = 15.67
    static let editorToolsLeading: CGFloat = 73.67
    static let editorToolsWidth: CGFloat = 205.67
    static let editorNextLeading: CGFloat = 293.33
    static let editorNextWidth: CGFloat = 83
    static let editorFill = Color(white: 34 / 255)
    static let editorNextFill = Color(red: 0, green: 134 / 255, blue: 1)
    /// Центры и размеры иконок инструментов (x от левого края экрана, y — от центра ряда).
    static let editorBackIcon = (x: CGFloat(36.33), size: CGSize(width: 24, height: 24))
    static let editorTools: [(icon: CameraIcon, x: CGFloat, dy: CGFloat, size: CGSize)] = [
        (.editorDraw, 95.67, 0, CGSize(width: 23.8, height: 23.8)),
        (.editorText, 149.6, -0.4, CGSize(width: 28.5, height: 28.5)),
        (.editorSticker, 203.6, -0.27, CGSize(width: 28.5, height: 28.5)),
        (.editorAdjust, 258.3, 0.23, CGSize(width: 26.8, height: 25.75)),
    ]

    // Кнопка спуска: центр — 52.83 pt над нижней границей области камеры.
    static let shutterCenterFromCameraBottom: CGFloat = 52.83
    static let shutterOuterDiameter: CGFloat = 70
    static let shutterInnerDiameter: CGFloat = 60
    static let shutterRing = Color.black.opacity(0.52)

    // Нижняя панель: высота элементов 48 pt, центр — 54.5 pt над низом экрана
    // (на iPhone с «чёлкой» внизу 34 pt безопасной зоны → 34 + 20.5).
    static let controlHeight: CGFloat = 48
    static let controlsCenterAboveSafeBottom: CGFloat = 20.5
    static let thumbnailLeading: CGFloat = 16
    static let pillLeading: CGFloat = 75.33
    static let pillTrailing: CGFloat = 76.0
    static let switchTrailing: CGFloat = 16
    static let pillFill = Color(white: 49 / 255)
    static let pillSelectedFill = Color(white: 24 / 255)
    static let pillSelectedInset: CGFloat = 3
    static let pillSelectedWidth: CGFloat = 87
    static let switchFill = Color(white: 45 / 255)
    static let thumbnailPlaceholder = Color(white: 0.22)
    static let switchIconFrame: CGFloat = 29
    static let modeFont = Font.system(size: 13, weight: .medium)
    static let modeSelected = Color(red: 248 / 255, green: 212 / 255, blue: 71 / 255)
    /// Центры подписей от левого края «пилюли».
    static let liveCenterX: CGFloat = 37.0
    static let videoCenterX: CGFloat = 111.33
}
