import SwiftUI

/// Ряд фильтров у кнопки съёмки (по скриншотам-референсам).
///
/// - Без фильтра (индекс 0) в центре стоит обычная кнопка съёмки, справа — кружки фильтров (44 pt).
/// - Выбранный фильтр встаёт в кнопку: тонкое белое кольцо, внутри кружок фильтра 60 pt;
///   слева появляется полупрозрачная кнопка «без фильтра» с иконкой ban.svg.
/// - Обычная горизонтальная прокрутка пальцем с доводкой до ближайшего кружка; нажатие на кружок выбирает его,
///   нажатие на центр — снимок. Шаг между центрами 85.5 pt.
/// Пока фильтр один, вместо превью — цветной кружок (заменим позже).
struct FilterCarousel: View {
    let filterCount: Int            // число фильтров, без «без фильтра»
    let selected: Int
    let shooting: Bool
    let onSelect: (Int) -> Void
    let onShutter: () -> Void

    @State private var position: CGFloat = 0     // непрерывный индекс в центре
    @State private var dragStart: CGFloat?

    private typealias M = CameraScreenMetrics
    static let step: CGFloat = 85.5
    static let itemDiameter: CGFloat = 44
    static let whiteRing: CGFloat = 3.4

    private var count: Int { filterCount + 1 }

    var body: some View {
        GeometryReader { proxy in
            let cx = proxy.size.width / 2, cy = proxy.size.height / 2
            let filterNear = (1..<count).map { 1 - min(1, abs(CGFloat($0) - position)) }.max() ?? 0
            ZStack {
                shutterRing(filterNear: filterNear)
                    .position(x: cx, y: cy)
                ForEach(0..<count, id: \.self) { i in
                    item(i)
                        .scaleEffect(scale(for: i))
                        .animation(.timingCurve(0.4, 0, 1, 1, duration: 0.133), value: shooting)
                        .opacity(i == 0 ? min(1, abs(CGFloat(i) - position)) : 1)
                        .position(x: cx + (CGFloat(i) - position) * Self.step, y: cy)
                }
            }
            .contentShape(Rectangle())
            .gesture(drag(centerX: cx))
            .onAppear { position = CGFloat(selected) }
            .onChange(of: selected) { value in
                withAnimation(.easeOut(duration: 0.28)) { position = CGFloat(value) }
            }
        }
        .allowsHitTesting(!shooting)
    }

    /// 44 pt по краям, 60 pt в центре (внутри кольца кнопки).
    private func scale(for i: Int) -> CGFloat {
        let d = min(1, abs(CGFloat(i) - position)), big = M.shutterInnerDiameter / Self.itemDiameter
        let k = big - (big - 1) * d
        return i == selected && shooting ? 0.001 : k
    }

    @ViewBuilder
    private func item(_ i: Int) -> some View {
        if i == 0 {
            ZStack {
                Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark)
                Circle().fill(Color.black.opacity(0.12))
                CameraIcon.filterNone.image.resizable().aspectRatio(contentMode: .fit)
                    .foregroundColor(.white)
                    .frame(width: 28, height: 28)
            }
            .frame(width: Self.itemDiameter, height: Self.itemDiameter)
            .accessibilityLabel("Без фильтра")
        } else {
            // Временный цветной кружок вместо превью фильтра.
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.976, green: 0.706, blue: 0.643),
                                              Color(red: 0.894, green: 0.435, blue: 0.525),
                                              Color(red: 0.643, green: 0.227, blue: 0.431)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: Self.itemDiameter, height: Self.itemDiameter)
                .accessibilityLabel("Фильтр \(i)")
        }
    }

    /// Кнопка съёмки без изменений; когда в центре фильтр, её белый круг уступает место кружку фильтра,
    /// а поверх тёмного кольца появляется тонкое белое.
    private func shutterRing(filterNear: CGFloat) -> some View {
        ZStack {
            Circle().fill(M.shutterRing)
                .frame(width: M.shutterOuterDiameter, height: M.shutterOuterDiameter)
                .opacity(shooting ? 0 : 1)
                .animation(.linear(duration: 0.06), value: shooting)
            Circle().strokeBorder(Color.white, lineWidth: Self.whiteRing)
                .frame(width: M.shutterOuterDiameter, height: M.shutterOuterDiameter)
                .opacity(shooting ? 0 : filterNear)
            Circle().fill(shooting ? Color(white: 0.6) : Color.white)
                .frame(width: M.shutterInnerDiameter, height: M.shutterInnerDiameter)
                .opacity(1 - filterNear)
                .scaleEffect(shooting ? 0.001 : 1)
                .animation(.timingCurve(0.4, 0, 1, 1, duration: 0.133), value: shooting)
        }
        .accessibilityElement()
        .accessibilityLabel("Сделать снимок")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onShutter() }
    }

    private func drag(centerX: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                if dragStart == nil { dragStart = position }
                guard abs(g.translation.width) > 4, let start = dragStart else { return }
                var p = start - g.translation.width / Self.step
                let last = CGFloat(count - 1)
                if p < 0 { p *= 0.35 } else if p > last { p = last + (p - last) * 0.35 }
                position = p
            }
            .onEnded { g in
                defer { dragStart = nil }
                if abs(g.translation.width) <= 4 {
                    // Нажатие: по центру — снимок, по кружку — выбрать его.
                    let dx = g.location.x - centerX
                    if abs(dx) < M.shutterOuterDiameter / 2 { onShutter(); return }
                    let i = Int((position + dx / Self.step).rounded())
                    if (0..<count).contains(i) { pick(i) }
                    return
                }
                let flick = max(-1, min(1, -g.predictedEndTranslation.width / Self.step * 0.25 + g.translation.width / Self.step * 0.25))
                pick(Int((position + flick).rounded()))
            }
    }

    private func pick(_ i: Int) {
        let i = max(0, min(count - 1, i))
        withAnimation(.easeOut(duration: 0.28)) { position = CGFloat(i) }
        if i != selected { onSelect(i) }
    }
}
