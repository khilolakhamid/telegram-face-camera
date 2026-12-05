import Lottie
import SwiftUI

/// Список чатов, который появляется после «Post Story» (окно Share Story уезжает вниз, под ним — этот экран).
/// Свёрстан по присланному скриншоту IMG_4764 (393 × 852 pt, светлая тема). Иконки — присланные SVG,
/// стикеры у имён и в сообщениях — присланные анимированные стикеры (.tgs → Lottie JSON), фото аватара — присланное.
/// Координаты — точки скриншота: верхняя часть привязана к верху экрана, панель вкладок — к низу,
/// элементы у правого края — к правому краю.
public struct ChatsScreen: View {
    let storyImage: Image?
    let onNewStory: () -> Void
    let showsMyStory: Bool
    @State private var uploadStart: Date
    @State private var isViewingStory = false

    /// - Parameters:
    ///   - storyImage: опубликованный снимок (только в памяти) для просмотра своей истории.
    ///   - showsMyStory: показывать ли «My Story» над поиском. Без неё поиск и чаты стоят на исходных местах
    ///     (как на скриншоте IMG_4764) — так экран открывается крестиком с камеры, пока история не выложена.
    ///   - animatesUpload: `true` — кольцо загрузки (сразу после «Post Story»); `false` — история уже выложена,
    ///     сразу полное кольцо и подпись «My Story».
    ///   - onNewStory: кнопка новой истории — снова камера.
    public init(storyImage: Image? = nil, showsMyStory: Bool = true, animatesUpload: Bool = true, onNewStory: @escaping () -> Void = {}) {
        self.storyImage = storyImage
        self.showsMyStory = showsMyStory
        self.onNewStory = onNewStory
        _uploadStart = State(initialValue: animatesUpload ? Date() : .distantPast)
    }

    private static let blue = Color(red: 59 / 255, green: 134 / 255, blue: 247 / 255)
    private static let gray = Color(red: 142 / 255, green: 142 / 255, blue: 146 / 255)
    private static let separator = Color(red: 200 / 255, green: 199 / 255, blue: 203 / 255)
    private static let designWidth: CGFloat = 393
    private static let designHeight: CGFloat = 852

