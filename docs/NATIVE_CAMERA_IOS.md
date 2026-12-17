# iOS camera engine

- **APIs:** `AVCaptureSession`, `AVCaptureDevice`, `AVCapturePhotoOutput`,
  `AVCaptureVideoDataOutput`, `CMMotionManager`.
- **Preview:** the video output's `CVPixelBuffer` is handed to a `FlutterTexture`. The
  connection is rotated to portrait, so Flutter applies no rotation.
- **Analysis:** reads plane 0 (luma) of the bi-planar buffer in place; slows down when the
  thermal state is serious or critical.
- **Queues:** `session` for configuration, `video` for frames; the latest buffer is guarded
  by a lock because Flutter's raster thread reads it.
- **Failure modes:** interruptions and runtime errors reach Dart; a media services reset
  restarts the session; initialisation fails after 5 s without a frame.
- **How to test:** needs a physical iPhone. The simulator has no camera and only exercises
  the `no_camera` error.
