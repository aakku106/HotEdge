import AppKit
import Foundation

/// Opens an application assigned to a middle-edge double-tap; tests inject a
/// stub instead of touching `NSWorkspace`.
protocol ApplicationLaunching: AnyObject {
    /// Opens `app` and calls `completion` on the main queue with whether it
    /// succeeded.
    func launch(_ app: EdgeMiddleApp, completion: @escaping (Bool) -> Void)
}

/// Opens applications through `NSWorkspace` using their bundle identifier.
final class ApplicationLaunchController: ApplicationLaunching {
    static let shared = ApplicationLaunchController()

    private init() {}

    func launch(_ app: EdgeMiddleApp, completion: @escaping (Bool) -> Void) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleIdentifier) else {
            DispatchQueue.main.async {
                completion(false)
            }
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            DispatchQueue.main.async {
                completion(error == nil)
            }
        }
    }
}
