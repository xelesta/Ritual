import AVKit
import SwiftUI

struct ProgressMovie: View {
  let photos: [SkinEntry]
  let store: Store
  @State private var player: AVPlayer?
  @State private var failed = false
  @State private var url = FileManager.default.temporaryDirectory.appendingPathComponent(
    "ritual-film-" + UUID().uuidString + ".mp4")
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    NavigationStack {
      VStack(spacing: 16) {
        if let player {
          VideoPlayer(player: player).clipShape(.rect(cornerRadius: 24))
          Text("Video privado · \(photos.count) fotos").font(.headline)
          Text("Se elimina al cerrar. Si lo compartes, la copia queda fuera de Ritual.").font(
            .footnote)
          ShareLink(item: url) { Label("Compartir video", systemImage: "square.and.arrow.up") }
            .buttonStyle(.glass)
        } else if failed {
          Text("No se pudo crear el video. Revisa el espacio disponible y vuelve a intentar.")
        } else {
          ProgressView("Preparando tu video en el iPhone…")
        }
      }.padding().background(Atmosphere()).navigationTitle("Mi evolución")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Cerrar") { dismiss() } }
    }.task {
      do {
        try await render()
        try Task.checkCancellation()
        let movie = AVPlayer(url: url)
        movie.allowsExternalPlayback = false
        player = movie
        movie.play()
      } catch {
        failed = true
        try? FileManager.default.removeItem(at: url)
      }
    }.onDisappear {
      player?.pause()
      player = nil
      try? FileManager.default.removeItem(at: url)
    }
  }
  @MainActor private func render() async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    let settings: [String: Any] = [
      AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 720, AVVideoHeightKey: 960,
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    let adapter = AVAssetWriterInputPixelBufferAdaptor(
      assetWriterInput: input,
      sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: 720, kCVPixelBufferHeightKey as String: 960,
      ])
    guard writer.canAdd(input) else { throw Problem.unavailable }
    writer.add(input)
    guard writer.startWriting() else { throw Problem.unavailable }
    defer { if writer.status == .writing { writer.cancelWriting() } }
    try FileManager.default.setAttributes(
      [.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
    writer.startSession(atSourceTime: .zero)
    guard let pool = adapter.pixelBufferPool else { throw Problem.unavailable }
    for (i, photo) in photos.enumerated() {
      try Task.checkCancellation()
      let deadline = Date().addingTimeInterval(10)
      while !input.isReadyForMoreMediaData {
        guard writer.status == .writing, Date() < deadline else { throw Problem.unavailable }
        try await Task.sleep(for: .milliseconds(20))
      }
      let buffer: CVPixelBuffer = try autoreleasepool {
        var frame: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &frame) == kCVReturnSuccess, let frame,
          let bytes = try store.db?.read(photo.key), let image = UIImage(data: bytes)
        else { throw Problem.unavailable }
        CVPixelBufferLockBaseAddress(frame, [])
        defer { CVPixelBufferUnlockBaseAddress(frame, []) }
        guard
          let ctx = CGContext(
            data: CVPixelBufferGetBaseAddress(frame), width: 720, height: 960, bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(frame), space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
              | CGImageAlphaInfo.premultipliedFirst.rawValue)
        else { throw Problem.unavailable }
        ctx.setFillColor(UIColor.black.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: 720, height: 960))
        ctx.translateBy(x: 0, y: 960)
        ctx.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(ctx)
        let scale = min(720 / image.size.width, 892 / image.size.height)
        let w = image.size.width * scale
        let h = image.size.height * scale
        image.draw(in: CGRect(x: (720 - w) / 2, y: (892 - h) / 2, width: w, height: h))
        let date = photo.date.formatted(date: .abbreviated, time: .omitted)
        (date as NSString).draw(
          at: CGPoint(x: 24, y: 902),
          withAttributes: [
            .font: UIFont.systemFont(ofSize: 28, weight: .medium), .foregroundColor: UIColor.white,
          ])
        UIGraphicsPopContext()
        return frame
      }
      // Append after releasing the CPU lock.
      guard adapter.append(buffer, withPresentationTime: CMTime(value: Int64(i), timescale: 1))
      else { throw Problem.unavailable }
      await Task.yield()
    }
    writer.endSession(atSourceTime: CMTime(value: Int64(photos.count), timescale: 1))
    input.markAsFinished()
    await writer.finishWriting()
    guard writer.status == .completed else { throw Problem.unavailable }
  }
}
