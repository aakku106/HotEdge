import CoreGraphics
import Foundation

/// One finger reported by the trackpad.
public struct TouchContact: Sendable, Equatable {
    /// Stable for the lifetime of a touch.
    public var id: Int32
    /// 0 = left, 1 = right.
    public var x: Double
    /// 0 = closest to you, 1 = closest to the screen.
    public var y: Double
    public var isTouching: Bool

    public init(id: Int32, x: Double, y: Double, isTouching: Bool) {
        self.id = id
        self.x = x
        self.y = y
        self.isTouching = isTouching
    }
}

/// All contacts seen in one device frame.
public struct TouchFrame: Sendable {
    public var timestamp: TimeInterval
    public var contacts: [TouchContact]

    public init(timestamp: TimeInterval, contacts: [TouchContact]) {
        self.timestamp = timestamp
        self.contacts = contacts
    }

    public var activeContacts: [TouchContact] {
        contacts.filter(\.isTouching)
    }
}

/// Recent keyboard activity, used to ignore accidental trackpad taps while
/// typing. Reading the last key-down time needs no event tap or permission.
public struct KeyboardActivity {
    /// Tap gestures are ignored for this long after the most recent key press.
    public static let typingCooldown: TimeInterval = 0.5

    private let secondsSinceLastKeyDown: () -> TimeInterval
    private let cooldown: TimeInterval

    public init(
        secondsSinceLastKeyDown: @escaping () -> TimeInterval,
        cooldown: TimeInterval = typingCooldown
    ) {
        self.secondsSinceLastKeyDown = secondsSinceLastKeyDown
        self.cooldown = min(max(cooldown, 0), 1.5)
    }

    /// True during the cooldown immediately after a key press.
    public var isTyping: Bool {
        Self.isTyping(
            secondsSinceLastKeyDown: secondsSinceLastKeyDown(),
            cooldown: cooldown
        )
    }

    /// Evaluates typing protection using a live user-configured duration.
    public func isTyping(cooldown: TimeInterval) -> Bool {
        Self.isTyping(
            secondsSinceLastKeyDown: secondsSinceLastKeyDown(),
            cooldown: cooldown
        )
    }

    /// Pure cutoff check, exposed for tests.
    public static func isTyping(
        secondsSinceLastKeyDown elapsed: TimeInterval,
        cooldown: TimeInterval = typingCooldown
    ) -> Bool {
        guard cooldown > 0 else { return false }
        return elapsed >= 0 && elapsed < min(max(cooldown, 0), 1.5)
    }

    /// Reads how long ago the session saw the last key-down.
    public static let live = KeyboardActivity {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
    }
}

/// Keyboard modifiers used for Shift + Option fine control, read without
/// touching the event stream.
public struct ModifierState: OptionSet, Sendable {
    public let rawValue: UInt

    public init(rawValue: UInt) {
        self.rawValue = rawValue
    }

    public static let shift = ModifierState(rawValue: 1 << 0)
    public static let option = ModifierState(rawValue: 1 << 1)

    /// Reads the current session flags. Safe from any thread.
    public static var current: ModifierState {
        let flags = CGEventSource.flagsState(.combinedSessionState)
        var state: ModifierState = []
        if flags.contains(.maskShift) { state.insert(.shift) }
        if flags.contains(.maskAlternate) { state.insert(.option) }
        return state
    }
}
