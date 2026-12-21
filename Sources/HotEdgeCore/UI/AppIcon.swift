import AppKit

/// Resolves an application's icon by bundle identifier, falling back to the
/// generic application icon when the app is not installed.
enum AppIcon {
    static func image(forBundleIdentifier bundleIdentifier: String) -> NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSImage(named: NSImage.applicationIconName) ?? NSImage()
    }
}
