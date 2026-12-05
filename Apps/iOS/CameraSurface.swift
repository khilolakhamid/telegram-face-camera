import AVFoundation
import FaceTrackingCore
import SwiftUI
import UIKit

/// Видеоповерхность: превью камеры или плеер, с заполнением (aspect-fill).
/// Пока включён эффект, поверх показываются обработанные кадры из `effectView`.
struct CameraSurface: UIViewRepresentable {
    let content: CameraSurfaceContent
    let effectView: FilteredFrameView
    let showsEffect: Bool

    func makeUIView(context: Context) -> SurfaceView { SurfaceView(effectView: effectView) }

    func updateUIView(_ view: SurfaceView, context: Context) {
        view.show(content)
        view.effectView.isHidden = !showsEffect
    }

    final class SurfaceView: UIView {
        let effectView: FilteredFrameView
        private var displayLayer: CALayer?
        private var shownSource: ObjectIdentifier?

        init(effectView: FilteredFrameView) {
            self.effectView = effectView
            super.init(frame: .zero)
            backgroundColor = .black
            isUserInteractionEnabled = false
            effectView.isHidden = true
            addSubview(effectView)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) не используется") }

        func show(_ content: CameraSurfaceContent) {
            switch content {
            case .none:
                replace(with: nil, id: nil)
            case .camera(let camera):
                guard shownSource != ObjectIdentifier(camera) else { return }
                let layer = AVCaptureVideoPreviewLayer(session: camera.session)
                layer.videoGravity = .resizeAspectFill
                camera.configurePreviewConnection(layer.connection)
                replace(with: layer, id: ObjectIdentifier(camera))
            case .video(let video):
                guard shownSource != ObjectIdentifier(video) else { return }
                let layer = AVPlayerLayer(player: video.player)
                layer.videoGravity = .resizeAspectFill
                replace(with: layer, id: ObjectIdentifier(video))
            }
        }

        private func replace(with layer: CALayer?, id: ObjectIdentifier?) {
            displayLayer?.removeFromSuperlayer()
            displayLayer = layer
            shownSource = id
            if let layer {
                layer.frame = bounds
                self.layer.insertSublayer(layer, below: effectView.layer)
            }
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            displayLayer?.frame = bounds
            CATransaction.commit()
            effectView.frame = bounds
        }
    }
}
