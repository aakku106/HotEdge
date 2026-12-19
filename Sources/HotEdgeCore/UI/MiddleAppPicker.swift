import AppKit
import Foundation
import UniformTypeIdentifiers

/// Shows the app chooser for an edge's middle double-tap and stores the picked
/// app. Returns a failure message when the bundle has no usable identifier.
func pickMiddleApp(for edge: Edge, store: SettingsStore) -> String? {
    let panel = NSOpenPanel()
    panel.title = "Choose App for \(edge.middleTitle)"
    panel.message = "Choose the app to open when you double-tap the middle of the \(edge.label.lowercased())."
    panel.prompt = "Choose"
    panel.allowedContentTypes = [.applicationBundle]
    panel.allowsMultipleSelection = false
    panel.canChooseDirectories = false
    panel.canChooseFiles = true
    panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
    guard panel.runModal() == .OK, let url = panel.url else { return nil }

    if let app = EdgeMiddleApp(applicationURL: url) {
        store.settings.setMiddleApp(app, for: edge)
        return nil
    }
    let name = url.deletingPathExtension().lastPathComponent
    return "“\(name)” has no bundle identifier, so HotEdge can’t launch it."
}
