import SwiftUI

/// Иконки из присланных SVG (Resources/Icons.xcassets), окрашенные шаблоном.
enum CameraIcon: String {
    case grid = "tg_grid"
    case portrait = "tg_portrait"
    case flash = "tg_flash"
    case close = "tg_close"
    case switchCamera = "tg_switch_camera"
    case blemish = "tg_blemish"
    case smooth = "tg_smooth"
    // Экран после съёмки (присланные иконки).
    case editorBack = "tg_ed_back"
    case editorTimer = "tg_ed_timer"
    case editorInstagram = "tg_ed_instagram"
    case editorDraw = "tg_ed_draw"
    case editorText = "tg_ed_text"
    case editorSticker = "tg_ed_sticker"
    case editorAdjust = "tg_ed_adjust"
    // Окно «Share Story».
    case shareChannels = "tg_share_channels"
    case shareContacts = "tg_share_contacts"
    case shareStar = "tg_share_star"
    case shareMembers = "tg_share_members"
    // Экран чатов (присланные иконки).
    case chatsContacts = "tg_chats_contacts"
    case chatsCalls = "tg_chats_calls"
    case chatsChats = "tg_chats_chats"
    case chatsStory = "tg_chats_story"
    case chatsCompose = "tg_chats_compose"
    case chatsVerified = "tg_chats_verified"
    // Просмотр своей истории.
    case storyMore = "tg_story_more"
    case storyTrash = "tg_story_trash"
    // Ряд фильтров: «без фильтра» (ban.svg).
    case filterNone = "tg_filter_none"

    var image: Image {
        Image(rawValue, bundle: .module).renderingMode(.template)
    }
}

/// Вспышка в выключенном состоянии, как на референсе: молния из 3.svg,
/// перечёркнутая линией с прозрачным зазором вокруг неё.
struct FlashOffIcon: View {
    var color: Color = .white

    var body: some View {
        let size = CameraScreenMetrics.flashFrame
        ZStack {
            ZStack {
                CameraIcon.flash.image
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 11.7, height: 18.35)
                    .foregroundColor(color)
                Slash()
                    .stroke(style: StrokeStyle(lineWidth: 3.6, lineCap: .round))
                    .blendMode(.destinationOut)
            }
            .compositingGroup()
            Slash()
                .stroke(color, style: StrokeStyle(lineWidth: 1.35, lineCap: .round))
        }
        .frame(width: size.width, height: size.height)
    }

    private struct Slash: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX + rect.width * 0.04, y: rect.minY + rect.height * 0.18))
            path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.95, y: rect.minY + rect.height * 0.86))
            return path
        }
    }
}
