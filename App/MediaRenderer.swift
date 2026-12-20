import AVFoundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers

enum MediaRenderer {
  static func render(_ plan: EditPlan, job: MediaJob, data: Data) async throws -> Data {
    try Task.checkCancellation()
    guard job.valid, job.state == .saved, job.accepts(data) else { throw MediaError.invalid }
    let result: Data
    switch job.studio {
    case .image: result = try photo(plan, data)
    case .video: result = try await movie(plan, data)
    default: result = try audio(plan, data, job.fileType)
    }
    try Task.checkCancellation()
    guard job.editedCopy.accepts(result) else { throw MediaError.invalid }
    return result
  }

  private static func photo(_ plan: EditPlan, _ data: Data) throws -> Data {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
      let bitmap = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: 4096,
        ] as CFDictionary),
      (0.25...1).contains(plan.crop), (0...3).contains(plan.rotation)
    else { throw MediaError.invalid }
    let orientations: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
    let input = CIImage(cgImage: bitmap).oriented(orientations[plan.rotation])
    let bounds = input.extent
    let region = bounds.insetBy(
      dx: bounds.width * (1 - plan.crop) / 2, dy: bounds.height * (1 - plan.crop) / 2
    ).integral
    let frame = input.cropped(to: region).applyingFilter(
      "CIColorControls",
      parameters: [
        kCIInputSaturationKey: plan.saturation, kCIInputContrastKey: plan.contrast,
        kCIInputBrightnessKey: plan.brightness,
      ])
    guard let color = CGColorSpace(name: CGColorSpace.sRGB),
      let bytes = CIContext().jpegRepresentation(of: frame, colorSpace: color)
    else { throw MediaError.invalid }
    return bytes
  }

  // Native codecs require seekable files. Keep each operation in a private protected directory.
  private static let root = FileManager.default.temporaryDirectory.appendingPathComponent(
    "OmniAI-Edits", isDirectory: true)
  static func cleanAfterExit() {
    try? FileManager.default.removeItem(at: root)
  }
  private static func scratch() throws -> URL {
    let folder = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true,
      attributes: [.protectionKey: FileProtectionType.complete])
    try VaultFile.protectDirectory(folder)
    return folder
  }

  static func waveform(_ data: Data, _ ext: String) async throws -> [Double] {
    let folder = try scratch()
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("wave." + ext)
    try data.write(to: url, options: .completeFileProtection)
    let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    guard file.length > 0, file.length <= 12_000_000, file.processingFormat.channelCount <= 2,
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096)
    else { throw MediaError.limit }
    var peaks = Array(repeating: 0.0, count: 72)
    var start = 0
    while start < file.length {
      try Task.checkCancellation()
      try file.read(into: buffer, frameCount: 4096)
      guard let samples = buffer.floatChannelData, buffer.frameLength > 0 else { break }
      for i in stride(from: 0, to: Int(buffer.frameLength), by: 8) {
        let bucket = min(71, (start + i) * 72 / Int(file.length))
        peaks[bucket] = min(1, max(peaks[bucket], abs(Double(samples[0][i]))))
      }
      start += Int(buffer.frameLength)
    }
    return peaks
  }
  private static func audio(_ plan: EditPlan, _ data: Data, _ ext: String) throws -> Data {
    let folder = try scratch()
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("source." + ext)
    try data.write(to: url, options: .completeFileProtection)
    let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
    let format = file.processingFormat
    let channels = Int(format.channelCount)
    let rate = format.sampleRate
    guard (1...2).contains(channels), (8000...96000).contains(rate), file.length > 0 else {
      throw MediaError.invalid
    }
    let range = try plan.bounds(duration: Double(file.length))
    let frames = Int(range.upperBound) - Int(range.lowerBound)
    guard frames > 0, frames <= (Studio.limit - 44) / (2 * channels),
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
    else { throw MediaError.limit }
    file.framePosition = Int64(range.lowerBound)
    try file.read(into: buffer, frameCount: AVAudioFrameCount(frames))
    guard let samples = buffer.floatChannelData, buffer.frameLength > 0 else {
      throw MediaError.invalid
    }
    let total = Int(buffer.frameLength)
    var wave = Data("RIFF".utf8)
    func append<T: FixedWidthInteger>(_ value: T) {
      withUnsafeBytes(of: value.littleEndian) { wave.append(contentsOf: $0) }
    }
    let size = total * channels * 2
    wave.reserveCapacity(44 + size)
    append(UInt32(36 + size))
    wave.append(contentsOf: "WAVEfmt ".utf8)
    append(UInt32(16))
    append(UInt16(1))
    append(UInt16(channels))
    append(UInt32(rate))
    append(UInt32(rate) * UInt32(2 * channels))
    append(UInt16(2 * channels))
    append(UInt16(16))
    wave.append(contentsOf: "data".utf8)
    append(UInt32(size))
    let fade = plan.fade * Double(total)
    for frame in 0..<total {
      if frame % 4096 == 0 { try Task.checkCancellation() }
      let envelope = fade == 0 ? 1 : min(1, Double(min(frame, total - 1 - frame)) / fade)
      for channel in 0..<channels {
        let sample = Double(samples[channel][frame]) * plan.gain * envelope
        guard sample.isFinite else { throw MediaError.invalid }
        append(Int16(max(-1, min(1, sample)) * 32767))
      }
    }
    return wave
  }

  private static func movie(_ plan: EditPlan, _ data: Data) async throws -> Data {
    let folder = try scratch()
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("source.mp4")
    let output = folder.appendingPathComponent("edit.mp4")
    try data.write(to: url, options: .completeFileProtection)
    let asset = AVURLAsset(url: url)
    let duration = try await asset.load(.duration).seconds
    guard duration <= 60 else { throw MediaError.limit }
    let bounds = try plan.bounds(duration: duration)
    let range = CMTimeRange(
      start: CMTime(seconds: bounds.lowerBound, preferredTimescale: 600),
      end: CMTime(seconds: bounds.upperBound, preferredTimescale: 600))
    let composition = AVMutableComposition()
    guard let source = try await asset.loadTracks(withMediaType: .video).first,
      let track = composition.addMutableTrack(
        withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { throw MediaError.invalid }
    track.preferredTransform = try await source.load(.preferredTransform)
    try track.insertTimeRange(range, of: source, at: .zero)
    if !plan.muted, let sound = try await asset.loadTracks(withMediaType: .audio).first,
      let audio = composition.addMutableTrack(
        withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
    {
      try audio.insertTimeRange(range, of: sound, at: .zero)
    }
    composition.scaleTimeRange(
      CMTimeRange(start: .zero, duration: range.duration),
      toDuration: CMTimeMultiplyByFloat64(range.duration, multiplier: 1 / plan.speed))
    try Task.checkCancellation()
    guard
      let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPreset1280x720)
    else { throw MediaError.invalid }
    export.fileLengthLimit = Int64(Studio.limit)
    if #available(iOS 18.0, *) {
      try await export.export(to: output, as: .mp4)
    } else {
      export.outputURL = output
      export.outputFileType = .mp4
      await export.export()
      guard export.status == .completed else { throw MediaError.invalid }
    }
    try Task.checkCancellation()
    guard let size = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize,
      size <= Studio.limit
    else { throw MediaError.limit }
    return try Data(contentsOf: output)
  }
}
