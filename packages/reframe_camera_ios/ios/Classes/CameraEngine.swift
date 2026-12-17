import AVFoundation
import Flutter
import UIKit

func cameraError(_ code: String, _ message: String) -> PigeonError {
  PigeonError(code: code, message: message, details: nil)
}

/// AVFoundation pipeline. Session and device state live on `sessionQueue`,
/// frames on `videoQueue`, and every completion is delivered on main.
final class CameraEngine: NSObject, FlutterTexture, AVCaptureVideoDataOutputSampleBufferDelegate {
  private let session = AVCaptureSession()
  private let sessionQueue = DispatchQueue(label: "dev.reframe.camera.session")
  private let videoQueue = DispatchQueue(label: "dev.reframe.camera.video", qos: .userInitiated)
  private let photoOutput = AVCapturePhotoOutput()
  private let videoOutput = AVCaptureVideoDataOutput()

  private let registry: FlutterTextureRegistry
  private let analyzer: FrameAnalyzer?
  private let onAnalysis: (FrameAnalysis) -> Void
  private let onError: (String, String) -> Void

  private var device: AVCaptureDevice?
  private var flashMode = AVCaptureDevice.FlashMode.off
  private var inFlight: PhotoCaptureProcessor?
  private var observers: [NSObjectProtocol] = []
  private var textureId: Int64 = 0

  private let bufferLock = NSLock()
  private var latestBuffer: CVPixelBuffer?
  private var firstFrame: ((CVPixelBuffer) -> Void)?

  init(
    registry: FlutterTextureRegistry, analyze: Bool, aligner: Aligner,
    onAnalysis: @escaping (FrameAnalysis) -> Void,
    onError: @escaping (String, String) -> Void
  ) {
    self.registry = registry
    self.analyzer = analyze ? FrameAnalyzer(aligner: aligner) : nil
    self.onAnalysis = onAnalysis
    self.onError = onError
    super.init()
  }

  static func devices() -> [AVCaptureDevice] {
    AVCaptureDevice.DiscoverySession(
      deviceTypes: [.builtInWideAngleCamera], mediaType: .video, position: .unspecified
    ).devices
  }

  // MARK: Lifecycle

  /// Must be called on main: texture registration is a UI-thread API.
  func open(
    position: AVCaptureDevice.Position,
    completion: @escaping (Result<CameraSession, Error>) -> Void
  ) {
    textureId = registry.register(self)
    observe()
    var finished = false
    let finish: (Result<CameraSession, Error>) -> Void = { result in
      DispatchQueue.main.async {
        guard !finished else { return }
        finished = true
        completion(result)
      }
    }
    sessionQueue.async {
      do {
        try self.configure(position: position, onFirstFrame: finish)
        self.session.startRunning()
        // Report failure instead of hanging if no frame ever arrives.
        self.sessionQueue.asyncAfter(deadline: .now() + 5) {
          finish(.failure(cameraError("initialization_failed", "No frames from camera")))
        }
      } catch {
        finish(.failure(error))
      }
    }
  }

  private func configure(
    position: AVCaptureDevice.Position,
    onFirstFrame: @escaping (Result<CameraSession, Error>) -> Void
  ) throws {
    guard
      let device = Self.devices().first(where: { $0.position == position }) ?? Self.devices().first
    else { throw cameraError("no_camera", "This device has no camera") }
    let input = try AVCaptureDeviceInput(device: device)

    session.beginConfiguration()
    defer { session.commitConfiguration() }
    session.sessionPreset = .photo
    guard session.canAddInput(input), session.canAddOutput(photoOutput),
      session.canAddOutput(videoOutput)
    else { throw cameraError("initialization_failed", "Cannot configure capture session") }
    session.addInput(input)
    session.addOutput(photoOutput)
    photoOutput.maxPhotoQualityPrioritization = .quality

    videoOutput.videoSettings = [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
    ]
    // Never queue frames: late ones are dropped by the system.
    videoOutput.alwaysDiscardsLateVideoFrames = true
    videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
    session.addOutput(videoOutput)

    // Deliver upright portrait buffers so Flutter needs no rotation.
    for output in [videoOutput, photoOutput] as [AVCaptureOutput] {
      guard let connection = output.connection(with: .video) else { continue }
      if #available(iOS 17.0, *) {
        if connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
      } else if connection.isVideoOrientationSupported {
        connection.videoOrientation = .portrait
      }
    }
    if device.position == .front, let connection = videoOutput.connection(with: .video),
      connection.isVideoMirroringSupported
    {
      connection.automaticallyAdjustsVideoMirroring = false
      connection.isVideoMirrored = true
    }
    self.device = device
    analyzer?.start()

