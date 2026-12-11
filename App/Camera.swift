import AVFoundation
import ImageIO
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

final class Capture: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable
{
  let session = AVCaptureSession()
  private let queue = DispatchQueue(label: "raft.camera")
  private let output = AVCapturePhotoOutput()
  private var looking: AVCaptureDevice.Position = .back
  @Published var ready = false
  @Published var issue = ""
  var onImage: ((Data, Date) -> Void)?
  private var captured = Date()
  func start() {
    Task {
      let granted = await AVCaptureDevice.requestAccess(for: .video)
      guard granted else {
        await MainActor.run { self.issue = "Allow camera access in Settings to snap a workout." }
        return
      }
      queue.async {
        self.configure()
        if !self.session.inputs.isEmpty { self.session.startRunning() }
      }
    }
  }
  private func configure() {
    session.beginConfiguration()
    session.sessionPreset = .photo
    defer { session.commitConfiguration() }
    guard
      let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: looking),
      let input = try? AVCaptureDeviceInput(device: device)
    else {
      DispatchQueue.main.async { self.issue = "A camera is unavailable." }
      return
    }
    session.inputs.forEach { session.removeInput($0) }
    if session.canAddInput(input) { session.addInput(input) }
    if session.outputs.isEmpty && session.canAddOutput(output) { session.addOutput(output) }
    if let c = output.connection(with: .video), c.isVideoRotationAngleSupported(90) {
      c.videoRotationAngle = 90
    }
    DispatchQueue.main.async {
      self.ready = true
      self.issue = ""
    }
  }
  func flip() {
    queue.async {
      self.looking = self.looking == .back ? .front : .back
      self.configure()
    }
  }
  func stop() { queue.async { if self.session.isRunning { self.session.stopRunning() } } }
  func snap() {
    guard ready else { return }
    ready = false
    queue.async {
      self.captured = Date()
      self.output.capturePhoto(with: .init(), delegate: self)
    }
  }
  func photoOutput(
    _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?
  ) {
    let stamp = captured
    let data = photo.fileDataRepresentation()
    DispatchQueue.main.async {
      self.ready = true
      guard error == nil, let data else {
        self.issue = "Try taking your photo again."
        return
      }
      self.onImage?(data, stamp)
    }
  }
  static func sanitize(_ original: Data) throws -> Data {
    guard let src = CGImageSourceCreateWithData(original as CFData, nil),
      let thumb = CGImageSourceCreateThumbnailAtIndex(
        src, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: 1600,
        ] as CFDictionary), let data = UIImage(cgImage: thumb).jpegData(compressionQuality: 0.78)
    else { throw AppIssue("Could not prepare this photo.") }
    return data
  }
}
private final class PreviewSurface: UIView {
  override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
}
private struct Viewfinder: UIViewRepresentable {
  let session: AVCaptureSession
  func makeUIView(context: Context) -> UIView {
    let v = PreviewSurface()
    let l = v.layer as! AVCaptureVideoPreviewLayer
    l.session = session
    l.videoGravity = .resizeAspectFill
    return v
  }
  func updateUIView(_ uiView: UIView, context: Context) {}
}
struct CameraScreen: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @StateObject private var capture = Capture()
  @State private var caption = ""
  @State private var retro = false
  @State private var picker: PhotosPickerItem?
  @State private var past = Date()
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var shutter = Date.distantPast
  @State private var working = false
  @State private var note = ""
  var body: some View {
    ZStack {
      Color.black.ignoresSafeArea()
      if SettingsKey.local {
        WaterScene(forceDay: true).ignoresSafeArea()
        Text("Simulator camera").font(.caption.bold()).padding(10).background(
          .black.opacity(0.5), in: Capsule())
      } else {
        Viewfinder(session: capture.session).ignoresSafeArea()
      }
      VStack {
        HStack {
          Button {
            store.sheet = nil
          } label: {
            Image(systemName: "xmark").padding(11).background(.black.opacity(0.4), in: Circle())
          }.accessibilityLabel("Close camera")
          Spacer()
          Button("Forgot to snap?") { retro = true }.padding(9).background(
            .black.opacity(0.4), in: Capsule())
        }
        Spacer()
        if !capture.issue.isEmpty && !SettingsKey.local {
          Text(capture.issue)
          Link("Open settings", destination: URL(string: UIApplication.openSettingsURLString)!)
        }
        if !note.isEmpty { Text(note) }
        TextField("Add a caption", text: $caption).padding(12).background(
          .black.opacity(0.55), in: Capsule()
        ).submitLabel(.done)
        HStack {
          Color.clear.frame(width: 44, height: 1)
          Spacer()
          Button {
            shutter = Date()
            if !reduced { Tactile.tick() }
            if SettingsKey.local {
              if let data = UIImage(named: "otter-1-happy")?.jpegData(compressionQuality: 0.9) {
                finish(data, Date(), false)
              }
            } else {
              capture.snap()
            }
          } label: {
            Circle().fill(.white).frame(width: 66, height: 66).padding(4).overlay(
              Circle().stroke(.white, lineWidth: 3))
          }.accessibilityLabel("Take workout photo").disabled(
            working || (!capture.ready && !SettingsKey.local))
          Spacer()
          Button {
            capture.flip()
          } label: {
            Image(systemName: "camera.rotate.fill").font(.title2).frame(width: 44, height: 44)
          }.accessibilityLabel("Switch camera")
        }.padding(.top, 8)
      }.padding(20).foregroundStyle(.white)
      if !reduced {
        TimelineView(.animation) { frame in
          let t = frame.date.timeIntervalSince(shutter) / 0.12
          Color.white.opacity(max(0, 0.6 * (1 - abs(2 * t - 1))))
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
      }
    }.onAppear {
      capture.onImage = { d, t in finish(d, t, false) }
      if !SettingsKey.local { capture.start() }
    }.onDisappear { capture.stop() }
      .sheet(isPresented: $retro) {
        NavigationStack {
          Form {
            Section("Once per week") {
              Text("Log a workout from the last 24 hours. Your partner will see a catch-up badge.")
              DatePicker(
                "Workout time", selection: $past, in: Date().addingTimeInterval(-86400)...Date())
              PhotosPicker(selection: $picker, matching: .images) {
                Label("Choose workout photo", systemImage: "photo")
              }
            }
          }.navigationTitle("Forgot to snap?").toolbar { Button("Cancel") { retro = false } }
        }.presentationDetents([.medium])
      }
      .onChange(of: picker) { _, new in
        guard let new else { return }
        Task {
          do {
            guard let data = try await new.loadTransferable(type: Data.self) else {
              throw AppIssue("Could not load the photo.")
            }
            retro = false
            finish(data, past, true)
          } catch { note = error.localizedDescription }
        }
      }
  }
  func finish(_ data: Data, _ time: Date, _ backfill: Bool) {
    working = true
    if backfill { shutter = Date() }
    Task {
      do {
        let bytes = try await Task.detached { try Capture.sanitize(data) }.value
        let remaining = 0.12 - Date().timeIntervalSince(shutter)
        if remaining > 0 { try await Task.sleep(for: .seconds(remaining)) }
        try store.submit(
          jpeg: bytes, caption: String(caption.prefix(140)), date: time, catchup: backfill,
          shutter: shutter)
      } catch { note = error.localizedDescription }
      working = false
    }
  }
}
