import SwiftUI

/// Окно «Share Story», которое выезжает снизу по кнопке NEXT. Свёрстано по присланному скриншоту
/// (393 × 852 pt), раздел «Post story as» с аккаунтом убран, всё ниже поднято на 112 pt.
/// Есть светлая (по умолчанию) и тёмная тема. Обычный текст — SF Pro (системный шрифт). Координаты — от верха окна (на экране окно начинается с y = 64.33).
public struct ShareStorySheet: View {
    public static let topOnScreen: CGFloat = 64.33
    private static let shift: CGFloat = 112 // высота убранного раздела «Post story as»

    /// Тема окна. Светлая (по умолчанию) — цвета взяты со светлого скриншота настроек Telegram («Gifts»).
    public enum Theme { case light, dark }

    let theme: Theme
    let onClose: () -> Void
    let onPost: () -> Void
    @State private var audience = 0
    @State private var allowScreenshots = true
    @State private var postToProfile = true

    public init(theme: Theme = .light, onClose: @escaping () -> Void, onPost: @escaping () -> Void) {
        self.theme = theme
        self.onClose = onClose
        self.onPost = onPost
    }

    private struct Palette {
        let background, text, blue, card, separator, headerGray, footerGray, radioOff, toggleOn, closeFill, postFill: Color
        let closeBorder: [Color]
        let postBorder: Color
    }
    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r / 255, green: g / 255, blue: b / 255) }
    private static let darkPalette = Palette(
        background: Color(white: 28 / 255), text: .white, blue: rgb(80, 134, 238), card: rgb(44, 44, 45),
        separator: rgb(66, 66, 68), headerGray: rgb(152, 152, 157), footerGray: rgb(141, 142, 146),
        radioOff: rgb(106, 108, 109), toggleOn: rgb(103, 206, 103), closeFill: rgb(52, 52, 53), postFill: rgb(81, 134, 239),
        closeBorder: [Color.white.opacity(0.16), Color.white.opacity(0.04)],
        postBorder: Color(red: 0.55, green: 0.7, blue: 1).opacity(0.55))
    private static let lightPalette = Palette(
        background: rgb(239, 239, 243), text: .black, blue: rgb(59, 134, 247), card: .white,
        separator: rgb(200, 199, 203), headerGray: rgb(109, 109, 113), footerGray: rgb(109, 109, 113),
        radioOff: rgb(199, 199, 204), toggleOn: rgb(101, 196, 102), closeFill: .white, postFill: rgb(59, 134, 247),
        closeBorder: [rgb(171, 171, 176), rgb(171, 171, 176)],
        postBorder: .clear)
    private var p: Palette { theme == .light ? Self.lightPalette : Self.darkPalette }

    private struct Audience {
        let title: String, action: String, icon: CameraIcon, colors: [Color], iconSize: CGFloat, iconCenter: CGPoint
    }
    private static let audiences: [Audience] = [
        .init(title: "Everyone", action: "exclude people", icon: .shareChannels,
              colors: [Color(red: 0.39, green: 0.65, blue: 0.97), Color(red: 0.21, green: 0.47, blue: 0.97)], iconSize: 23.8, iconCenter: CGPoint(x: 89.5 - 1.92, y: 0)),
        .init(title: "My Contacts", action: "exclude people", icon: .shareContacts,
              colors: [Color(red: 0.71, green: 0.45, blue: 0.97), Color(red: 0.53, green: 0.39, blue: 0.95)], iconSize: 27.15, iconCenter: CGPoint(x: 90, y: 0)),
        .init(title: "Close Friends", action: "edit list", icon: .shareStar,
              colors: [Color(red: 0.59, green: 0.84, blue: 0.33), Color(red: 0.36, green: 0.71, blue: 0.30)], iconSize: 24.6, iconCenter: CGPoint(x: 90, y: -0.33)),
        .init(title: "Selected Users", action: "choose", icon: .shareMembers,
              colors: [Color(red: 0.95, green: 0.72, blue: 0.35), Color(red: 0.92, green: 0.62, blue: 0.30)], iconSize: 26.96, iconCenter: CGPoint(x: 90.33, y: 0.4)),
    ]

    /// y на исходном скриншоте → y внутри окна (для всего, что ниже убранного раздела).
    private func y(_ screen: CGFloat, shifted: Bool = true) -> CGFloat {
        screen - (shifted ? Self.shift : 0) - Self.topOnScreen
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            TopRoundedRectangle(radius: 38).fill(p.background)

            // Закрыть.
            Button(action: onClose) {
                ZStack {
                    Circle().fill(p.closeFill)
                    Circle().strokeBorder(LinearGradient(colors: p.closeBorder, startPoint: .top, endPoint: .bottom), lineWidth: theme == .light ? 0.33 : 0.67)
                    CameraIcon.close.image.resizable().aspectRatio(contentMode: .fit)
                        .foregroundColor(p.text).frame(width: 22, height: 22)
                }
                .shadow(color: .black.opacity(theme == .light ? 0.06 : 0), radius: 4, y: 2)
            }
            .buttonStyle(.plain)
            .frame(width: 44, height: 44)
            .position(x: 38, y: y(100, shifted: false))
            .accessibilityLabel("Закрыть")

            Text("Share Story").font(.system(size: 17, weight: .semibold)).foregroundColor(p.text)
                .position(x: 196.5, y: y(98.67, shifted: false))

            Text("WHO CAN VIEW THIS STORY").font(.system(size: 13)).foregroundColor(p.headerGray)
                .fixedSize().frame(width: 330, alignment: .leading)
                .position(x: 32.67 + 165, y: y(149.7 + Self.shift)) // левый край текста — x = 32.67

            // Кто видит историю.
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(p.card)
                .frame(width: 361, height: 256).position(x: 196.5, y: y(276 + 128))
            ForEach(Self.audiences.indices, id: \.self) { i in
                audienceRow(i).position(x: 196.5, y: y(308 + 64 * CGFloat(i)))
            }
            ForEach(0..<3, id: \.self) { i in
                p.separator.frame(width: 254, height: 0.33).position(x: 123 + 127, y: y(340 + 64 * CGFloat(i)))
            }
            (Text("Select people").foregroundColor(p.blue) + Text(" who will never see your stories.").foregroundColor(p.footerGray))
                .font(.system(size: 13)).fixedSize()
                .frame(width: 330, alignment: .leading).position(x: 32.67 + 165, y: y(434.7 + Self.shift))

            // Переключатели.
            RoundedRectangle(cornerRadius: 26, style: .continuous).fill(p.card)
                .frame(width: 361, height: 104).position(x: 196.5, y: y(576 + 52))
            toggleRow("Allow Screenshots", isOn: $allowScreenshots).position(x: 196.5, y: y(602))
            toggleRow("Post to My Profile", isOn: $postToProfile).position(x: 196.5, y: y(654))
            p.separator.frame(width: 344.15, height: 0.33).position(x: 32.85 + 172.08, y: y(628))
            Text("Keep this story on your profile even after it expires in\n24 hours. Privacy settings will apply.")
                .font(.system(size: 13)).foregroundColor(p.footerGray).lineSpacing(2.5).fixedSize()
                .frame(width: 330, alignment: .leading).position(x: 32.67 + 165, y: y(582.7 + 9 + Self.shift))

            Button(action: onPost) {
                Text("Post Story").font(.system(size: 17, weight: .semibold)).foregroundColor(.white)
                    .frame(width: 321.33, height: 52)
                    .background(Capsule().fill(p.postFill))
                    .overlay(Capsule().strokeBorder(p.postBorder, lineWidth: 0.67))
            }
            .buttonStyle(.plain)
            .position(x: 36.33 + 160.67, y: y(796, shifted: false))
        }
        .frame(width: 393, height: 852 - Self.topOnScreen, alignment: .topLeading)
    }

    private func audienceRow(_ i: Int) -> some View {
        let a = Self.audiences[i]
        let selected = audience == i
        return ZStack(alignment: .topLeading) {
            Color.clear
            // Отметка выбора.
            Group {
                if selected {
                    ZStack {
                        Circle().fill(p.blue)
                        Path { p in p.move(to: CGPoint(x: 6.2, y: 11.4)); p.addLine(to: CGPoint(x: 9.3, y: 14.6)); p.addLine(to: CGPoint(x: 15.8, y: 6.7)) }
                            .stroke(Color.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                    }
                } else {
                    Circle().strokeBorder(p.radioOff, lineWidth: 1.33)
                }
            }
            .frame(width: 22, height: 22).offset(x: 16, y: 21)
            // Аватар с градиентом и иконкой.
            Circle().fill(LinearGradient(colors: a.colors, startPoint: .top, endPoint: .bottom))
                .frame(width: 40, height: 40).offset(x: 54, y: 12)
            a.icon.image.resizable().aspectRatio(contentMode: .fit).foregroundColor(.white)
                .frame(width: a.iconSize, height: a.iconSize)
                .position(x: a.iconCenter.x - 16, y: 32 + a.iconCenter.y)
            VStack(alignment: .leading, spacing: 0) {
                Text(a.title).font(.system(size: 17, weight: .semibold)).foregroundColor(p.text).frame(height: 22)
                HStack(spacing: 6.5) {
                    Text(a.action).font(.system(size: 15))
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                }
                .foregroundColor(p.blue).frame(height: 20)
            }
            .offset(x: 107, y: 11)
        }
        .frame(width: 361, height: 64)
        .contentShape(Rectangle())
        .onTapGesture { audience = i }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(title).font(.system(size: 17)).foregroundColor(p.text)
            Spacer()
            Toggle("", isOn: isOn).labelsHidden().tint(p.toggleOn)
        }
        .padding(.leading, 16.67).padding(.trailing, 16)
        .frame(width: 361, height: 52)
    }
}

/// Прямоугольник со скруглёнными только верхними углами (iOS 16: без UnevenRoundedRectangle).
struct TopRoundedRectangle: Shape {
    var radius: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        p.addArc(center: CGPoint(x: rect.minX + radius, y: rect.minY + radius), radius: radius, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - radius, y: rect.minY + radius), radius: radius, startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
