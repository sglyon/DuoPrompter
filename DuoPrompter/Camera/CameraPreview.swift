import AVFoundation
import SwiftUI

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    let device: AVCaptureDevice?

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
        private var coordinator: AVCaptureDevice.RotationCoordinator?
        private var observation: NSKeyValueObservation?

        func attach(_ session: AVCaptureSession) {
            previewLayer.session = session
            previewLayer.videoGravity = .resizeAspect
        }

        /// Keep the preview upright as the device rotates.
        private weak var trackedDevice: AVCaptureDevice?

        func track(device: AVCaptureDevice?) {
            guard device !== trackedDevice else { return }
            trackedDevice = device
            observation = nil
            guard let device else { return }
            let c = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
            coordinator = c
            previewLayer.connection?.videoRotationAngle = c.videoRotationAngleForHorizonLevelPreview
            observation = c.observe(\.videoRotationAngleForHorizonLevelPreview, options: .new) { [weak self] c, _ in
                DispatchQueue.main.async {
                    self?.previewLayer.connection?.videoRotationAngle = c.videoRotationAngleForHorizonLevelPreview
                }
            }
        }
    }

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        v.backgroundColor = .black
        v.attach(session)
        return v
    }

    func updateUIView(_ view: PreviewView, context: Context) {
        view.track(device: device)
    }
}
