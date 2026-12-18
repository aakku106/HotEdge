import Foundation
import ServiceManagement

/// "Open at login" via the modern `SMAppService` API (macOS 13+).
public enum LoginItem {
    public static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Whether the app is the separate XHotEdge developer test build. It must
    /// never register itself as a login item, or it would start alongside
    /// HotEdge after the next login.
    public static var isDeveloperBuild: Bool {
        HotEdgeBuild.isDeveloperBuild
    }

    /// Testable check for the developer bundle id.
    static func isDeveloperBundle(identifier: String?) -> Bool {
        HotEdgeBuild.isDeveloper(identifier: identifier)
    }

    /// Only meaningful when running from a real `.app` bundle.
    public static var isSupported: Bool {
        Bundle.main.bundleIdentifier != nil && Bundle.main.bundlePath.hasSuffix(".app")
    }

    @discardableResult
    public static func set(_ enabled: Bool) -> Bool {
        guard isSupported, !isDeveloperBuild else { return false }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return true
        } catch {
            NSLog("HotEdge: could not update login item: \(error.localizedDescription)")
            return false
        }
    }

    /// Reconciles the stored preference with the real system state.
    public static func sync(_ wanted: Bool) {
        guard isSupported, !isDeveloperBuild else { return }
        if wanted != isEnabled {
            _ = set(wanted)
        }
    }
}
