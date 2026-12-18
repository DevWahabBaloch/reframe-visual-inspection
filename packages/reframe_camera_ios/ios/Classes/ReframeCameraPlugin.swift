import AVFoundation
import Flutter

/// Owns at most one camera engine at a time.
public final class ReframeCameraPlugin: NSObject, FlutterPlugin, CameraHostApi {
  private let registry: FlutterTextureRegistry
  private let flutter: CameraFlutterApi
  private var engine: CameraEngine?
  private let aligner = Aligner()
  private let loader = DispatchQueue(label: "dev.reframe.camera.reference")

  private init(registrar: FlutterPluginRegistrar) {
    registry = registrar.textures()
    flutter = CameraFlutterApi(binaryMessenger: registrar.messenger())
    super.init()
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let plugin = ReframeCameraPlugin(registrar: registrar)
    CameraHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: plugin)
    registrar.publish(plugin)
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    release()
    CameraHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: nil)
  }

  private func release() {
    engine?.close()
    engine = nil
    aligner.clear()
  }

  private func requireEngine() throws -> CameraEngine {
    guard let engine = engine else { throw cameraError("not_initialized", "No camera") }
    return engine
  }

  func requestPermission(completion: @escaping (Result<Bool, Error>) -> Void) {
    AVCaptureDevice.requestAccess(for: .video) { granted in
      DispatchQueue.main.async { completion(.success(granted)) }
    }
  }

  func availableCameras() throws -> [CameraDescription] {
    CameraEngine.devices().map {
      CameraDescription(
        id: $0.uniqueID,
        lensDirection: $0.position == .front ? .front : .back,
        // Buffers are delivered upright, and focal length is only known per photo.
        sensorOrientation: 90,
        focalLengthsMm: [])
    }
  }

  func initialize(
    configuration: CameraConfiguration,
    completion: @escaping (Result<CameraSession, Error>) -> Void
  ) {
    if configuration.backend == .cameraX || configuration.backend == .camera2 {
      return completion(
        .failure(cameraError("unsupported", "CameraX and Camera2 are Android only")))
    }
    guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
      return completion(.failure(cameraError("permission_denied", "Camera access denied")))
    }
    release()
    let engine = CameraEngine(
      registry: registry, analyze: configuration.enableAnalysis, aligner: aligner,
      onAnalysis: { [weak self] in self?.flutter.onFrameAnalysis(analysis: $0) { _ in } },
      onError: { [weak self] in self?.flutter.onCameraError(code: $0, message: $1) { _ in } })
    self.engine = engine
    engine.open(position: configuration.lensDirection == .front ? .front : .back) {
      [weak self] result in
      if case .failure = result, self?.engine === engine { self?.release() }
      completion(result)
    }
  }

  func capabilities() throws -> CameraCapabilities {
    try requireEngine().capabilities()
  }

  func takePicture(completion: @escaping (Result<CaptureResult, Error>) -> Void) {
    do { try requireEngine().takePicture(completion: completion) } catch {
      completion(.failure(error))
    }
  }

  private func configure(
    _ completion: @escaping (Result<Void, Error>) -> Void,
    _ change: @escaping (AVCaptureDevice) throws -> Void
  ) {
    do { try requireEngine().configureDevice(completion: completion, change) } catch {
      completion(.failure(error))
    }
  }

  private func require(_ supported: Bool) throws {
    if !supported {
      throw cameraError("unsupported", "This camera does not support that control")
    }
  }

  func setZoom(ratio: Double, completion: @escaping (Result<Void, Error>) -> Void) {
    configure(completion) { device in
      device.videoZoomFactor = min(
        max(CGFloat(ratio), device.minAvailableVideoZoomFactor),
        device.maxAvailableVideoZoomFactor)
    }
  }

  func setTorch(enabled: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
    configure(completion) { device in
      try self.require(device.hasTorch && device.isTorchAvailable)
      device.torchMode = enabled ? .on : .off
    }
  }

  func setFlashMode(mode: FlashMode) throws {
    try requireEngine().setFlashMode(mode)
  }

  func setExposureOffset(ev: Double, completion: @escaping (Result<Void, Error>) -> Void) {
    configure(completion) { device in
      device.setExposureTargetBias(
        min(max(Float(ev), device.minExposureTargetBias), device.maxExposureTargetBias))
    }
  }

  func setFocusPoint(x: Double, y: Double, completion: @escaping (Result<Void, Error>) -> Void) {
    configure(completion) { device in
      try self.require(device.isFocusPointOfInterestSupported)
      // Points of interest are in the landscape sensor space.
      let point =
        device.position == .front ? CGPoint(x: y, y: x) : CGPoint(x: y, y: 1 - x)
      device.focusPointOfInterest = point
      if device.isFocusModeSupported(.autoFocus) { device.focusMode = .autoFocus }
      if device.isExposurePointOfInterestSupported {
        device.exposurePointOfInterest = point
        if device.isExposureModeSupported(.continuousAutoExposure),
          device.exposureMode != .custom
        {
          device.exposureMode = .continuousAutoExposure
        }
      }
    }
  }

  func setExposureLock(locked: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
    configure(completion) { device in
      let mode: AVCaptureDevice.ExposureMode = locked ? .locked : .continuousAutoExposure
      try self.require(device.isExposureModeSupported(mode))
      device.exposureMode = mode
    }
  }

  func setWhiteBalanceLock(locked: Bool, completion: @escaping (Result<Void, Error>) -> Void) {
    configure(completion) { device in
      let mode: AVCaptureDevice.WhiteBalanceMode =
        locked ? .locked : .continuousAutoWhiteBalance
      try self.require(device.isWhiteBalanceModeSupported(mode))
      device.whiteBalanceMode = mode
    }
  }

  func setManualExposure(
    iso: Int64?, durationNs: Int64?, completion: @escaping (Result<Void, Error>) -> Void
  ) {
    configure(completion) { device in
      guard let iso = iso, let durationNs = durationNs else {
        try self.require(device.isExposureModeSupported(.continuousAutoExposure))
        device.exposureMode = .continuousAutoExposure
        return
      }
      try self.require(device.isExposureModeSupported(.custom))
      let format = device.activeFormat
      let requested = CMTime(value: durationNs, timescale: 1_000_000_000)
      let duration = CMTimeMaximum(
        format.minExposureDuration, CMTimeMinimum(requested, format.maxExposureDuration))
      device.setExposureModeCustom(
        duration: duration, iso: min(max(Float(iso), format.minISO), format.maxISO))
    }
  }

  func setFocusDistance(position: Double?, completion: @escaping (Result<Void, Error>) -> Void) {
    configure(completion) { device in
      guard let position = position else {
        try self.require(device.isFocusModeSupported(.continuousAutoFocus))
        device.focusMode = .continuousAutoFocus
        return
      }
      try self.require(device.isLockingFocusWithCustomLensPositionSupported)
      // AVFoundation: 0 is closest, 1 is farthest. Our contract is the reverse.
      device.setFocusModeLocked(lensPosition: 1 - Float(min(max(position, 0), 1)))
    }
  }

  func setReference(path: String, completion: @escaping (Result<Int64, Error>) -> Void) {
    do { _ = try requireEngine() } catch { return completion(.failure(error)) }
    loader.async {
      let count = self.aligner.setReference(path: path)
      DispatchQueue.main.async {
        completion(
          count > 0
            ? .success(Int64(count))
            : .failure(cameraError("reference_unusable", "Not enough detail to align to")))
      }
    }
  }

  func compareGrowth(
    referencePath: String, currentPath: String, changeImagePath: String?,
    completion: @escaping (Result<GrowthReading, Error>) -> Void
  ) {
    loader.async {
      let reading = Growth.compare(
        reference: referencePath, current: currentPath, changePath: changeImagePath)
      DispatchQueue.main.async {
        completion(
          reading.map { .success($0) }
            ?? .failure(cameraError("unreadable_photo", "A photo could not be read")))
      }
    }
  }

  func clearReference() throws {
    aligner.clear()
  }

  func dispose(completion: @escaping (Result<Void, Error>) -> Void) {
    release()
    completion(.success(()))
  }
}
