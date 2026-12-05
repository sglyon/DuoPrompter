import SwiftUI

// ─────────────────────────────────────────────────────────────────────────────
// iPhone Duo outer-display integration.
//
// This is the ONLY file that uses iPhone Duo–specific API. Checked against the
// iOS 27.2 SDK (SwiftUI.swiftinterface): `View.sceneAccessory(content:)`,
// `CameraCaptureAccessory(isEnabled: Binding<Bool>, content:)` (iOS 27.1) and
// `SceneAccessoryContent.onAvailabilityChange(perform:)`. The UIKit equivalent
// is `UISceneAccessory.cameraCapture(sceneConfiguration:)` registered with
// `UIViewController.registerSceneAccessory(_:)`.
//
// What the system reportedly requires before it shows the accessory:
//   • the phone is open and the app is full screen on the inner display
//   • the app is in the foreground
//   • an AVCaptureSession is actively running
// The system decides when to show it and can withdraw it at any moment. So
// the app watches availability and pauses scrolling if the outer screen goes
// away mid-take, so that you don't lose your place.
// ─────────────────────────────────────────────────────────────────────────────

/// Content drawn on the outer (cover) display, facing the person on camera.
struct OuterPrompterView: View {
    let text: String
    let engine: PrompterEngine
    let fontSize: CGFloat
    let readingLine: CGFloat
    let mirrored: Bool
    let isRecording: Bool

    var body: some View {
        ZStack(alignment: .top) {
            PrompterTextView(text: text, engine: engine, fontSize: fontSize,
                             mirrored: mirrored, readingLine: readingLine)
            if isRecording {
                HStack(spacing: 6) {
                    Circle().fill(.red).frame(width: 12, height: 12)
                    Text("REC").font(.caption.bold()).foregroundStyle(.red)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Attach the outer-display prompter. A no-op on devices/SDKs without it.
    @ViewBuilder
    func outerDisplayPrompter<Content: View>(
        enabled: Bool,
        onAvailabilityChange: @escaping (Bool) -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        #if DUO_ACCESSORY
        if #available(iOS 27.1, *) {
            self.sceneAccessory {
                CameraCaptureAccessory(isEnabled: .constant(enabled)) { // SDK takes Binding<Bool>; re-rendered when `enabled` changes
                    content()
                }
                .onAvailabilityChange { available in
                    onAvailabilityChange(available)
                }
            }
        } else {
            self.onAppear { onAvailabilityChange(false) }
        }
        #else
        self.onAppear { onAvailabilityChange(false) }
        #endif
    }
}