    public var body: some View {
        GeometryReader { proxy in
            let safeTop = proxy.safeAreaInsets.top
            let size = CGSize(width: proxy.size.width, height: proxy.size.height + safeTop + proxy.safeAreaInsets.bottom)
            ZStack(alignment: .topLeading) {
                content(size: size, dy: safeTop > 0 ? safeTop - 59 : 0)
                    .frame(width: size.width, height: size.height, alignment: .topLeading)
                // Просмотр своей истории: раскрывается из аватара «My Story».
                if isViewingStory {
                    StoryViewer(image: storyImage, dy: safeTop > 0 ? safeTop - 59 : 0) {
                        withAnimation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.32)) { isViewingStory = false }
                    }
                    .frame(width: size.width, height: size.height)
                    .transition(.scale(scale: 0.18, anchor: UnitPoint(x: 0.5, y: (148.67 + (safeTop > 0 ? safeTop - 59 : 0)) / max(size.height, 1)))
                        .combined(with: .opacity))
                }
            }
            .offset(y: -safeTop)
        }
        .background(Color.white.ignoresSafeArea())
        .onAppear {
            uploadStart = Date()
        }
    }

    // MARK: - Вёрстка

    private func content(size: CGSize, dy: CGFloat) -> some View {
        let right = size.width - Self.designWidth          // сдвиг для элементов у правого края
        let center = right / 2                             // сдвиг для элементов по центру
        let tabDY = size.height - Self.designHeight        // панель вкладок — от низа экрана
        let ly = dy + (showsMyStory ? 93 : 0)             // поиск и чаты — ниже «моей истории», если она есть
        return ZStack(alignment: .topLeading) {
            Color.white

            // Шапка: Edit, заголовок, новая история, новое сообщение.
            glassCapsule(width: 55.33).overlay(Text("Edit").font(.system(size: 17)).kerning(-0.43).foregroundColor(.black))
                .place(x: 15.67, y: 63.67 + dy)
            text("Chats", size: 17, weight: .semibold).centered(x: 200.33 + center, baseline: 92.33 + dy)
            Button(action: onNewStory) { glassCapsule(width: 44.33) }
                .buttonStyle(.plain)
                .accessibilityLabel("Новая история")
                .place(x: 276.67 + right, y: 63.67 + dy)
            icon(.chatsStory, color: Color(white: 0.1), size: 31.66).allowsHitTesting(false)
                .place(x: 283.17 + right, y: 70.39 + dy)
            Circle().fill(Color(red: 59 / 255, green: 134 / 255, blue: 246 / 255))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.67))
                .shadow(color: Color(red: 59 / 255, green: 134 / 255, blue: 246 / 255).opacity(0.18), radius: 9, y: 6)
                .frame(width: 44.67, height: 44.67)
                .place(x: 332.67 + right, y: 63.67 + dy)
            icon(.chatsCompose, color: .white, size: 31.66).place(x: 339 + right, y: 70 + dy)

            // Моя история над поиском: аватар, кольцо-загрузка и подпись («Uploading…», потом «My Story»).
            if showsMyStory {
                MyStoryUpload(start: uploadStart)
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.32)) { isViewingStory = true } }
                    .place(x: 165.83 + center, y: 118 + dy)
            }

            // Поиск.
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(white: 239 / 255))
                .frame(width: 361 + right, height: 44).place(x: 16, y: 118 + ly)
            SearchGlyph().stroke(Self.gray, style: StrokeStyle(lineWidth: 1.65, lineCap: .round))
                .frame(width: 16, height: 16).place(x: 159.33 + center, y: 132.33 + ly)
            text("Search", size: 17, color: Self.gray).leading(x: 183.3 + center, baseline: 146.33 + ly)

            // Чат 1: Alexandra.
            Circle().fill(LinearGradient(colors: [Color(red: 247 / 255, green: 205 / 255, blue: 121 / 255),
                                                  Color(red: 243 / 255, green: 174 / 255, blue: 106 / 255)],
                                         startPoint: .top, endPoint: .bottom))
                .overlay(Text("A").font(.system(size: 27, weight: .semibold, design: .rounded)).foregroundColor(.white))
                .frame(width: 60, height: 60).place(x: 16, y: 183 + ly)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                text("Alexandra", size: 17, weight: .semibold)
                Sticker(name: "sticker_cat", size: 19, topFromBaseline: 16.37)
            }
            .leading(x: 86.2, baseline: 198.67 + ly)
            text("9:41", size: 15, color: Self.gray).trailing(x: 376.3 + right, baseline: 198.33 + ly)
            HStack(alignment: .firstTextBaseline, spacing: 2.5) {
                text("Hey, what’s up?", size: 15, color: Self.gray)
                Sticker(name: "sticker_paw", size: 21, topFromBaseline: 14.5)
            }
            .leading(x: 86.2, baseline: 218 + ly)
            Circle().fill(Self.blue)
                .overlay(Text("1").font(.system(size: 14, weight: .medium)).foregroundColor(.white))
                .frame(width: 20, height: 20).place(x: 357 + right, y: 214 + ly)
            Self.separator.frame(width: 291 + right, height: 0.33).place(x: 86, y: 250.67 + ly)

            // Чат 2: Pavel Durov.
            Image("chats_avatar_pavel", bundle: .module).resizable().interpolation(.high)
                .frame(width: 60, height: 60).clipShape(Circle())
                .scaleEffect(0.94).offset(x: -0.4, y: 0.68)
                .place(x: 16, y: 258.67 + ly)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                text("Pavel Durov", size: 17, weight: .semibold)
                Sticker(name: "sticker_sparkler", size: 26, topFromBaseline: 20.97).padding(.leading, -0.6)
                icon(.chatsVerified, color: Self.blue, size: 19.5)
                    .alignmentGuide(.firstTextBaseline) { _ in 19.3 }
                    .padding(.leading, -1.8)
            }
            .leading(x: 86.2, baseline: 277.67 + ly)
            text("Wed", size: 15, color: Self.gray).trailing(x: 375.4 + right, baseline: 274 + ly)
            text("Speed gains across Telegram apps in the", size: 15, color: Self.gray)
                .leading(x: 86.2, baseline: 296.4 + ly)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                text("last 7 weeks: ", size: 15, color: Self.gray)
                Sticker(name: "sticker_balloon", size: 20, topFromBaseline: 16.8).padding(.leading, 1.2)
                text(" Chat updates — 5× faster loading, smoother scrolling", size: 15, color: Self.gray)
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(width: 290.8 + right, alignment: .leading)
            .leading(x: 86.2, baseline: 314 + ly)
            Self.separator.frame(width: size.width, height: 0.33).place(x: 0, y: 326.67 + ly)

            tabBar(width: size.width).place(x: 0, y: 769 + tabDY)
        }
    }

    /// Нижняя панель вкладок: «стеклянная» капсула, выбранная вкладка Chats на светло-серой подложке.
    private func tabBar(width: CGFloat) -> some View {
        let dx = (width - Self.designWidth) / 2
        return ZStack(alignment: .topLeading) {
            Capsule().fill(LinearGradient(stops: [.init(color: .white, location: 0), .init(color: Color(white: 249 / 255), location: 0.2),
                                                  .init(color: Color(white: 251 / 255), location: 0.85), .init(color: Color(white: 254 / 255), location: 1)],
                                          startPoint: .top, endPoint: .bottom))
                .overlay(Capsule().strokeBorder(Color.black.opacity(0.11), lineWidth: 0.67))
                .shadow(color: .black.opacity(0.05), radius: 12, y: 8)
                .frame(width: 351.33, height: 62).place(x: 20.67 + dx, y: 0)
            Capsule().fill(Color(white: 235 / 255)).frame(width: 90.33, height: 52).place(x: 193 + dx, y: 5)
            icon(.chatsContacts, color: .black, size: 23.56).place(x: 59.22 + dx, y: 12.22)
            icon(.chatsCalls, color: .black, size: 23.56).place(x: 142.72 + dx, y: 12.42)
            CameraIcon.chatsChats.image.resizable().foregroundColor(Self.blue)
                .frame(width: 26.78, height: 23.56).place(x: 224.61 + dx, y: 12.56)
            Circle().fill(Color(red: 235 / 255, green: 75 / 255, blue: 70 / 255))
                .overlay(Text("1").font(.system(size: 13, weight: .medium)).foregroundColor(.white))
                .frame(width: 18.33, height: 18.33).place(x: 249.33 + dx, y: 6)
            Image("chats_avatar_me", bundle: .module).resizable().aspectRatio(contentMode: .fill) // фото профиля
                .frame(width: 25, height: 25).clipShape(Circle()).place(x: 308.33 + dx, y: 11.33)
            ForEach(Array(["Contacts", "Calls", "Chats", "Settings"].enumerated()), id: \.offset) { i, title in
                Text(title).font(.system(size: 10, weight: .semibold)).kerning(0.1)
                    .foregroundColor(i == 2 ? Self.blue : .black)
                    .centered(x: [70.7, 154, 237.5, 320.7][i] + dx, baseline: 49.33)
            }
        }
        .frame(width: width, height: 62, alignment: .topLeading)
    }

    // MARK: - Мелочи

    private func text(_ s: String, size: CGFloat, weight: Font.Weight = .regular, color: Color = .black) -> Text {
        Text(s).font(.system(size: size, weight: weight)).kerning(size >= 17 ? -0.43 : -0.23).foregroundColor(color)
    }

    private func icon(_ icon: CameraIcon, color: Color, size: CGFloat) -> some View {
        icon.image.resizable().aspectRatio(contentMode: .fit).foregroundColor(color).frame(width: size, height: size)
    }

    private func glassCapsule(width: CGFloat) -> some View {
        Capsule().fill(Color.white)
            .overlay(Capsule().strokeBorder(Color.black.opacity(0.1), lineWidth: 0.67))
            .shadow(color: .black.opacity(0.045), radius: 9, y: 6)
            .frame(width: width, height: 44.33)
    }
}

