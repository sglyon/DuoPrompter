import SwiftUI

struct RecordSettingsSheet: View {
    var disableCameraChanges: Bool

    @Environment(\.dismiss) private var dismiss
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

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Camera", selection: $cameraModeRaw) {
                        ForEach(CameraMode.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    Toggle("Record in 4K when available", isOn: $use4K)
                    Toggle("Save takes to Photos", isOn: $saveToPhotos)
                } header: { Text("Camera") } footer: {
                    Text("Rear + outer screen needs an iPhone Duo held open, with the app full screen on the inner display.")
                }
                .disabled(disableCameraChanges)

                Section {
                    Toggle("Follow my voice", isOn: $followVoice)
                    LabeledContent("Speed: \(Int(wpm)) words/min") {
                        Slider(value: $wpm, in: 60...300, step: 5)
                    }
                    .disabled(followVoice)
                    Stepper("Countdown: \(countdownSeconds)s", value: $countdownSeconds, in: 0...10)
                    LabeledContent("Reading line") {
                        Slider(value: $readingLine, in: 0.1...0.6)
                    }
                } header: { Text("Scrolling") } footer: {
                    Text("Follow my voice scrolls as you read and holds still when you go off script. Off, the script scrolls at a fixed speed.")
                }

                Section("Text") {
                    LabeledContent("Inner screen size \(Int(fontSize))") {
                        Slider(value: $fontSize, in: 18...80, step: 1)
                    }
                    LabeledContent("Outer screen size \(Int(outerFontSize))") {
                        Slider(value: $outerFontSize, in: 18...80, step: 1)
                    }
                    Toggle("Mirror text (beam-splitter rigs)", isOn: $mirror)
                }

                Section("Controls") {
                    Text("Volume down / Camera Control: start a take, then pause or resume")
                    Text("Volume up: jump back 10 words")
                    Text("Keyboard or remote: space = pause, ↑↓ = speed, ←→ = jump, esc = stop")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .navigationTitle("Prompter settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium, .large])
    }
}
