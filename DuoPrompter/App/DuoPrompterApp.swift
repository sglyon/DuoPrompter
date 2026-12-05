import SwiftUI

@main
struct DuoPrompterApp: App {
    @State private var store = ScriptStore()

    var body: some Scene {
        WindowGroup {
            ScriptListView()
                .environment(store)
                .preferredColorScheme(.dark)
        }
    }
}
