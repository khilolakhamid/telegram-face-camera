import SwiftUI

/// Вертикальный ползунок силы фильтра справа по центру камеры (по видео-референсу IMG_4771, повёрнут вертикально).
///
/// Размеры из видео (@3x → pt): полоса 6 pt; бегунок в покое — белая капсула 24×37 pt;
/// при касании он «надувается» в стеклянный пузырь 36×58 pt (пружина с небольшим перелётом ≈0.26 с),
/// сквозь пузырь видна та же полоса, увеличенная в 1.5 раза (линза). Заполнение жёлтое (#FECD00),
/// конец жёлтой полосы — в середине бегунка. Снизу 0, сверху 100%. Без подписей и цифр.
/// Пустая часть полосы — полупрозрачная тёмная с мягким белым светом (Soft Light) и тонкой светлой обводкой,
/// чтобы была видна на любом фоне.
struct FilterStrengthSlider: View {
    @Binding var value: CGFloat   // 0…1

    static let trackLength: CGFloat = 220
    static let trackWidth: CGFloat = 6
    static let restSize = CGSize(width: 24, height: 37)
    static let glassSize = CGSize(width: 36, height: 58)
    static let lens: CGFloat = 1.5
    static let yellow = Color(red: 254 / 255, green: 205 / 255, blue: 0)

    @State private var pressed = false
    @State private var grab: (y0: CGFloat, v0: CGFloat)?

    private var half: CGFloat { Self.restSize.height / 2 }
    private var travel: CGFloat { Self.trackLength - 2 * half }

    /// Центр бегунка от верха полосы.
    private func thumbY(_ v: CGFloat) -> CGFloat { Self.trackLength - half - v * travel }

    var body: some View {
        let y = thumbY(value)
        let fill = Self.trackLength - y
        let size = pressed ? Self.glassSize : Self.restSize
        ZStack(alignment: .top) {
            track(fill: fill)
            // Бегунок.
            ZStack {
                Capsule().fill(pressed ? Color(white: 0.78) : .white)
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                    .opacity(pressed ? 0 : 1)
                    .blur(radius: pressed ? 3 : 0)
                    .animation(.easeOut(duration: 0.14), value: pressed)
                glass(fill: fill, y: y, size: size)
                    .opacity(pressed ? 1 : 0)
                    .animation(.easeOut(duration: 0.12), value: pressed)
            }
            .frame(width: size.width, height: size.height)
            .animation(.spring(response: 0.26, dampingFraction: 0.62), value: pressed)
            .position(x: 22, y: y)
        }
        .frame(width: 44, height: Self.trackLength)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    if grab == nil {
                        pressed = true
                        let start = g.startLocation.y
                        // Касание мимо бегунка — переносим его туда.
                        if abs(start - y) > 24 { value = clamp((Self.trackLength - half - start) / travel) }
                        grab = (start, value)
                    }
                    if let grab { value = clamp(grab.v0 - (g.location.y - grab.y0) / travel) }
                }
                .onEnded { _ in grab = nil; pressed = false }
        )
        .accessibilityElement()
        .accessibilityLabel("Сила фильтра")
        .accessibilityValue("\(Int((value * 100).rounded())) %")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: value = clamp(value + 0.05)
            case .decrement: value = clamp(value - 0.05)
            @unknown default: break
            }
        }
    }

    private func clamp(_ v: CGFloat) -> CGFloat { min(1, max(0, v)) }

    /// Полоса: пустая часть видна на любом фоне, снизу — жёлтое заполнение.
    private func track(fill: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            Capsule().fill(Color.black.opacity(0.24))
            Capsule().fill(Color.white.opacity(0.5)).blendMode(.softLight)
            Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
            Capsule().fill(Self.yellow).frame(height: max(0, fill))
        }
        .frame(width: Self.trackWidth, height: Self.trackLength)
        .compositingGroup()
    }

    /// Стеклянный пузырь: прозрачный, с бликами по краю и увеличенной полосой внутри.
    private func glass(fill: CGFloat, y: CGFloat, size: CGSize) -> some View {
        ZStack {
            Capsule().fill(Color.white.opacity(0.07))
            // Линза: та же полоса ×1.5 вокруг центра бегунка.
            ZStack(alignment: .bottom) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule().fill(Self.yellow).frame(height: max(0, fill))
            }
            .frame(width: Self.trackWidth, height: Self.trackLength)
            .offset(y: Self.trackLength / 2 - y)
            .scaleEffect(Self.lens, anchor: .center)
            .frame(width: size.width, height: size.height)
            .clipShape(Capsule())
            Capsule().strokeBorder(
                LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.12), .white.opacity(0.32)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                lineWidth: 0.8)
            Capsule().stroke(Color.black.opacity(0.22), lineWidth: 6).blur(radius: 4).clipShape(Capsule())
        }
        .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
    }
}
