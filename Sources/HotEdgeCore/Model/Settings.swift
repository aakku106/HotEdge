import Foundation

/// What a trackpad edge controls.
public enum EdgeAction: String, Codable, CaseIterable, Sendable, Identifiable {
    case volume
    case brightness

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        }
    }

    public var symbolName: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        }
    }

    public var toggled: EdgeAction {
        self == .volume ? .brightness : .volume
    }
}

public enum ModifierRequirement: String, Codable, CaseIterable, Sendable, Identifiable {
    case none
    case fn
    case option
    case control
    case secondFinger

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .none: return "None"
        case .fn: return "FN"
        case .option: return "Option"
        case .control: return "Control"
        case .secondFinger: return "Second Finger"
        }
    }
}

public enum HapticStrength: String, Codable, CaseIterable, Sendable, Identifiable {
    case light
    case medium
    case strong

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .light: return "Light"
        case .medium: return "Medium"
        case .strong: return "Strong"
        }
    }
}

public enum AppearanceMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

/// Everything the user can change. Persisted as JSON in `UserDefaults`.
public struct Settings: Codable, Equatable, Sendable {
    /// Master switch – stops the touch pipeline when off.
    public var enabled: Bool = true

    // Edges
    public var leftEdge: EdgeAction = .brightness
    public var rightEdge: EdgeAction = .volume
    /// How far in from the edge, as a fraction of the trackpad width/height.
    public var edgeWidth: Double = 0.18
    /// Only react in the lower quarter of the left/right edges.
    public var bottomQuarterOnly: Bool = false
    /// Multiplies how far a slide has to travel to cover the full range.
    public var sensitivity: Double = 1.0
    /// Require a modifier key to be held before an edge starts responding.
    public var requireModifier: ModifierRequirement = .none
    /// Some trackpads report the vertical axis the other way round.
    public var flipVerticalEdges: Bool = false

    // Feel
    public var freezeCursor: Bool = true
    public var preciseSliding: Bool = false
    public var fineControlWithModifiers: Bool = true
    public var hapticsEnabled: Bool = true
    public var hapticStrength: HapticStrength = .medium

    // Extras
    public var quickMuteEnabled: Bool = true
    public var mediaStripEnabled: Bool = true
    public var mediaStripReverse: Bool = false
    public var tapToPlayEnabled: Bool = false
    /// In Second Finger mode, also let one finger swipe the very bottom edge.
    public var mediaStripOneFinger: Bool = false
    /// Slide sideways along the top edge to move through the current media.
    public var topScrubEnabled: Bool = true
    /// Tap once with three fingers anywhere to play or pause.
    /// (The name is kept so saved settings still load.)
    public var tripleTapPlayPause: Bool = true

    // Appearance
    public var showHUD: Bool = true
    public var appearance: AppearanceMode = .system
    public var openAtLogin: Bool = false

    /// Set once the onboarding assistant has been shown.
    public var hasCompletedSetup: Bool = false

    public init() {}

