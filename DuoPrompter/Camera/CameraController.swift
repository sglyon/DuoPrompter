import AVFoundation
import Observation
import Photos
import UIKit

/// Thin wrapper over AVCaptureSession: one video input, one audio input, movie file output.
@Observable
final class CameraController: NSObject {
    enum Status: Equatable { case idle, running, denied, failed(String) }

    private(set) var status: Status = .idle
    private(set) var isRecording = false
    private(set) var lastSavedURL: URL?
    private(set) var currentDevice: AVCaptureDevice?
    var message: String?

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let queue = DispatchQueue(label: "camera.session")
    @ObservationIgnored private let movieOutput = AVCaptureMovieFileOutput()
    @ObservationIgnored private var videoInput: AVCaptureDeviceInput?
    @ObservationIgnored private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored var saveToPhotos = true
    @ObservationIgnored private let audioOutput = AVCaptureAudioDataOutput()
    @ObservationIgnored private let audioQueue = DispatchQueue(label: "camera.audio")
    /// Mic buffers for speech recognition, called on a background queue. Set before `start`.
    @ObservationIgnored var onAudioSample: ((CMSampleBuffer) -> Void)?

    // MARK: Permissions + configuration

    func start(position: AVCaptureDevice.Position, prefer4K: Bool) async {
        guard await Self.requestAccess(.video), await Self.requestAccess(.audio) else {
            status = .denied
            return
        }
        queue.async { [self] in
            configure(position: position, prefer4K: prefer4K)
            if !session.isRunning { session.startRunning() }
            let ok = session.isRunning
            DispatchQueue.main.async { if case .failed = self.status {} else { self.status = ok ? .running : .failed("Camera did not start") } }
        }
    }

    func stopSession() {
        queue.async { [self] in
            if movieOutput.isRecording { movieOutput.stopRecording() }
            if session.isRunning { session.stopRunning() }
            DispatchQueue.main.async { self.status = .idle }
        }
    }

    func switchCamera(to position: AVCaptureDevice.Position, prefer4K: Bool) {
        guard !isRecording else { return }
        queue.async { [self] in configure(position: position, prefer4K: prefer4K) }
    }

    private static func requestAccess(_ type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: type)
        default: return false
        }
    }

    /// Runs on `queue`.
    private func configure(position: AVCaptureDevice.Position, prefer4K: Bool) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        if let videoInput { session.removeInput(videoInput) }

        let device = Self.bestCamera(position: position)
        guard let device, let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else {
            DispatchQueue.main.async { self.status = .failed("No \(position == .back ? "rear" : "front") camera") }
            return
        }
        session.addInput(input)
        videoInput = input

        if !session.inputs.contains(where: { ($0 as? AVCaptureDeviceInput)?.device.hasMediaType(.audio) == true }),
           let mic = AVCaptureDevice.default(for: .audio),
           let micInput = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(micInput) {
            session.addInput(micInput)
        }

        if !session.outputs.contains(movieOutput), session.canAddOutput(movieOutput) {
            session.addOutput(movieOutput)
        }
        // Since iOS 16 an audio data output runs alongside the movie file output (AVCaptureSession.h).
        if !session.outputs.contains(audioOutput), session.canAddOutput(audioOutput) {
            audioOutput.setSampleBufferDelegate(self, queue: audioQueue)
            session.addOutput(audioOutput)
        }

        if prefer4K, session.canSetSessionPreset(.hd4K3840x2160) {
            session.sessionPreset = .hd4K3840x2160
        } else if session.canSetSessionPreset(.hd1920x1080) {
            session.sessionPreset = .hd1920x1080
        } else {
            session.sessionPreset = .high
        }

        if let conn = movieOutput.connection(with: .video) {
            if conn.isVideoStabilizationSupported { conn.preferredVideoStabilizationMode = .auto }
            if conn.isVideoMirroringSupported {
                // Recorded file is never mirrored; viewers should see you the right way round.
                conn.automaticallyAdjustsVideoMirroring = false
                conn.isVideoMirrored = false
            }
        }

        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        DispatchQueue.main.async {
            self.rotationCoordinator = coordinator
            self.currentDevice = device
        }
    }

    private static func bestCamera(position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        // Plain wide-angle: no lens switching mid-take, which looks jarring on a talking head.
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
            ?? AVCaptureDevice.default(for: .video)
    }

    // MARK: Recording

    func startRecording() {
        guard !isRecording else { return }
        let angle = rotationCoordinator?.videoRotationAngleForHorizonLevelCapture
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("take-\(Int(Date().timeIntervalSince1970)).mov")
        isRecording = true
        queue.async { [self] in
            if let angle, let conn = movieOutput.connection(with: .video), conn.isVideoRotationAngleSupported(angle) {
                conn.videoRotationAngle = angle
            }
            movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() {
        queue.async { [self] in
            if movieOutput.isRecording { movieOutput.stopRecording() }
        }
    }
}

extension CameraController: AVCaptureAudioDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        onAudioSample?(sampleBuffer)
    }
}

extension CameraController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo url: URL,
                    from connections: [AVCaptureConnection], error: Error?) {
        // Recording can "fail" with a valid file (e.g. max duration); check the flag.
        let finished = (error as NSError?)?.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool ?? (error == nil)
        DispatchQueue.main.async {
            self.isRecording = false
            guard finished else {
                self.message = "Recording failed: \(error?.localizedDescription ?? "unknown error")"
                return
            }
            self.lastSavedURL = url
            if self.saveToPhotos { self.saveToLibrary(url) } else { self.message = "Take saved" }
        }
    }

    private func saveToLibrary(_ url: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { auth in
            guard auth == .authorized || auth == .limited else {
                DispatchQueue.main.async { self.message = "Photos access denied; use Share to export the take" }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .video, fileURL: url, options: nil)
            } completionHandler: { ok, err in
                DispatchQueue.main.async {
                    self.message = ok ? "Saved to Photos" : "Couldn't save: \(err?.localizedDescription ?? "")"
                }
            }
        }
    }
}