    let id = textureId
    let cameraId = device.uniqueID
    videoQueue.async {
      self.firstFrame = { buffer in
        onFirstFrame(
          .success(
            CameraSession(
              textureId: id,
              previewWidth: Int64(CVPixelBufferGetWidth(buffer)),
              previewHeight: Int64(CVPixelBufferGetHeight(buffer)),
              rotationDegrees: 0,
              mirrored: false,
              activeBackend: .avFoundation,
              cameraId: cameraId)))
      }
    }
  }

  private func observe() {
    let center = NotificationCenter.default
    observers = [
      center.addObserver(forName: .AVCaptureSessionRuntimeError, object: session, queue: .main) {
        [weak self] note in
        guard let self = self else { return }
        let error = note.userInfo?[AVCaptureSessionErrorKey] as? AVError
        if error?.code == .mediaServicesWereReset {
          self.sessionQueue.async { self.session.startRunning() }
        } else {
          self.onError("camera_error", error?.localizedDescription ?? "Session runtime error")
        }
      },
      // AVFoundation resumes by itself when the interruption ends.
      center.addObserver(forName: .AVCaptureSessionWasInterrupted, object: session, queue: .main) {
        [weak self] note in
        let reason = note.userInfo?[AVCaptureSessionInterruptionReasonKey] as? Int
        self?.onError("interrupted", "Capture session interrupted (reason \(reason ?? 0))")
      },
    ]
  }

  /// Must be called on main.
  func close() {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    registry.unregisterTexture(textureId)
    sessionQueue.async {
      self.videoOutput.setSampleBufferDelegate(nil, queue: nil)
      if self.session.isRunning { self.session.stopRunning() }
      self.analyzer?.stop()
    }
  }

  // MARK: Frames

  func captureOutput(
    _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
    from connection: AVCaptureConnection
  ) {
    guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
    bufferLock.lock()
    latestBuffer = buffer
    bufferLock.unlock()
    firstFrame?(buffer)
    firstFrame = nil
    let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
    let analysis = analyzer?.process(buffer, timestampNs: Int64(CMTimeGetSeconds(time) * 1e9))
    DispatchQueue.main.async {
      self.registry.textureFrameAvailable(self.textureId)
      if let analysis = analysis { self.onAnalysis(analysis) }
    }
  }

  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
    bufferLock.lock()
    defer { bufferLock.unlock() }
    return latestBuffer.map { Unmanaged.passRetained($0) }
  }

  // MARK: Capture and controls

  func capabilities() throws -> CameraCapabilities {
    guard let device = device else { throw cameraError("not_initialized", "No camera") }
    let manual = device.isExposureModeSupported(.custom)
    let format = device.activeFormat
    return CameraCapabilities(
      minZoom: Double(device.minAvailableVideoZoomFactor),
      maxZoom: Double(device.maxAvailableVideoZoomFactor),
      hasFlash: device.hasFlash,
      hasTorch: device.hasTorch,
      supportsFocusPoint: device.isFocusPointOfInterestSupported,
      minExposureOffset: Double(device.minExposureTargetBias),
      maxExposureOffset: Double(device.maxExposureTargetBias),
      exposureOffsetStep: 0,
      supportsExposureLock: device.isExposureModeSupported(.locked),
      supportsWhiteBalanceLock: device.isWhiteBalanceModeSupported(.locked),
      supportsManualExposure: manual,
      minIso: manual ? Int64(format.minISO.rounded(.up)) : 0,
      maxIso: manual ? Int64(format.maxISO) : 0,
      minExposureDurationNs: manual
        ? Int64(CMTimeGetSeconds(format.minExposureDuration) * 1e9) : 0,
      maxExposureDurationNs: manual
        ? Int64(CMTimeGetSeconds(format.maxExposureDuration) * 1e9) : 0,
      supportsManualFocus: device.isLockingFocusWithCustomLensPositionSupported)
  }

  func takePicture(completion: @escaping (Result<CaptureResult, Error>) -> Void) {
    sessionQueue.async {
      let fail: (String, String) -> Void = { code, message in
        DispatchQueue.main.async { completion(.failure(cameraError(code, message))) }
      }
      guard self.session.isRunning else { return fail("not_initialized", "Camera not running") }
      guard self.inFlight == nil else { return fail("capture_in_progress", "Capture in progress") }
      let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
      settings.photoQualityPrioritization = .quality
      if self.photoOutput.supportedFlashModes.contains(self.flashMode) {
        settings.flashMode = self.flashMode
      }
      let processor = PhotoCaptureProcessor { result in
        self.sessionQueue.async { self.inFlight = nil }
        completion(result)
      }
      self.inFlight = processor
      self.photoOutput.capturePhoto(with: settings, delegate: processor)
    }
  }

  func setFlashMode(_ mode: FlashMode) {
    sessionQueue.async {
      switch mode {
      case .off: self.flashMode = .off
      case .auto: self.flashMode = .auto
      case .on: self.flashMode = .on
      }
    }
  }

  /// Locks the device for configuration and reports the outcome on main.
  func configureDevice(
    completion: @escaping (Result<Void, Error>) -> Void,
    _ change: @escaping (AVCaptureDevice) throws -> Void
  ) {
    sessionQueue.async {
      let result = Result {
        guard let device = self.device else { throw cameraError("not_initialized", "No camera") }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }
        try change(device)
      }
      DispatchQueue.main.async { completion(result) }
    }
  }
}
