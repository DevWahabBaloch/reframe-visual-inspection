import AVFoundation
import ImageIO

/// One per capture. Writes the encoder's bytes to disk untouched.
final class PhotoCaptureProcessor: NSObject, AVCapturePhotoCaptureDelegate {
  private let completion: (Result<CaptureResult, Error>) -> Void
  private let startedAt = Int64(Date().timeIntervalSince1970 * 1000)
  private var result: Result<CaptureResult, Error>?

  init(completion: @escaping (Result<CaptureResult, Error>) -> Void) {
    self.completion = completion
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?
  ) {
    result = Result {
      if let error = error { throw error }
      guard let data = photo.fileDataRepresentation() else {
        throw cameraError("capture_failed", "No image data")
      }
      return try write(data, metadata: photo.metadata)
    }
  }

  func photoOutput(
    _ output: AVCapturePhotoOutput,
    didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?
  ) {
    let outcome =
      result
      ?? .failure(
        cameraError("capture_failed", error?.localizedDescription ?? "Capture was interrupted"))
    DispatchQueue.main.async { self.completion(outcome) }
  }

  private func write(_ data: Data, metadata: [String: Any]) throws -> CaptureResult {
    let directory = try FileManager.default
      .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
      .appendingPathComponent("reframe_captures", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appendingPathComponent("\(UUID().uuidString).jpg")
    try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])

    let exif = metadata[kCGImagePropertyExifDictionary as String] as? [String: Any] ?? [:]
    var width = 0
    var height = 0
    if let source = CGImageSourceCreateWithData(data as CFData, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
    {
      width = properties[kCGImagePropertyPixelWidth as String] as? Int ?? 0
      height = properties[kCGImagePropertyPixelHeight as String] as? Int ?? 0
      let orientation = properties[kCGImagePropertyOrientation as String] as? Int ?? 1
      if orientation >= 5 { swap(&width, &height) }
    }
    let iso = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first
    let exposure = exif[kCGImagePropertyExifExposureTime as String] as? Double
    return CaptureResult(
      path: url.path,
      width: Int64(width),
      height: Int64(height),
      capturedAtEpochMs: startedAt,
      iso: iso?.int64Value,
      exposureDurationNs: exposure.map { Int64($0 * 1e9) },
      focalLengthMm: exif[kCGImagePropertyExifFocalLength as String] as? Double,
      aperture: exif[kCGImagePropertyExifFNumber as String] as? Double)
  }
}