/// Анимированный стикер (Lottie) в строке текста. `topFromBaseline` — на сколько верх стикера выше базовой линии.
private struct Sticker: View {
    let name: String
    let size: CGFloat
    let topFromBaseline: CGFloat

    var body: some View {
        LottieView(animation: .named(name, bundle: .module))
            .looping()
            .frame(width: size, height: size)
            .alignmentGuide(.firstTextBaseline) { _ in topFromBaseline }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// «Моя история» с кольцом загрузки — по видео IMG_4755 (60 к/с):
/// короткая дуга (16°) крутится по часовой стрелке (180°/с); по окончании загрузки за 0.27 с дорастает до
/// полного кольца и замыкается слева; через 0.28 с аватар с кольцом пружинит (×1.078 за 0.15 с, держится 0.05 с,
/// возвращается за 0.12 с), и подпись «Uploading…» сменяется на «My Story» (перекрёстное затухание 0.17 с).
private struct MyStoryUpload: View {
    let start: Date

    private static let appearDelay = 0.35, load = 2.333, spin = 180.0, arc = 16.0
    private static let close = 0.267, pause = 0.28

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSince(start) - Self.appearDelay
            let state = Self.state(at: t)
            ZStack(alignment: .topLeading) {
                ring(tail: state.tail, length: state.length)
                    .frame(width: 61.33, height: 61.33)
                    .scaleEffect(state.scale)
                // Базовая линия подписи — 79.3 pt от верха кольца, по центру кольца.
                Text("Uploading…").font(.system(size: 12)).kerning(-0.08).foregroundColor(.black)
                    .opacity(1 - state.swap)
                    .centered(x: 30.665 + (state.swap > 0 ? 8 : 0), baseline: 79.3) // при смене прыгает вправо, как на видео
                Text("My Story").font(.system(size: 12)).kerning(-0.08).foregroundColor(.black)
                    .opacity(state.swap)
                    .centered(x: 30.665, baseline: 79.3)
            }
            .frame(width: 61.33, height: 61.33, alignment: .topLeading)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("My Story")
    }

    private struct Frame { var tail: Double; var length: Double; var scale: CGFloat; var swap: Double }

    private static func state(at t: Double) -> Frame {
        let ease: (Double) -> Double = { 1 - pow(1 - $0, 3) }
        let inOut: (Double) -> Double = { $0 < 0.5 ? 4 * $0 * $0 * $0 : 1 - pow(-2 * $0 + 2, 3) / 2 }
        if t < 0 { return Frame(tail: 168, length: 0, scale: 1, swap: 0) }
        if t < load { return Frame(tail: 168 + t * spin, length: arc, scale: 1, swap: 0) }
        let tailAtDone = 168 + load * spin
        let c = t - load
        if c < close {
            let k = ease(c / close)
            return Frame(tail: tailAtDone + 42 * k, length: 276 + 84 * k, scale: 1, swap: 0)
        }
        let b = c - close - pause
        if b < 0 { return Frame(tail: 0, length: 360, scale: 1, swap: 0) }
        var scale: Double = 1
        if b < 0.15 { scale = 1 + 0.078 * ease(b / 0.15) }
        else if b < 0.2 { scale = 1.078 }
        else if b < 0.32 { scale = 1.078 - 0.078 * inOut((b - 0.2) / 0.12) }
        return Frame(tail: 0, length: 360, scale: CGFloat(scale), swap: min(b / 0.17, 1))
    }

    /// Градиентное кольцо, видна только дуга: хвост — угол от верха по часовой стрелке, длина — в градусах.
    private func ring(tail: Double, length: Double) -> some View {
        let gradient = LinearGradient(colors: [Color(red: 61 / 255, green: 195 / 255, blue: 126 / 255),
                                               Color(red: 55 / 255, green: 165 / 255, blue: 250 / 255)],
                                      startPoint: .top, endPoint: .bottom)
        return ZStack {
            Circle().stroke(gradient, lineWidth: 2.67).padding(1.335)
                .mask(
                    Circle().trim(from: 0, to: min(length / 360, 1))
                        .stroke(style: StrokeStyle(lineWidth: 2.67, lineCap: length >= 360 ? .butt : .round))
                        .rotationEffect(.degrees(tail - 90))
                        .padding(1.335)
                )
            Image("chats_avatar_me", bundle: .module).resizable().aspectRatio(contentMode: .fill) // фото профиля
                .frame(width: 52, height: 52).clipShape(Circle())
        }
    }
}

/// Просмотр своей истории — по скриншоту: чёрный фон, карточка со снятым фото (верх 59.33, высота 698.67,
/// радиус 14), чёрный градиент сверху, полоска прогресса (5 с, потом окно закрывается), аватар с фото профиля,
/// «Your story» / «just now», синяя кнопка с рупором, «ещё», крестик, внизу «No views yet» и корзина.
struct StoryViewer: View {
    let image: Image?
    let dy: CGFloat
    let onClose: () -> Void
    @State private var progress: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let w = proxy.size.width
            let cardH = proxy.size.height - 852 + 698.67
            ZStack(alignment: .topLeading) {
                Color.black
                ZStack(alignment: .topLeading) {
                    Color.white
                    if let image { image.resizable().aspectRatio(contentMode: .fill).frame(width: w, height: cardH).clipped() }
                    LinearGradient(stops: [.init(color: .black.opacity(0.4), location: 0), .init(color: .black.opacity(0.353), location: 0.238),
                                           .init(color: .black.opacity(0.227), location: 0.468), .init(color: .black.opacity(0.086), location: 0.698),
                                           .init(color: .black.opacity(0.008), location: 0.928), .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 87)
                    header(width: w)
                }
                .frame(width: w, height: cardH)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .offset(y: 59.33 + dy)
                Text("No views yet").font(.system(size: 15)).kerning(-0.23).foregroundColor(.white)
                    .fixedSize().alignmentGuide(.top) { $0[.firstTextBaseline] }.offset(x: 16, y: proxy.size.height - 852 + 795)
                CameraIcon.storyTrash.image.resizable().foregroundColor(.white)
                    .frame(width: 18.36, height: 22.48).offset(x: w - 393 + 350, y: proxy.size.height - 852 + 779)
            }
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .onAppear {
            progress = 0
            withAnimation(.linear(duration: 5)) { progress = 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.3) { onClose() }
        }
    }

