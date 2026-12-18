import AppKit
import Foundation

/// Haptic feedback surface used by `AppCoordinator`; tests inject a stub.
protocol HapticPerforming: AnyObject {
    func tick(_ strength: HapticStrength)
    func buzz(_ strength: HapticStrength)
}

/// Trackpad haptics through the public AppKit feedback API.
public final class Haptics {
    public static let shared = Haptics()

    private let performer = NSHapticFeedbackManager.defaultPerformer

    private init() {}

    /// A single step tick, used while a slide crosses a level boundary or a
    /// scrub sends an intermediate seek.
    public func tick(_ strength: HapticStrength) {
        let pattern: NSHapticFeedbackManager.FeedbackPattern
        switch strength {
        case .light: pattern = .alignment
        case .medium: pattern = .generic
        case .strong: pattern = .levelChange
        }
        performer.perform(pattern, performanceTime: .now)
    }

    /// A heavier buzz, used for discrete actions (mute, play/pause, track
    /// skips) and the final scrub seek.
    public func buzz(_ strength: HapticStrength) {
        tick(.strong)
        if strength == .strong {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [performer] in
                performer.perform(.levelChange, performanceTime: .now)
            }
        }
    }
}

extension Haptics: HapticPerforming {}
