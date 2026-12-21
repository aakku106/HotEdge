import AppKit
import CoreGraphics
import Foundation

/// Media-key surface used by `AppCoordinator`; tests inject a recorder.
protocol MediaKeySending: AnyObject {
    func send(_ command: MediaKeyController.Command)
    /// Sends a key press with optional Shift + Option fine-step flags.
    /// Returns false when the event could not be built or posted.
    @discardableResult
    func send(_ command: MediaKeyController.Command, fine: Bool) -> Bool
}

extension MediaKeySending {
    /// Existing recorders only implement `send(_:)`; they succeed without
    /// distinguishing fine-step flags.
    @discardableResult
    func send(_ command: MediaKeyController.Command, fine: Bool) -> Bool {
        send(command)
        return true
    }
}

/// Posts the same system-defined key events the media keys on a keyboard send.
public final class MediaKeyController {
    public static let shared = MediaKeyController()

    public enum Command {
        case playPause
        case next
        case previous
        case volumeUp
        case volumeDown
        case brightnessUp
        case brightnessDown
        case mute
    }

    // NX_KEYTYPE_* values from IOKit/hidsystem/ev_keymap.h.
    private enum Key: Int32 {
        case soundUp = 0
        case soundDown = 1
        case brightnessUp = 2
        case brightnessDown = 3
        case mute = 7
        case play = 16
        // Apple keyboards send FAST (19) and REWIND (20) for the ⏭ and ⏮
        // keys. Many players ignore NEXT (17) and PREVIOUS (18), so use these.
        case fast = 19
        case rewind = 20
    }

    private init() {}

    public func send(_ command: Command) {
        _ = send(command, fine: false)
    }

    @discardableResult
    public func send(_ command: Command, fine: Bool) -> Bool {
        switch command {
        case .playPause: return press(.play, fine: fine)
        case .next: return press(.fast, fine: fine)
        case .previous: return press(.rewind, fine: fine)
        case .volumeUp: return press(.soundUp, fine: fine)
        case .volumeDown: return press(.soundDown, fine: fine)
        case .brightnessUp: return press(.brightnessUp, fine: fine)
        case .brightnessDown: return press(.brightnessDown, fine: fine)
        case .mute: return press(.mute, fine: fine)
        }
    }

    private func press(_ key: Key, fine: Bool) -> Bool {
        let down = post(key: key, down: true, fine: fine)
        let up = post(key: key, down: false, fine: fine)
        return down && up
    }

    private func post(key: Key, down: Bool, fine: Bool) -> Bool {
        var flags = NSEvent.ModifierFlags(rawValue: 0xa00) // fn + numeric pad
        if fine {
            // ⇧⌥ makes the system volume and brightness keys use 1/64 steps.
            flags.formUnion([.shift, .option])
        }
        let state: Int = down ? 0xA : 0xB
        let data1 = Int(key.rawValue << 16) | (state << 8)
        guard
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ),
            let cgEvent = event.cgEvent
        else { return false }
        cgEvent.post(tap: .cghidEventTap)
        return true
    }
}

extension MediaKeyController: MediaKeySending {}
