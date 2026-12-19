import Darwin
import Foundation

/// System-level corner actions used by `AppCoordinator`; tests inject a stub.
protocol SystemActionPerforming: AnyObject {
    @discardableResult
    func lockScreen() -> Bool
    @discardableResult
    func showDesktop() -> Bool
    /// Calls `completion` on the main queue with whether Low Power Mode was enabled.
    func enableLowPowerMode(completion: @escaping (Bool) -> Void)
}

/// Performs the macOS actions available to one-finger corner double-taps.
final class SystemActionController: SystemActionPerforming {
    static let shared = SystemActionController()

    private static let worker = DispatchQueue(
        label: "io.github.aakku106.hotedge.system-actions",
        qos: .userInitiated
    )

    private init() {}

    /// Locks the screen immediately through the private login framework call.
    func lockScreen() -> Bool {
        typealias LockScreen = @convention(c) () -> Void
        guard let lockScreen: LockScreen = Self.symbol(
            in: "/System/Library/PrivateFrameworks/login.framework/Versions/A/login",
            named: "SACLockScreenImmediate"
        ) else {
            return false
        }
        lockScreen()
        return true
    }

    /// Toggles the system Show Desktop state through the Dock notification the
    /// Mission Control shortcut uses. No synthetic key event or Accessibility
    /// permission is needed.
    func showDesktop() -> Bool {
        typealias SendDockNotification = @convention(c) (CFString, UnsafeMutableRawPointer?) -> Void
        guard let send: SendDockNotification = Self.symbol(
            in: "/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices",
            named: "CoreDockSendNotification"
        ) else {
            return false
        }
        send("com.apple.showdesktop.awake" as CFString, nil)
        return true
    }

    /// `pmset` needs root. A passwordless sudo rule is used when present;
    /// otherwise macOS asks for administrator approval with its standard dialog.
    func enableLowPowerMode(completion: @escaping (Bool) -> Void) {
        Self.worker.async {
            let succeeded = Self.enableLowPowerModeNow()
            DispatchQueue.main.async {
                completion(succeeded)
            }
        }
    }

    private static func enableLowPowerModeNow() -> Bool {
        if run("/usr/bin/sudo", arguments: ["-n", "/usr/bin/pmset", "-a", "lowpowermode", "1"]) {
            return true
        }
        let script = "do shell script \"/usr/bin/pmset -a lowpowermode 1\" with administrator privileges"
        return run("/usr/bin/osascript", arguments: ["-e", script])
    }

    private static func run(_ executable: String, arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private static func symbol<T>(in path: String, named name: String) -> T? {
        guard let handle = dlopen(path, RTLD_LAZY),
              let pointer = dlsym(handle, name) else {
            return nil
        }
        return unsafeBitCast(pointer, to: T.self)
    }
}
