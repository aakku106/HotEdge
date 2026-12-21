import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

/// Accessibility permission handling.
///
/// Reading the trackpad does not need accessibility, but posting keys and the
/// first-run setup flow do, so the app asks for it up front. Volume, brightness
/// and mute replay system keys to show the native HUD; media gestures send
/// media keys. Without permission those fall back gracefully.
public enum AccessibilityPermission {
    public static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Whether the process may post synthetic input events. The native HUD
    /// replays media keys through the event system, so it needs this in
    /// addition to reading the permission state.
    public static var canPostEvents: Bool {
        CGPreflightPostEventAccess()
    }

    /// Shows the system prompt once per launch if the app is not yet trusted.
    @discardableResult
    public static func requestIfNeeded() -> Bool {
        if isTrusted { return true }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    public static func openSystemSettings() {
        let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        )
        if let url {
            NSWorkspace.shared.open(url)
        }
    }
}
