# Platform communication

`pigeons/camera_api.dart` defines `CameraHostApi` (Dart to native) and `CameraFlutterApi`
(analysis and errors, native to Dart). Errors are `PlatformException`s with stable codes:
`permission_denied`, `no_camera`, `not_initialized`, `initialization_failed`, `unsupported`,
`capture_in_progress`, `capture_failed`, `camera_error`. Only file paths and metadata are
returned for photos.
