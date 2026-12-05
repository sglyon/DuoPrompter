import SwiftUI

struct ScriptListView: View {
    @Environment(ScriptStore.self) private var store
    @AppStorage(PrefKey.wpm) private var wpm: Double = 150
    @State private var editing: Script?
    @State private var recording: Script?

    var body: some View {
        NavigationStack {
            List {
                ForEach(store.scripts) { script in
                    Button { recording = script } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(script.title).font(.headline)
                            Text("\(script.wordCount) words · ~\(Self.format(script.duration(atWPM: wpm))) at \(Int(wpm)) wpm")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button("Edit") { editing = script }.tint(.blue)
                    }
                    .contextMenu {
                        Button("Edit", systemImage: "pencil") { editing = script }
                        Button("Record", systemImage: "video") { recording = script }
                    }
                }
                .onDelete(perform: store.delete)
            }
            .navigationTitle("Scripts")
            .toolbar {
                Button("New", systemImage: "plus") {
                    editing = Script(title: "Untitled", body: "")
                }
            }
            .overlay {
                if store.scripts.isEmpty {
                    ContentUnavailableView("No scripts", systemImage: "text.alignleft",
                                           description: Text("Tap + to write or paste one."))
                }
            }
        }
        .sheet(item: $editing) { script in
            ScriptEditorView(script: script) { store.upsert($0) }
        }
        .fullScreenCover(item: $recording) { script in
            RecordView(script: script)
        }
    }

    static func format(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct ScriptEditorView: View {
    @State var script: Script
    let onSave: (Script) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TextField("Title", text: $script.title)
                    .font(.title2.bold())
                    .padding()
                Divider()
                TextEditor(text: $script.body)
                    .font(.body)
                    .padding(.horizontal, 12)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(script); dismiss() }
                        .disabled(script.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItem(placement: .bottomBar) {
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { script.body = first }
                    }
                }
                ToolbarItem(placement: .status) {
                    Text("\(script.wordCount) words").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
