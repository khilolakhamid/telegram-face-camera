import SwiftUI

/// iOS-приложение: экран камеры по референсу, фронтальная камера, трекинг лица.
@main
struct FaceCameraApp: App {
    var body: some Scene {
        WindowGroup {
            CameraRootView()
        }
    }
}