    private func header(width w: CGFloat) -> some View {
        let r = w - 393
        return ZStack(alignment: .topLeading) {
            Capsule().fill(Color.white.opacity(0.5)).frame(width: 376.33 + r, height: 2)
                .overlay(alignment: .leading) { Capsule().fill(Color.white).frame(width: (376.33 + r) * progress, height: 2) }
                .offset(x: 8.33, y: 7.67)
            Image("chats_avatar_me", bundle: .module).resizable().aspectRatio(contentMode: .fill)
                .frame(width: 32, height: 32).clipShape(Circle()).offset(x: 12, y: 17.67)
            Text("Your story").font(.system(size: 14, weight: .semibold)).kerning(-0.15).foregroundColor(.white)
                .fixedSize().alignmentGuide(.top) { $0[.firstTextBaseline] }.offset(x: 54, y: 31.67)
            Text("just now").font(.system(size: 13)).kerning(-0.08).foregroundColor(.white.opacity(0.8))
                .fixedSize().alignmentGuide(.top) { $0[.firstTextBaseline] }.offset(x: 54, y: 44.97)
            // Синяя кнопка: рупор и стрелка вниз (нарисованы по скриншоту, 40 × 24).
            ZStack(alignment: .topLeading) {
                Capsule().fill(LinearGradient(colors: [Color(red: 95 / 255, green: 162 / 255, blue: 248 / 255),
                                                       Color(red: 60 / 255, green: 130 / 255, blue: 247 / 255)],
                                              startPoint: .top, endPoint: .bottom))
                Megaphone().fill(Color.white)
                Path { p in p.move(to: CGPoint(x: 24.7, y: 9.7)); p.addLine(to: CGPoint(x: 29.35, y: 14.8)); p.addLine(to: CGPoint(x: 34, y: 9.7)) }
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
            }
            .frame(width: 40, height: 24).offset(x: 249 + r, y: 21.67)
            CameraIcon.storyMore.image.resizable().foregroundColor(.white)
                .frame(width: 27.1, height: 27.1).offset(x: 311.45 + r, y: 19.82)
            Button(action: onClose) {
                CameraIcon.close.image.resizable().foregroundColor(.white).frame(width: 22.9, height: 22.9)
            }
            .buttonStyle(.plain).accessibilityLabel("Закрыть")
            .offset(x: 356.55 + r, y: 21.92)
        }
    }
}

/// Рупор на синей кнопке (координаты в рамке 40 × 24).
private struct Megaphone: Shape {
    func path(in _: CGRect) -> Path {
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 7.25, y: 8.6, width: 6.6, height: 5.7), cornerSize: CGSize(width: 1.6, height: 1.6))
        p.move(to: CGPoint(x: 12.8, y: 8.4)); p.addLine(to: CGPoint(x: 17.6, y: 5.6))
        p.addQuadCurve(to: CGPoint(x: 19, y: 6.4), control: CGPoint(x: 19, y: 4.9))
        p.addLine(to: CGPoint(x: 19, y: 16))
        p.addQuadCurve(to: CGPoint(x: 17.6, y: 16.8), control: CGPoint(x: 19, y: 17.5))
        p.addLine(to: CGPoint(x: 12.8, y: 14.4)); p.closeSubpath()
        p.addRoundedRect(in: CGRect(x: 9.7, y: 15.25, width: 3, height: 2.95), cornerSize: CGSize(width: 1.2, height: 1.2))
        return p
    }
}

