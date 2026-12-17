# Android camera engines

## CameraX (`CameraXEngine.kt`)
- **APIs:** `ProcessCameraProvider`, `Preview`, `ImageCapture`, `ImageAnalysis`,
  `Camera2CameraControl` (interop).
- **Flow:** use cases are bound to the activity's lifecycle, so CameraX closes the device on
  stop and reopens it on start. The preview renders into a Flutter `SurfaceProducer`.
- **Failure modes:** a destroyed surface (backgrounding) is handled by setting the surface
  provider again; critical `CameraState` errors reach Dart's `errors` stream.
- **Performance:** analysis at about 640x480; every `ImageProxy` is closed via `use`.

## Camera2 (`Camera2Engine.kt`)
- **APIs:** `CameraManager`, `CameraDevice`, `CameraCaptureSession`, `CaptureRequest`,
  `ImageReader`.
- **Flow:** open device → configure preview, JPEG and YUV outputs → repeating request.
  With flash on, an AE precapture runs before the still request. The HAL's JPEG bytes are
  written unmodified.
- **Threading:** all camera state is confined to one `HandlerThread`.
- **Failure modes:** disconnect, configuration failure, and an 8 s capture timeout all
  complete the pending call with an error.

## How to test
Run the example, switch the backend, capture, background and resume, and try each control on
hardware that reports support for it.
