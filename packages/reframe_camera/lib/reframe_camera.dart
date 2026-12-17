/// Native camera (CameraX, Camera2, AVFoundation) with on-device frame analysis.
library;

export 'package:reframe_camera_platform_interface/reframe_camera_platform_interface.dart'
    show
        CameraBackend,
        CameraCapabilities,
        CameraConfiguration,
        CameraDescription,
        CameraSession,
        CaptureResult,
        FlashMode,
        FrameAnalysis,
        LensDirection;

export 'src/auto_capture.dart';
export 'src/controller.dart';
export 'src/preview.dart';
export 'src/quality.dart';
