# telegram-face-camera

An iOS prototype of a **story camera with face tracking, skin retouch and colour filters** for Telegram on iPhone.
The front camera finds and follows the face with Apple Vision; on top of it run blemish removal, skin smoothing
and a colour filter with adjustable strength. A captured photo goes through the full story flow: caption screen,
**Share Story** sheet, the chat list with an uploading story ring, and the story viewer.

> **This is a demonstration interface, not the official Telegram app.** It is not affiliated with or endorsed by
> Telegram. It imitates the look of Telegram for iOS so the feature can be judged in a realistic setting. Some
> materials (stickers, icons, avatars) come from the real Telegram app or from the owner — see [Assets](#assets).

The screens are built at 1 : 1 scale from @3x reference screenshots: 393 × 852 pt.

## Features

- **Face tracking.** `VNDetectFaceRectanglesRequest` and `VNDetectFaceLandmarksRequest` on every frame: bounding
  box, centre, roll / yaw / pitch and landmarks, a stable face id across frames, One Euro smoothing, and the face is
  held for up to 6 frames if Vision loses it. Frames that arrive while the previous one is still processing are
  skipped, so latency does not build up.
- **Blemish removal** (first button on the left). Removes only isolated small spots on facial skin (forehead,
  cheeks, nose, chin). Eyes, brows, lips, nostrils and hair are excluded. Each spot is filled from a narrow ring of
  clean skin and the native skin texture is returned on top, so the fill does not show as a light patch. The mask
  is accumulated between frames and follows the face; spots fade in and out in about 100–150 ms, with no flicker.
- **Skin smoothing** (second button). An edge-preserving guided filter on luminance: small unevenness is evened
  out, while the contours of the nose, lips, eyes and the shading that gives the face volume are kept. Part of the
  finest texture (pores, grain) is returned, and the hue of the skin does not change. Independent of blemish
  removal; when both are on, spots are removed first.
- **Colour filter.** Warm pink-red tones and brighter lips without a separate lip mask, creamy highlights, and
  shadows that lean very slightly into dark green. A 3 × 3 matrix plus per-channel tone curves, baked into a single
  32³ `CIColorCube`, so it is one GPU pass. It is applied last and is included in the captured photo.
- **Filter carousel.** With no filter, the shutter button looks as usual and filter circles sit to its right.
  Swipe or tap to move a filter into the shutter: a thin white ring with the filter inside, and a translucent
  **no filter** button appears on the left. Tapping the centre takes the photo.
- **Filter strength slider.** A vertical slider on the right, centred on the camera area, visible only when a
  filter is selected. At rest it is a white capsule; on touch it inflates into a clear glass bubble that magnifies
  the track beneath it. Yellow fill, no labels or numbers.
- **Capture animation.** The camera goes dark instantly, the shutter shrinks into a grey dot in 133 ms, the camera
  controls dissolve with a blur and the caption screen appears — timed against a screen recording.
- **Story flow.** Caption screen → **Share Story** sheet (light theme by default, dark theme kept) →
  **Post Story** → the chat list with **My Story**: a spinning arc while uploading, then a full gradient ring, a
  small bounce and the label changing from *Uploading…* to *My Story* → tap to open the story viewer with the
  captured photo and a 5-second progress bar.
- **Close button.** The **X** on the live camera closes it and opens the chat list. Without a posted story there
  is no *My Story* row; after a story was posted it is shown with a full ring.

**Privacy.** Nothing is saved: no photos, no videos, no result files. The captured photo lives in memory only.

## Requirements

- Xcode 15 or newer, iOS 16 or newer, an iPhone with a front camera.
- One dependency, [lottie-spm](https://github.com/airbnb/lottie-spm) (animated stickers on the chat list),
  resolved automatically by Swift Package Manager.

## Run it

1. Open `FaceCameraPrototype.xcodeproj`.
2. Choose the **FaceCamera** scheme and set your Team under *Signing & Capabilities*.
3. Run on an iPhone. The camera is front-facing, portrait and mirrored, like a selfie camera.

**Simulator.** The simulator has no camera. For testing, set `FACE_TEST_VIDEO=/path/to/video.mp4` in
*Edit Scheme → Run → Arguments*. It works in Debug builds only, and the video itself never becomes part of the
project. `scripts/simulator_status_bar.sh` sets the simulator status bar to 9:41.

**Debug overlay.** In Debug builds a layer shows what the tracker found (box, landmarks, angles). Release builds
show the screen exactly as in the reference.

The layout can also be previewed without a camera in the SwiftUI preview of `CameraRootView.swift`.

## Project layout

```text
telegram-face-camera/
├── FaceCameraPrototype.xcodeproj     the iOS app (scheme FaceCamera)
├── Apps/iOS/                         app entry, root view, camera controller, video surfaces
│   ├── CameraController.swift          state of the screen, frame pipeline, capture, story flow
│   ├── CameraRootView.swift            connects the controller to the screens
│   ├── CameraSurface.swift             camera preview / video surface
│   └── FilteredFrameView.swift         Metal view for processed frames
├── FaceTrackingKit/                  Swift package (iOS 16+)
│   ├── Sources/FaceTrackingCore/       no UI: frame sources, tracking, image processing
│   │   ├── FaceTracker.swift, TrackedFace.swift, OneEuroFilter.swift, AspectFillMapping.swift
│   │   ├── CaptureFrameSource.swift      front camera frames
│   │   ├── VideoFileFrameSource.swift    frames from a video file (Debug, simulator only)
│   │   ├── BlemishRemover.swift          blemish removal (Core Image)
│   │   ├── SkinSmoother.swift            skin smoothing (Core Image)
│   │   └── ColorLookFilter.swift         colour filter with strength 0…1
│   ├── Sources/CameraScreenUI/         SwiftUI screens, no platform code
│   │   ├── TelegramCameraScreen.swift    the camera screen
│   │   ├── FilterCarousel.swift          filter row around the shutter
│   │   ├── FilterStrengthSlider.swift    glass strength slider
│   │   ├── CaptureEditorBar.swift        caption screen controls
│   │   ├── ShareStorySheet.swift         Share Story sheet (light / dark)
│   │   ├── ChatsScreen.swift             chat list, My Story upload ring, story viewer
│   │   ├── CameraScreenMetrics.swift     every size measured from the reference screenshot
│   │   └── Resources/                    icons (SVG), avatars, stickers (Lottie JSON)
│   └── Tests/FaceTrackingCoreTests/    unit tests
└── scripts/simulator_status_bar.sh
```

`FaceTrackingCore` knows nothing about the UI, and `CameraScreenUI` knows nothing about the camera: the screen gets
a video surface and plain values (button states, selected filter, capture phase) and reports taps through closures.
`CameraController` in the app connects the two.

## Frame pipeline

```text
camera / video frame
  → FaceTracker (Vision)                       face box, angles, landmarks
  → BlemishRemover   (if on)                   isolated spots on facial skin
  → SkinSmoother     (if on)                   edge-preserving smoothing
  → ColorLookFilter  (if a filter is selected, × strength)
  → FilteredFrameView                          shown on screen; the last shown frame is what gets captured
```

When every effect is off, the plain camera preview is shown and frames are not processed.

## Adding AR masks and effects

- **Data:** `CameraController.result` (`@Published FaceTrackingResult`) gives the box, centre, head angles and
  landmarks for every frame.
- **Screen coordinates:** `AspectFillMapping(imageSize:viewSize:)` converts frame points to points on the video
  surface (the frame is shown aspect-fill).
- **Layer:** `TelegramCameraScreen` has an `overlay` slot above the video, clipped to the camera area. The debug
  `FaceOverlayView` lives there now; a mask goes in its place or next to it.
- **ARKit:** for 3D masks with depth, `ARFaceTrackingConfiguration` (TrueDepth) can be added as another frame
  source next to `CaptureFrameSource` without touching the screen.
- **New colour filters:** add a look next to `ColorLookFilter` and another circle to `FilterCarousel`.

## Using the tracker in your own code

```swift
import FaceTrackingCore

let tracker = FaceTracker()
tracker.onResult = { result in            // main queue, once per processed frame
    guard let face = result.primaryFace else { return }
    face.boundingBox   // CGRect in frame fractions 0…1, origin at the top left
    face.center        // CGPoint in frame fractions
    face.roll; face.yaw; face.pitch   // radians
    face.landmarks     // eyes, brows, nose, lips, pupils, contour
    face.id            // stable between frames
}
```

## Assets

- `FaceTrackingKit/Sources/CameraScreenUI/Resources/Stickers/`: animated stickers taken from Telegram (`.tgs`
  converted to Lottie JSON).
- `Resources/Icons.xcassets/tg_*`: interface icons from the owner's Telegram-style mock-ups.
- `chats_avatar_pavel`: a public photo of Pavel Durov used as a chat avatar; `chats_avatar_me`: the owner's own
  portrait used as the profile avatar.

These files belong to Telegram and their authors and are used here only to demonstrate the feature.

No test video is included: `.gitignore` excludes `*.mp4`, `*.mov` and `TestMedia/`.

## Tests

Open `FaceTrackingKit/Package.swift` in Xcode, pick an iOS simulator and press ⌘U. The tests cover the aspect-fill
mapping, the One Euro smoothing of face positions, face matching between frames (IoU, affine transform) and the
colour filter (shadows turn dark green, zero strength leaves the frame unchanged).

## Status

A design prototype. The web preview used to tune the look is kept separately and is not part of this repository.
Tools, the 24-hour timer, Instagram and other secondary buttons on the caption screen and the chat list are drawn
but have no actions yet.

## License

The source code is released under the [MIT License](LICENSE).
