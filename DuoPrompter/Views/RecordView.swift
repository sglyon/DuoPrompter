import AVFoundation
import AVKit
import SwiftUI

struct RecordView: View {
    let script: Script

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var engine = PrompterEngine()
    @State private var camera = CameraController()
    @State private var follower = VoiceFollower()
    @State private var outerAvailable = false
    @State private var showSettings = false
    @State private var shareURL: URL?
    @FocusState private var focused: Bool

    @AppStorage(PrefKey.cameraMode) private var cameraModeRaw = CameraMode.rearWithOuterDisplay.rawValue
    @AppStorage(PrefKey.wpm) private var wpm: Double = 150
    @AppStorage(PrefKey.fontSize) private var fontSize: Double = 34
    @AppStorage(PrefKey.outerFontSize) private var outerFontSize: Double = 30
    @AppStorage(PrefKey.mirror) private var mirror = false
    @AppStorage(PrefKey.readingLine) private var readingLine: Double = 0.3
    @AppStorage(PrefKey.countdown) private var countdownSeconds = 3
    @AppStorage(PrefKey.use4K) private var use4K = true
    @AppStorage(PrefKey.saveToPhotos) private var saveToPhotos = true
    @AppStorage(PrefKey.followVoice) private var followVoice = true

    private var mode: CameraMode { CameraMode(rawValue: cameraModeRaw) ?? .front }
    private var position: AVCaptureDevice.Position { mode == .front ? .front : .back }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            content
            overlayControls
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        // Outer display: only meaningful in rear-camera mode.
        .outerDisplayPrompter(enabled: mode == .rearWithOuterDisplay, onAvailabilityChange: { available in
            if outerAvailable && !available && engine.isRunning { engine.pause() }
            outerAvailable = available
        }) {
            OuterPrompterView(text: script.body, engine: engine, fontSize: outerFontSize,
                              readingLine: readingLine, mirrored: mirror, isRecording: camera.isRecording)
        }
        // Volume buttons / Camera Control: primary = start take or pause/resume, secondary = back 10 words.
        .onCameraCaptureEvent { event in
            if event.phase == .ended { primaryAction() }
        } secondaryAction: { event in
            if event.phase == .ended { engine.jump(words: -10) }
        }
        // Bluetooth keyboards and page-turner remotes.
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.space, .return]) { _ in primaryAction(); return .handled }
        .onKeyPress(.upArrow) { engine.nudgeSpeed(10); wpm = engine.wpm; return .handled }
        .onKeyPress(.downArrow) { engine.nudgeSpeed(-10); wpm = engine.wpm; return .handled }
        .onKeyPress(keys: [.leftArrow, .pageUp]) { _ in engine.jump(words: -15); return .handled }
        .onKeyPress(keys: [.rightArrow, .pageDown]) { _ in engine.jump(words: 15); return .handled }
        .onKeyPress(.escape) { stopTake(); return .handled }
        .task {
            engine.load(script)
            engine.wpm = wpm
            camera.saveToPhotos = saveToPhotos
            focused = true
            UIApplication.shared.isIdleTimerDisabled = true
            camera.onAudioSample = follower.audio.append
            await camera.start(position: position, prefer4K: use4K)
            await setFollowing(followVoice)
        }
        .onDisappear {
            follower.stop()
            engine.stop()
            camera.stopSession()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: wpm) { engine.wpm = wpm }
        .onChange(of: followVoice) { Task { await setFollowing(followVoice) } }
        .onChange(of: saveToPhotos) { camera.saveToPhotos = saveToPhotos }
        .onChange(of: cameraModeRaw) { camera.switchCamera(to: position, prefer4K: use4K) }
        .onChange(of: use4K) { camera.switchCamera(to: position, prefer4K: use4K) }
        .onChange(of: scenePhase) { if scenePhase != .active { stopTake() } }
        .sheet(isPresented: $showSettings) { RecordSettingsSheet(disableCameraChanges: camera.isRecording) }
        .sheet(item: $shareURL) { url in ShareSheet(items: [url]) }
    }

    // MARK: Layout

    @ViewBuilder
    private var content: some View {
        switch camera.status {
        case .denied:
            ContentUnavailableView("Camera access needed", systemImage: "video.slash",
                                   description: Text("Allow camera and microphone in Settings."))
        case .failed(let msg):
            ContentUnavailableView("Camera unavailable", systemImage: "exclamationmark.triangle", description: Text(msg))
        default:
            if mode == .front {
                // Script fills the top of the screen, right under the lens, so your eyes stay close to it.
                VStack(spacing: 0) {
                    PrompterTextView(text: script.body, engine: engine, fontSize: fontSize,
                                     mirrored: mirror, readingLine: readingLine)
                        .onTapGesture { engine.toggle() }
                    CameraPreview(session: camera.session, device: camera.currentDevice)
                        .frame(height: 180)
                }
                .ignoresSafeArea(edges: .top)
            } else {
                // Inner display is for the operator: big preview plus a small copy of the script.
                VStack(spacing: 0) {
                    CameraPreview(session: camera.session, device: camera.currentDevice)
                    PrompterTextView(text: script.body, engine: engine, fontSize: 20,
                                     mirrored: false, readingLine: 0.35)
                        .frame(height: 160)
                        .onTapGesture { engine.toggle() }
                }
            }
        }
    }

    private var overlayControls: some View {
        VStack {
            HStack(alignment: .top) {
                Button { dismiss() } label: { Image(systemName: "xmark").padding(10) }
                    .disabled(camera.isRecording)
                Spacer()
                statusPill
                Spacer()
                Button { showSettings = true } label: { Image(systemName: "slider.horizontal.3").padding(10) }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .padding(.horizontal)

            Spacer()

            HStack(spacing: 22) {
                Button { engine.reset() } label: { Image(systemName: "backward.end.fill") }
                    .disabled(camera.isRecording)
                Button { engine.nudgeSpeed(-10); wpm = engine.wpm } label: { Image(systemName: "tortoise.fill") }
                Button(action: recordTapped) {
                    ZStack {
                        Circle().stroke(.white, lineWidth: 4).frame(width: 72, height: 72)
                        RoundedRectangle(cornerRadius: camera.isRecording ? 6 : 30)
                            .fill(.red)
                            .frame(width: camera.isRecording ? 28 : 60, height: camera.isRecording ? 28 : 60)
                    }
                    .animation(.snappy, value: camera.isRecording)
                }
                .accessibilityLabel(camera.isRecording ? "Stop recording" : "Start recording")
                Button { engine.nudgeSpeed(10); wpm = engine.wpm } label: { Image(systemName: "hare.fill") }
                Button { engine.toggle() } label: {
                    Image(systemName: engine.isRunning ? "pause.fill" : "play.fill")
                }
            }
            .font(.title2)
            .foregroundStyle(.white)
            .padding(.vertical, 12)
            .padding(.horizontal, 20)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.bottom, mode == .front ? 190 : 170)
        }
    }

    private var statusPill: some View {
        VStack(spacing: 4) {
            Text("\(engine.spokenWord != nil ? "Following your voice" : "\(Int(engine.wpm)) wpm") · \(Int(engine.progress * 100))%")
                .font(.caption.monospacedDigit().bold())
            if followVoice, follower.state == .denied || follower.state == .unavailable {
                Text(follower.state == .denied ? "Speech recognition not allowed — scrolling at fixed speed"
                                               : "Speech recognition unavailable — scrolling at fixed speed")
                    .font(.caption2).foregroundStyle(.yellow)
            }
            if mode == .rearWithOuterDisplay {
                Label(outerAvailable ? "Outer screen live" : "Outer screen off — open flat & start camera",
                      systemImage: outerAvailable ? "checkmark.circle.fill" : "exclamationmark.circle")
                    .font(.caption2)
                    .foregroundStyle(outerAvailable ? .green : .yellow)
            }
            if let msg = camera.message {
                Text(msg).font(.caption2).foregroundStyle(.secondary)
                    .onTapGesture { if let url = camera.lastSavedURL { shareURL = url } }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Actions

    /// Voice mode starts from the word currently on the reading line; falls back to fixed speed if speech isn't allowed.
    private func setFollowing(_ on: Bool) async {
        follower.stop()
        guard on else { engine.spokenWord = nil; return }
        engine.spokenWord = Int(engine.progress * Double(engine.totalWords))
        await follower.start(script: script.body, engine: engine)
        if follower.state != .listening { engine.spokenWord = nil }
    }

    private func primaryAction() {
        if camera.isRecording { engine.toggle() } else if engine.countdown == nil { recordTapped() }
    }

    private func recordTapped() {
        if camera.isRecording || engine.countdown != nil {
            stopTake()
        } else {
            camera.message = nil
            engine.runCountdown(from: countdownSeconds) {
                camera.startRecording()
                engine.start()
            }
        }
    }

    private func stopTake() {
        engine.stop()
        if camera.isRecording { camera.stopRecording() }
    }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
