import SwiftUI

enum CameraMode: String, CaseIterable, Identifiable {
    /// iPhone Duo: record with the rear cameras, script on the outer display.
    case rearWithOuterDisplay
    /// Any iPhone: record with the front camera, script on the main screen near the lens.
    case front

    var id: String { rawValue }
    var label: String {
        switch self {
        case .rearWithOuterDisplay: "Rear camera + outer screen"
        case .front: "Front camera"
        }
    }
}

/// User preferences, persisted with AppStorage keys.
enum PrefKey {
    static let fontSize = "fontSize"
    static let outerFontSize = "outerFontSize"
    static let wpm = "wpm"
    static let mirror = "mirror"
    static let readingLine = "readingLine"
    static let countdown = "countdown"
    static let cameraMode = "cameraMode"
    static let use4K = "use4K"
    static let saveToPhotos = "saveToPhotos"
    static let followVoice = "followVoice"
}
