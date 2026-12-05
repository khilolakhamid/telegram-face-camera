// swift-tools-version:5.9
// FaceTrackingKit — переиспользуемая часть прототипа.
//  • FaceTrackingCore — источники кадров (камера / видеофайл) и трекинг лица на Vision.
//  • CameraScreenUI   — экран камеры в стиле референса (SwiftUI), без платформенного кода.
// Тестовое видео сюда не входит.
import PackageDescription

let package = Package(
    name: "FaceTrackingKit",
    defaultLocalization: "ru",
    platforms: [.iOS(.v16)],
    products: [
        .library(name: "FaceTrackingCore", targets: ["FaceTrackingCore"]),
        .library(name: "CameraScreenUI", targets: ["CameraScreenUI"]),
    ],
    dependencies: [
        // Анимированные стикеры на экране чатов (присланные .tgs, переведённые в Lottie JSON).
        .package(url: "https://github.com/airbnb/lottie-spm.git", from: "4.5.0"),
    ],
    targets: [
        .target(name: "FaceTrackingCore"),
        .target(
            name: "CameraScreenUI",
            dependencies: ["FaceTrackingCore", .product(name: "Lottie", package: "lottie-spm")],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "FaceTrackingCoreTests", dependencies: ["FaceTrackingCore"]),
    ]
)
