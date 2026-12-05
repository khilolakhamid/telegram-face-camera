import CameraScreenUI
import FaceTrackingCore
import SwiftUI

struct CameraRootView: View {
    @StateObject private var controller = CameraController()

    var body: some View {
        TelegramCameraScreen(
            isBlemishRemovalOn: controller.isBlemishRemovalOn,
            onBlemishRemovalToggle: { controller.toggleBlemishRemoval() },
            isSkinSmoothingOn: controller.isSkinSmoothingOn,
            onSkinSmoothingToggle: { controller.toggleSkinSmoothing() },
            capturePhase: controller.capturePhase,
            capturedImage: controller.capturedImage.map { Image(uiImage: $0) },
            caption: $controller.caption,
            selectedFilter: controller.selectedFilter,
            onSelectFilter: { controller.selectFilter($0) },
            filterStrength: $controller.filterStrength,
            onShutter: { controller.capture() },
            onEditorBack: { controller.discardCapture() },
            isShareSheetPresented: controller.isShareSheetPresented,
            onEditorNext: { controller.isShareSheetPresented = true },
            onShareClose: { controller.isShareSheetPresented = false },
            // «Post Story»: окно уезжает вниз, под ним — список чатов; снимок нигде не сохраняется.
            onSharePost: { controller.postStory() },
            isChatsPresented: controller.isChatsPresented,
            onNewStory: { controller.isChatsPresented = false },
            onCloseCamera: { controller.closeCamera() },
            chatsAnimatesUpload: controller.chatsAnimatesUpload,
            storyImage: controller.storyImage.map { Image(uiImage: $0) }
        ) {
            CameraSurface(
                content: controller.surface,
                effectView: controller.effectView,
                showsEffect: controller.isBlemishRemovalOn || controller.isSkinSmoothingOn || controller.selectedFilter > 0
            )
        } overlay: {
            #if DEBUG
            // Только в отладочной сборке: показать, что и где нашёл трекер.
            FaceOverlayView(result: controller.result)
            #endif
        }
        .background(Color.black)
        // Светлая системная строка на чёрной камере, тёмная — на белом экране чатов.
        .preferredColorScheme(controller.isChatsPresented ? .light : .dark)
        .onAppear { controller.start() }
        .onDisappear { controller.stop() }
    }
}

#Preview("Экран камеры") {
    // Только вёрстка: без камеры, вместо видео — тёмный фон.
    TelegramCameraScreen {
        Color(white: 0.15)
    }
    .preferredColorScheme(.dark)
}
