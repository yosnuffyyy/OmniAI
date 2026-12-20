import AVKit
import SwiftUI
import UniformTypeIdentifiers

private struct MediaDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.data] }
  let data: Data
  init(data: Data) { self.data = data }
  init(configuration: ReadConfiguration) throws { throw MediaError.invalid }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: data)
  }
}

// Serve bounded MP4 bytes to AVFoundation without an unencrypted cache file.
private final class ClipSource: NSObject, AVAssetResourceLoaderDelegate {
  let bytes: Data
  init(_ bytes: Data) { self.bytes = bytes }
  func resourceLoader(
    _ resourceLoader: AVAssetResourceLoader,
    shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest
  ) -> Bool {
    if let info = request.contentInformationRequest {
      info.contentType = UTType.mpeg4Movie.identifier
      info.contentLength = Int64(bytes.count)
      info.isByteRangeAccessSupported = true
    }
    if let range = request.dataRequest {
      let offset = Int(range.currentOffset)
      guard offset >= 0, offset <= bytes.count, range.requestedLength >= 0 else { return false }
      let count =
        range.requestsAllDataToEndOfResource
        ? bytes.count - offset : min(bytes.count - offset, range.requestedLength)
      range.respond(with: bytes.subdata(in: offset..<(offset + count)))
    }
    request.finishLoading()
    return true
  }
}

struct MediaPreview: View {
  let job: MediaJob
  private var studio: Studio { job.studio }
  @State private var editing = false
  var allowEditing = true
  let data: Data
  @State private var audio: AVAudioPlayer?
  @State private var video: AVPlayer?
  @State private var source: ClipSource?
  @State private var image: UIImage?
  @State private var exporting = false
  @State private var loop = false
  @State private var message = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if let image {
        Image(uiImage: image).resizable().scaledToFit().clipShape(
          RoundedRectangle(cornerRadius: 16)
        ).accessibilityLabel("Generated image")
      }
      if let video { VideoPlayer(player: video).frame(height: 260) }
      if let audio {
        Toggle("Loop", isOn: $loop)
        HStack {
          Button("Play", systemImage: "play.fill") {
            audio.numberOfLoops = loop ? -1 : 0
            audio.currentTime = 0
            if !audio.play() { message = "Playback unavailable." }
          }
          Button("Stop", systemImage: "stop.fill") { audio.stop() }
        }.buttonStyle(.bordered)
          .onChange(of: loop) { _, on in audio.numberOfLoops = on ? -1 : 0 }
      }
      if image != nil || video != nil || audio != nil {
        if allowEditing {
          Button("Edit media", systemImage: "slider.horizontal.3") {
            audio?.stop()
            video?.pause()
            editing = true
          }
        }
        Button("Export unencrypted copy", systemImage: "square.and.arrow.up") { exporting = true }
      }
      if !message.isEmpty { Text(message) }
    }.sheet(isPresented: $editing) { MediaEditor(job: job, data: data) }.onAppear { prepare() }
      .onDisappear {
        audio?.stop()
        video?.pause()
        video = nil
        source = nil
        audio = nil
        image = nil
      }
      .fileExporter(
        isPresented: $exporting, document: MediaDocument(data: data),
        contentType: UTType(filenameExtension: job.fileType) ?? .data,
        defaultFilename: "OmniAI-" + studio.rawValue
      ) { result in
        if case .failure = result { message = "Export failed." }
      }
  }
  private func prepare() {
    message = "Preview unavailable."
    guard job.accepts(data) else { return }
    switch studio {
    case .image:
      guard let input = CGImageSourceCreateWithData(data as CFData, nil),
        let thumb = CGImageSourceCreateThumbnailAtIndex(
          input, 0,
          [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1536,
          ] as CFDictionary)
      else { return }
      image = UIImage(cgImage: thumb)
    case .video:
      guard let url = URL(string: "omni-clip://local/preview.mp4") else { return }
      let asset = AVURLAsset(url: url)
      let loader = ClipSource(data)
      asset.resourceLoader.setDelegate(loader, queue: .main)
      source = loader
      video = AVPlayer(playerItem: AVPlayerItem(asset: asset))
    default:
      guard let player = try? AVAudioPlayer(data: data), player.prepareToPlay() else { return }
      audio = player
    }
    message = ""
  }
}
