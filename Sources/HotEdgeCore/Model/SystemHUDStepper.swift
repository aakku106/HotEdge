import Foundation

/// Replays a volume or brightness slide as the system key presses that show
/// macOS's own HUD.
///
/// macOS only draws its native volume and brightness HUD for real key presses;
/// writing the level through CoreAudio or DisplayServices changes it silently.
/// Each normal key press moves one of the 16 HUD steps (1/16 of the range), and
/// holding Shift + Option makes the keys move a quarter of a step (1/64).
/// This value type tracks the net key presses already handed out so a slide
/// can follow the finger back and forth without overshooting.
public struct SystemHUDStepper: Equatable, Sendable {
    /// Key presses that cover the full 0…1 range at the normal step size.
    public static let stepsPerRange = 16
    /// Fine steps (⇧⌥ + key) that cover the full 0…1 range.
    public static let fineStepsPerRange = 64
    /// Fine steps moved by one normal key press.
    public static let fineStepsPerKeyPress = fineStepsPerRange / stepsPerRange

    /// Level when the slide began.
    public let start: Double
    /// Net fine steps (1/64 of the range) already sent to the system.
    public private(set) var sentFineSteps = 0

    public init(start: Double) {
        self.start = min(max(start, 0), 1)
    }

    /// Key presses needed to follow the slide to `level`: positive = up,
    /// negative = down, zero = stay. Pass `fine` when the slide is using the
    /// 1/64 step size so the presses carry the Shift + Option fine flags.
    public mutating func presses(toFollow level: Double, fine: Bool = false) -> Int {
        let target = min(max(level, 0), 1)
        let wanted = (target - start) * Double(Self.fineStepsPerRange) - Double(sentFineSteps)
        let step = Double(fine ? 1 : Self.fineStepsPerKeyPress)
        let presses = Int((wanted / step).rounded())
        sentFineSteps += presses * (fine ? 1 : Self.fineStepsPerKeyPress)
        return presses
    }
}