/// Лупа в поле поиска (16 × 16 pt).
private struct SearchGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let s = r.width / 16
        var p = Path()
        p.addEllipse(in: CGRect(x: (6.75 - 5.9) * s, y: (6.75 - 5.9) * s, width: 11.8 * s, height: 11.8 * s))
        p.move(to: CGPoint(x: 11.1 * s, y: 11.1 * s))
        p.addLine(to: CGPoint(x: 15.1 * s, y: 15.1 * s))
        return p
    }
}

private extension View {
    /// Левый верхний угол вида — в точке (x, y).
    func place(x: CGFloat, y: CGFloat) -> some View {
        alignmentGuide(.leading) { _ in 0 }.alignmentGuide(.top) { _ in 0 }.offset(x: x, y: y)
    }
    /// Текст начинается в x, базовая линия — на y.
    func leading(x: CGFloat, baseline: CGFloat) -> some View {
        fixedSize().alignmentGuide(.leading) { _ in 0 }.alignmentGuide(.top) { $0[.firstTextBaseline] }.offset(x: x, y: baseline)
    }
    /// Текст заканчивается в x, базовая линия — на y.
    func trailing(x: CGFloat, baseline: CGFloat) -> some View {
        fixedSize().alignmentGuide(.leading) { $0[.trailing] }.alignmentGuide(.top) { $0[.firstTextBaseline] }.offset(x: x, y: baseline)
    }
    /// Текст по центру x, базовая линия — на y.
    func centered(x: CGFloat, baseline: CGFloat) -> some View {
        fixedSize().alignmentGuide(.leading) { $0[HorizontalAlignment.center] }.alignmentGuide(.top) { $0[.firstTextBaseline] }.offset(x: x, y: baseline)
    }
}

#Preview("Chats") {
    ChatsScreen()
}