    /// Codable with forgiving decoding: missing keys fall back to the default
    /// value so old settings files keep working after an upgrade.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        leftEdge = try c.decodeIfPresent(EdgeAction.self, forKey: .leftEdge) ?? d.leftEdge
        rightEdge = try c.decodeIfPresent(EdgeAction.self, forKey: .rightEdge) ?? d.rightEdge
        edgeWidth = try c.decodeIfPresent(Double.self, forKey: .edgeWidth) ?? d.edgeWidth
        bottomQuarterOnly = try c.decodeIfPresent(Bool.self, forKey: .bottomQuarterOnly) ?? d.bottomQuarterOnly
        sensitivity = try c.decodeIfPresent(Double.self, forKey: .sensitivity) ?? d.sensitivity
        requireModifier = try c.decodeIfPresent(ModifierRequirement.self, forKey: .requireModifier) ?? d.requireModifier
        flipVerticalEdges = try c.decodeIfPresent(Bool.self, forKey: .flipVerticalEdges) ?? d.flipVerticalEdges
        freezeCursor = try c.decodeIfPresent(Bool.self, forKey: .freezeCursor) ?? d.freezeCursor
        preciseSliding = try c.decodeIfPresent(Bool.self, forKey: .preciseSliding) ?? d.preciseSliding
        fineControlWithModifiers = try c.decodeIfPresent(Bool.self, forKey: .fineControlWithModifiers) ?? d.fineControlWithModifiers
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? d.hapticsEnabled
        hapticStrength = try c.decodeIfPresent(HapticStrength.self, forKey: .hapticStrength) ?? d.hapticStrength
        quickMuteEnabled = try c.decodeIfPresent(Bool.self, forKey: .quickMuteEnabled) ?? d.quickMuteEnabled
        mediaStripEnabled = try c.decodeIfPresent(Bool.self, forKey: .mediaStripEnabled) ?? d.mediaStripEnabled
        mediaStripReverse = try c.decodeIfPresent(Bool.self, forKey: .mediaStripReverse) ?? d.mediaStripReverse
        tapToPlayEnabled = try c.decodeIfPresent(Bool.self, forKey: .tapToPlayEnabled) ?? d.tapToPlayEnabled
        mediaStripOneFinger = try c.decodeIfPresent(Bool.self, forKey: .mediaStripOneFinger) ?? d.mediaStripOneFinger
        topScrubEnabled = try c.decodeIfPresent(Bool.self, forKey: .topScrubEnabled) ?? d.topScrubEnabled
        tripleTapPlayPause = try c.decodeIfPresent(Bool.self, forKey: .tripleTapPlayPause) ?? d.tripleTapPlayPause
        showHUD = try c.decodeIfPresent(Bool.self, forKey: .showHUD) ?? d.showHUD
        appearance = try c.decodeIfPresent(AppearanceMode.self, forKey: .appearance) ?? d.appearance
        openAtLogin = try c.decodeIfPresent(Bool.self, forKey: .openAtLogin) ?? d.openAtLogin
        hasCompletedSetup = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedSetup) ?? d.hasCompletedSetup
    }

    /// The action configured for a given edge.
    public func action(for edge: Edge) -> EdgeAction? {
        switch edge {
        case .left: return leftEdge
        case .right: return rightEdge
        case .bottom, .top: return nil
        }
    }

    public var swapped: Bool {
        get { leftEdge == .volume }
        set {
            leftEdge = newValue ? .volume : .brightness
            rightEdge = newValue ? .brightness : .volume
        }
    }
}

/// Observable wrapper around `Settings` that persists on every change.
public final class SettingsStore: ObservableObject {
    public static let shared = SettingsStore()

    private static let key = "io.github.aakku106.hotedge.settings.v1"

    /// Settings written by the old SwipePad app live in its own preferences
    /// domain under the old SlideSense key.
    private static let legacyKey = "io.github.slidesense.settings.v1"
    private static let legacyDomain = "io.github.m-alixon.swipepad"

    @Published public var settings: Settings {
        didSet {
            guard settings != oldValue else { return }
            save()
            NotificationCenter.default.post(name: .hotEdgeSettingsDidChange, object: self)
        }
    }

    private let defaults: UserDefaults

    /// - Parameters:
    ///   - defaults: Where HotEdge stores its settings.
    ///   - legacyDefaults: Old SwipePad defaults to migrate from on first launch.
    ///     Defaults to the old app's domain only for the real standard defaults,
    ///     so tests and `--demo-hud` never read or write real preferences.
    public init(defaults: UserDefaults = .standard, legacyDefaults: UserDefaults? = nil) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = decoded
        } else if let legacy = legacyDefaults ?? Self.defaultLegacyDefaults(for: defaults),
                  let data = legacy.data(forKey: Self.legacyKey),
                  let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = decoded
            defaults.set(data, forKey: Self.key)
        } else {
            settings = Settings()
        }
    }

    private static func defaultLegacyDefaults(for defaults: UserDefaults) -> UserDefaults? {
        guard defaults === UserDefaults.standard else { return nil }
        return UserDefaults(suiteName: legacyDomain)
    }

    public func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }

    public func resetToDefaults() {
        settings = Settings()
    }
}

public extension Notification.Name {
    static let hotEdgeSettingsDidChange = Notification.Name("io.github.aakku106.hotedge.settingsDidChange")
}
