import Combine
import Foundation

/// What a trackpad edge controls.
public enum EdgeAction: String, Codable, CaseIterable, Sendable, Identifiable {
    case volume
    case brightness
    case seek
    case media

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .volume: return "Volume"
        case .brightness: return "Brightness"
        case .seek: return "Seek"
        case .media: return "Media"
        }
    }

    public var symbolName: String {
        switch self {
        case .volume: return "speaker.wave.2.fill"
        case .brightness: return "sun.max.fill"
        case .seek: return "arrow.left.and.right"
        case .media: return "forward.end.fill"
        }
    }
}

/// One of the four corners of the trackpad. Coordinates follow `TouchContact`:
/// x grows left → right and y grows bottom → top.
public enum Corner: String, Codable, CaseIterable, Sendable, Identifiable {
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .topLeft: return "Top Left"
        case .topRight: return "Top Right"
        case .bottomLeft: return "Bottom Left"
        case .bottomRight: return "Bottom Right"
        }
    }

    public var title: String { "\(label) Corner" }

    /// Lower-case hyphenated form used in explanatory sentences.
    public var positionLabel: String {
        switch self {
        case .topLeft: return "top-left"
        case .topRight: return "top-right"
        case .bottomLeft: return "bottom-left"
        case .bottomRight: return "bottom-right"
        }
    }
}

/// What a one-finger double-tap in a trackpad corner does.
public enum CornerAction: String, Codable, CaseIterable, Sendable, Identifiable {
    case mute
    case lockScreen
    case lowPowerMode
    case showDesktop

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .mute: return "Mute / Unmute"
        case .lockScreen: return "Lock Screen"
        case .lowPowerMode: return "Enable Low Power Mode"
        case .showDesktop: return "Show Desktop"
        }
    }

    /// Compact label for the trackpad diagram.
    public var shortLabel: String {
        switch self {
        case .mute: return "Mute"
        case .lockScreen: return "Lock"
        case .lowPowerMode: return "Low Power"
        case .showDesktop: return "Desktop"
        }
    }

    public var symbolName: String {
        switch self {
        case .mute: return "speaker.slash.fill"
        case .lockScreen: return "lock.fill"
        case .lowPowerMode: return "battery.50"
        case .showDesktop: return "desktopcomputer"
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

/// An app where HotEdge pauses automatically while it is frontmost.
public struct PausedApp: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var bundleIdentifier: String
    public var name: String

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, name: String) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
    }
}

public extension PausedApp {
    /// Builds an entry from a picked `.app` bundle, or returns `nil` when the
    /// bundle has no usable identifier.
    init?(applicationURL url: URL) {
        guard let bundle = Bundle(url: url),
              let identifier = bundle.bundleIdentifier,
              !identifier.isEmpty else {
            return nil
        }
        let fallback = url.deletingPathExtension().lastPathComponent
        let candidate = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? fallback
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(bundleIdentifier: identifier, name: trimmed.isEmpty ? fallback : trimmed)
    }
}

/// An application assigned to an edge's middle double-tap.
public struct EdgeMiddleApp: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var bundleIdentifier: String
    public var name: String

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, name: String) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
    }
}

public extension EdgeMiddleApp {
    static let finder = EdgeMiddleApp(bundleIdentifier: "com.apple.finder", name: "Finder")
    static let music = EdgeMiddleApp(bundleIdentifier: "com.apple.Music", name: "Music")
    static let alacritty = EdgeMiddleApp(bundleIdentifier: "org.alacritty", name: "Alacritty")
    static let safari = EdgeMiddleApp(bundleIdentifier: "com.apple.Safari", name: "Safari")

    /// Builds an entry from a picked `.app` bundle, or returns `nil` when the
    /// bundle has no usable identifier.
    init?(applicationURL url: URL) {
        guard let bundle = Bundle(url: url),
              let identifier = bundle.bundleIdentifier,
              !identifier.isEmpty else {
            return nil
        }
        let fallback = url.deletingPathExtension().lastPathComponent
        let candidate = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? fallback
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(bundleIdentifier: identifier, name: trimmed.isEmpty ? fallback : trimmed)
    }
}

/// Which media apps count as background music for Music Behavior.
public enum MusicSourceMode: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Pause whichever media app is detected playing.
    case anyDetected
    /// Pause only the selected music apps.
    case selected

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .anyDetected: return "Any Detected Media App"
        case .selected: return "Selected Music Apps"
        }
    }
}

/// An application selected for Music Behavior, either as a trigger or as a
/// background-music source.
public struct MusicBehaviorApp: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var bundleIdentifier: String
    public var name: String

    public var id: String { bundleIdentifier }

    public init(bundleIdentifier: String, name: String) {
        self.bundleIdentifier = bundleIdentifier
        self.name = name
    }
}

public extension MusicBehaviorApp {
    static let spotify = MusicBehaviorApp(bundleIdentifier: "com.spotify.client", name: "Spotify")
    static let music = MusicBehaviorApp(bundleIdentifier: "com.apple.Music", name: "Music")

    /// Builds an entry from a picked `.app` bundle, or returns `nil` when the
    /// bundle has no usable identifier.
    init?(applicationURL url: URL) {
        guard let bundle = Bundle(url: url),
              let identifier = bundle.bundleIdentifier,
              !identifier.isEmpty else {
            return nil
        }
        let fallback = url.deletingPathExtension().lastPathComponent
        let candidate = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? fallback
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(bundleIdentifier: identifier, name: trimmed.isEmpty ? fallback : trimmed)
    }
}

/// The menu-bar pause that is currently configured, if any.
public enum PauseOption: Equatable, Sendable {
    case none
    /// "Pause for 1 Hour": active until the stored date.
    case timed(until: Date)
    /// "Pause Until Resumed".
    case untilResumed
}

/// Everything the user can change. Persisted as JSON in `UserDefaults`.
public struct Settings: Codable, Equatable, Sendable {
    /// Master switch – stops the touch pipeline when off.
    public var enabled: Bool = true

    // Edges
    public var leftEdge: EdgeAction = .brightness
    public var rightEdge: EdgeAction = .volume
    public var topEdge: EdgeAction = .seek
    public var bottomEdge: EdgeAction = .media
    /// Each edge can be switched off independently.
    public var leftEdgeEnabled: Bool = true
    public var rightEdgeEnabled: Bool = true
    public var topEdgeEnabled: Bool = true
    public var bottomEdgeEnabled: Bool = true
    /// How far in from the edge, as a fraction of the trackpad width/height.
    public var edgeWidth: Double = 0.05
    /// Only react in the lower quarter of the left/right edges.
    public var bottomQuarterOnly: Bool = false
    /// Global sensitivity multiplier shared by all edge gestures.
    public var sensitivity: Double = 1.1

    // Feel
    public var freezeCursor: Bool = true
    public var preciseSliding: Bool = false
    public var fineControlWithModifiers: Bool = true
    public var hapticsEnabled: Bool = true
    public var hapticStrength: HapticStrength = .light

    // Corners
    /// One-finger double-tap actions for each corner, independently configurable.
    public var topLeftCornerAction: CornerAction = .lockScreen
    public var topRightCornerAction: CornerAction = .mute
    public var bottomLeftCornerAction: CornerAction = .lowPowerMode
    public var bottomRightCornerAction: CornerAction = .showDesktop
    public var topLeftCornerEnabled: Bool = true
    public var topRightCornerEnabled: Bool = true
    public var bottomLeftCornerEnabled: Bool = true
    public var bottomRightCornerEnabled: Bool = true

    // Edge middle double-taps
    /// Double-tapping the middle of each edge launches its assigned app.
    public var leftMiddleApp: EdgeMiddleApp = .alacritty
    public var rightMiddleApp: EdgeMiddleApp = .safari
    public var topMiddleApp: EdgeMiddleApp = .finder
    public var bottomMiddleApp: EdgeMiddleApp = .music
    public var leftMiddleEnabled: Bool = true
    public var rightMiddleEnabled: Bool = true
    public var topMiddleEnabled: Bool = true
    public var bottomMiddleEnabled: Bool = true

    // Extras
    /// Flip the default skip direction on edges assigned Media.
    public var mediaStripReverse: Bool = false
    /// Double-tapping an edge assigned Media plays or pauses.
    public var tapToPlayEnabled: Bool = true
    /// Tap once with three fingers anywhere to play or pause.
    /// (The name is kept so saved settings still load.)
    public var tripleTapPlayPause: Bool = true
    /// How long after a key press accidental trackpad taps are suppressed.
    public var typingTapCooldown: Double = 1.0

    // Menu bar & startup
    /// When off, the app keeps running without a menu bar item; opening the
    /// app again shows Settings.
    public var showMenuBarIcon: Bool = true
    public var openAtLogin: Bool = true

    // Apps
    /// Apps where gestures are paused while they are in front.
    public var pausedApps: [PausedApp] = []

    // Music Behavior
    /// Master switch for automatic background music pausing. Off by default:
    /// Music Behavior is opt-in because its browser and media control needs
    /// the macOS Automation permission, and HotEdge must not prompt for
    /// permissions right after first launch.
    public var musicBehaviorEnabled: Bool = false
    /// Pause background music while a YouTube video plays in a supported browser.
    /// Off by default; mutually exclusive with "Pause for Any Browser Audio"
    /// (enabling either one disables the other).
    public var musicYouTubePauseEnabled: Bool = false
    /// Pause background music whenever any supported browser outputs audio,
    /// skipping YouTube detection. On by default (it takes precedence over
    /// YouTube Pause); mutually exclusive with YouTube Pause.
    public var musicAnyBrowserAudioEnabled: Bool = true
    /// Pause background music while a selected trigger app opens or is in front.
    public var musicTriggerAppsEnabled: Bool = true
    /// Apps that trigger automatic music pausing.
    public var musicTriggerApps: [MusicBehaviorApp] = []
    /// Whether any detected media app or only selected music apps are paused.
    public var musicSourceMode: MusicSourceMode = .anyDetected
    /// Music apps eligible for automatic pausing in selected mode.
    public var musicSourceApps: [MusicBehaviorApp] = [.spotify, .music]

    // Pause
    /// True when the user chose "Pause Until Resumed" from the menu bar.
    public var pausedUntilResumed: Bool = false
    /// End date of a "Pause for 1 Hour" chosen from the menu bar.
    public var pausedUntil: Date? = nil

    /// Set once the onboarding assistant has been shown.
    public var hasCompletedSetup: Bool = false

    public init() {}

    /// Pre-unification keys. The old top-edge seek and bottom media-strip
    /// switches map onto their edge enabled flags, and Quick Mute maps onto
    /// the top-right corner switch; flipVerticalEdges and the removed
    /// requireModifier and mediaStripOneFinger keys are ignored.
    private enum LegacyCodingKeys: String, CodingKey {
        case topScrubEnabled
        case mediaStripEnabled
        case quickMuteEnabled
    }

    /// Codable with forgiving decoding: missing keys fall back to the default
    /// value so old settings files keep working after an upgrade.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
        let d = Settings()
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? d.enabled
        leftEdge = try c.decodeIfPresent(EdgeAction.self, forKey: .leftEdge) ?? d.leftEdge
        rightEdge = try c.decodeIfPresent(EdgeAction.self, forKey: .rightEdge) ?? d.rightEdge
        topEdge = try c.decodeIfPresent(EdgeAction.self, forKey: .topEdge) ?? d.topEdge
        bottomEdge = try c.decodeIfPresent(EdgeAction.self, forKey: .bottomEdge) ?? d.bottomEdge
        leftEdgeEnabled = try c.decodeIfPresent(Bool.self, forKey: .leftEdgeEnabled) ?? d.leftEdgeEnabled
        rightEdgeEnabled = try c.decodeIfPresent(Bool.self, forKey: .rightEdgeEnabled) ?? d.rightEdgeEnabled
        let legacyTopEnabled = try legacy.decodeIfPresent(Bool.self, forKey: .topScrubEnabled)
        topEdgeEnabled = try c.decodeIfPresent(Bool.self, forKey: .topEdgeEnabled)
            ?? legacyTopEnabled
            ?? d.topEdgeEnabled
        let legacyBottomEnabled = try legacy.decodeIfPresent(Bool.self, forKey: .mediaStripEnabled)
        bottomEdgeEnabled = try c.decodeIfPresent(Bool.self, forKey: .bottomEdgeEnabled)
            ?? legacyBottomEnabled
            ?? d.bottomEdgeEnabled
        edgeWidth = try c.decodeIfPresent(Double.self, forKey: .edgeWidth) ?? d.edgeWidth
        bottomQuarterOnly = try c.decodeIfPresent(Bool.self, forKey: .bottomQuarterOnly) ?? d.bottomQuarterOnly
        sensitivity = try c.decodeIfPresent(Double.self, forKey: .sensitivity) ?? d.sensitivity
        freezeCursor = try c.decodeIfPresent(Bool.self, forKey: .freezeCursor) ?? d.freezeCursor
        preciseSliding = try c.decodeIfPresent(Bool.self, forKey: .preciseSliding) ?? d.preciseSliding
        fineControlWithModifiers = try c.decodeIfPresent(Bool.self, forKey: .fineControlWithModifiers) ?? d.fineControlWithModifiers
        hapticsEnabled = try c.decodeIfPresent(Bool.self, forKey: .hapticsEnabled) ?? d.hapticsEnabled
        hapticStrength = try c.decodeIfPresent(HapticStrength.self, forKey: .hapticStrength) ?? d.hapticStrength
        topLeftCornerAction = try c.decodeIfPresent(CornerAction.self, forKey: .topLeftCornerAction) ?? d.topLeftCornerAction
        topRightCornerAction = try c.decodeIfPresent(CornerAction.self, forKey: .topRightCornerAction) ?? d.topRightCornerAction
        bottomLeftCornerAction = try c.decodeIfPresent(CornerAction.self, forKey: .bottomLeftCornerAction) ?? d.bottomLeftCornerAction
        bottomRightCornerAction = try c.decodeIfPresent(CornerAction.self, forKey: .bottomRightCornerAction) ?? d.bottomRightCornerAction
        topLeftCornerEnabled = try c.decodeIfPresent(Bool.self, forKey: .topLeftCornerEnabled) ?? d.topLeftCornerEnabled
        let legacyQuickMute = try legacy.decodeIfPresent(Bool.self, forKey: .quickMuteEnabled)
        topRightCornerEnabled = try c.decodeIfPresent(Bool.self, forKey: .topRightCornerEnabled)
            ?? legacyQuickMute
            ?? d.topRightCornerEnabled
        bottomLeftCornerEnabled = try c.decodeIfPresent(Bool.self, forKey: .bottomLeftCornerEnabled) ?? d.bottomLeftCornerEnabled
        bottomRightCornerEnabled = try c.decodeIfPresent(Bool.self, forKey: .bottomRightCornerEnabled) ?? d.bottomRightCornerEnabled
        leftMiddleApp = Self.validMiddleApp(try? c.decode(EdgeMiddleApp.self, forKey: .leftMiddleApp), fallback: d.leftMiddleApp)
        rightMiddleApp = Self.validMiddleApp(try? c.decode(EdgeMiddleApp.self, forKey: .rightMiddleApp), fallback: d.rightMiddleApp)
        topMiddleApp = Self.validMiddleApp(try? c.decode(EdgeMiddleApp.self, forKey: .topMiddleApp), fallback: d.topMiddleApp)
        bottomMiddleApp = Self.validMiddleApp(try? c.decode(EdgeMiddleApp.self, forKey: .bottomMiddleApp), fallback: d.bottomMiddleApp)
        leftMiddleEnabled = try c.decodeIfPresent(Bool.self, forKey: .leftMiddleEnabled) ?? d.leftMiddleEnabled
        rightMiddleEnabled = try c.decodeIfPresent(Bool.self, forKey: .rightMiddleEnabled) ?? d.rightMiddleEnabled
        topMiddleEnabled = try c.decodeIfPresent(Bool.self, forKey: .topMiddleEnabled) ?? d.topMiddleEnabled
        bottomMiddleEnabled = try c.decodeIfPresent(Bool.self, forKey: .bottomMiddleEnabled) ?? d.bottomMiddleEnabled
        mediaStripReverse = try c.decodeIfPresent(Bool.self, forKey: .mediaStripReverse) ?? d.mediaStripReverse
        tapToPlayEnabled = try c.decodeIfPresent(Bool.self, forKey: .tapToPlayEnabled) ?? d.tapToPlayEnabled
        tripleTapPlayPause = try c.decodeIfPresent(Bool.self, forKey: .tripleTapPlayPause) ?? d.tripleTapPlayPause
        let decodedTypingTapCooldown = try c.decodeIfPresent(Double.self, forKey: .typingTapCooldown) ?? d.typingTapCooldown
        typingTapCooldown = decodedTypingTapCooldown.isFinite
            ? min(max(decodedTypingTapCooldown, 0), 1.5)
            : d.typingTapCooldown
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? d.showMenuBarIcon
        openAtLogin = try c.decodeIfPresent(Bool.self, forKey: .openAtLogin) ?? d.openAtLogin
        if let entries = try? c.decodeIfPresent([LossyDecodable<PausedApp>].self, forKey: .pausedApps) {
            var apps: [PausedApp] = []
            for entry in entries {
                guard let app = entry.value,
                      !app.bundleIdentifier.isEmpty,
                      !apps.contains(where: { $0.bundleIdentifier == app.bundleIdentifier }) else {
                    continue
                }
                apps.append(app)
            }
            pausedApps = apps
        } else {
            pausedApps = d.pausedApps
        }
        musicBehaviorEnabled = try c.decodeIfPresent(Bool.self, forKey: .musicBehaviorEnabled) ?? d.musicBehaviorEnabled
        musicYouTubePauseEnabled = try c.decodeIfPresent(Bool.self, forKey: .musicYouTubePauseEnabled) ?? d.musicYouTubePauseEnabled
        musicAnyBrowserAudioEnabled = try c.decodeIfPresent(Bool.self, forKey: .musicAnyBrowserAudioEnabled) ?? d.musicAnyBrowserAudioEnabled
        musicTriggerAppsEnabled = try c.decodeIfPresent(Bool.self, forKey: .musicTriggerAppsEnabled) ?? d.musicTriggerAppsEnabled
        if let entries = try? c.decodeIfPresent([LossyDecodable<MusicBehaviorApp>].self, forKey: .musicTriggerApps) {
            musicTriggerApps = Self.validMusicApps(entries)
        } else {
            musicTriggerApps = d.musicTriggerApps
        }
        musicSourceMode = (try? c.decode(MusicSourceMode.self, forKey: .musicSourceMode)) ?? d.musicSourceMode
        if let entries = try? c.decodeIfPresent([LossyDecodable<MusicBehaviorApp>].self, forKey: .musicSourceApps) {
            musicSourceApps = Self.validMusicApps(entries)
        } else {
            musicSourceApps = d.musicSourceApps
        }
        pausedUntilResumed = try c.decodeIfPresent(Bool.self, forKey: .pausedUntilResumed) ?? d.pausedUntilResumed
        pausedUntil = try c.decodeIfPresent(Date.self, forKey: .pausedUntil) ?? d.pausedUntil
        hasCompletedSetup = try c.decodeIfPresent(Bool.self, forKey: .hasCompletedSetup) ?? d.hasCompletedSetup
    }

    /// Keeps usable, unique selected apps while skipping malformed or duplicate
    /// entries from a hand-edited or older settings file.
    private static func validMusicApps(_ entries: [LossyDecodable<MusicBehaviorApp>]) -> [MusicBehaviorApp] {
        var apps: [MusicBehaviorApp] = []
        for entry in entries {
            guard let app = entry.value,
                  !app.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !apps.contains(where: { $0.bundleIdentifier == app.bundleIdentifier }) else {
                continue
            }
            apps.append(app)
        }
        return apps
    }

    /// Validates one decoded middle-edge app, falling back to its default when
    /// the key is missing or malformed so a bad entry never discards the other
    /// settings.
    private static func validMiddleApp(
        _ app: EdgeMiddleApp?,
        fallback: EdgeMiddleApp
    ) -> EdgeMiddleApp {
        guard let app,
              !app.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !app.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return fallback
        }
        return app
    }

    // MARK: - Pause

    /// The pause configured in the menu bar, ignoring whether a timed pause
    /// has already expired.
    public var pauseOption: PauseOption {
        if pausedUntilResumed { return .untilResumed }
        if let pausedUntil { return .timed(until: pausedUntil) }
        return .none
    }

    /// Whether gestures are paused by the menu-bar pause right now.
    public func isPaused(at date: Date = Date()) -> Bool {
        switch pauseOption {
        case .none:
            return false
        case .untilResumed:
            return true
        case let .timed(until):
            return until > date
        }
    }

    /// Starts a timed menu-bar pause (one hour in the UI).
    public mutating func pause(for duration: TimeInterval, from date: Date = Date()) {
        pausedUntilResumed = false
        pausedUntil = date.addingTimeInterval(duration)
    }

    /// Pauses until the user chooses Resume.
    public mutating func pauseIndefinitely() {
        pausedUntilResumed = true
        pausedUntil = nil
    }

    /// Ends any menu-bar pause and resumes gestures.
    public mutating func resume() {
        pausedUntilResumed = false
        pausedUntil = nil
    }

    /// Clears a timed pause once its time is up. Returns whether anything changed.
    @discardableResult
    public mutating func clearExpiredPause(at date: Date = Date()) -> Bool {
        guard !pausedUntilResumed, let pausedUntil, pausedUntil <= date else { return false }
        self.pausedUntil = nil
        return true
    }

    /// Whether gestures are paused in the app with this bundle identifier.
    public func isPaused(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else { return false }
        return pausedApps.contains { $0.bundleIdentifier == bundleIdentifier }
    }

    /// Adds an app to the pause list, replacing an existing entry with the same
    /// bundle identifier so its display name can update.
    public mutating func addPausedApp(_ app: PausedApp) {
        guard !app.bundleIdentifier.isEmpty else { return }
        if let index = pausedApps.firstIndex(where: { $0.bundleIdentifier == app.bundleIdentifier }) {
            pausedApps[index] = app
        } else {
            pausedApps.append(app)
        }
    }

    /// Removes the app with this bundle identifier from the pause list.
    public mutating func removePausedApp(bundleIdentifier: String) {
        pausedApps.removeAll { $0.bundleIdentifier == bundleIdentifier }
    }

    /// The action configured for a given edge.
    public func action(for edge: Edge) -> EdgeAction {
        switch edge {
        case .left: return leftEdge
        case .right: return rightEdge
        case .bottom: return bottomEdge
        case .top: return topEdge
        }
    }

    /// Assigns an action to an edge.
    public mutating func setAction(_ action: EdgeAction, for edge: Edge) {
        switch edge {
        case .left: leftEdge = action
        case .right: rightEdge = action
        case .bottom: bottomEdge = action
        case .top: topEdge = action
        }
    }

    /// Whether the given edge is enabled.
    public func isEdgeEnabled(_ edge: Edge) -> Bool {
        switch edge {
        case .left: return leftEdgeEnabled
        case .right: return rightEdgeEnabled
        case .bottom: return bottomEdgeEnabled
        case .top: return topEdgeEnabled
        }
    }

    /// Enables or disables an edge.
    public mutating func setEdgeEnabled(_ enabled: Bool, for edge: Edge) {
        switch edge {
        case .left: leftEdgeEnabled = enabled
        case .right: rightEdgeEnabled = enabled
        case .bottom: bottomEdgeEnabled = enabled
        case .top: topEdgeEnabled = enabled
        }
    }

    /// The action configured for a corner double-tap.
    public func action(for corner: Corner) -> CornerAction {
        switch corner {
        case .topLeft: return topLeftCornerAction
        case .topRight: return topRightCornerAction
        case .bottomLeft: return bottomLeftCornerAction
        case .bottomRight: return bottomRightCornerAction
        }
    }

    /// Assigns a corner double-tap action.
    public mutating func setAction(_ action: CornerAction, for corner: Corner) {
        switch corner {
        case .topLeft: topLeftCornerAction = action
        case .topRight: topRightCornerAction = action
        case .bottomLeft: bottomLeftCornerAction = action
        case .bottomRight: bottomRightCornerAction = action
        }
    }

    /// Whether the given corner's double-tap action is enabled.
    public func isCornerEnabled(_ corner: Corner) -> Bool {
        switch corner {
        case .topLeft: return topLeftCornerEnabled
        case .topRight: return topRightCornerEnabled
        case .bottomLeft: return bottomLeftCornerEnabled
        case .bottomRight: return bottomRightCornerEnabled
        }
    }

    /// Enables or disables a corner double-tap action.
    public mutating func setCornerEnabled(_ enabled: Bool, for corner: Corner) {
        switch corner {
        case .topLeft: topLeftCornerEnabled = enabled
        case .topRight: topRightCornerEnabled = enabled
        case .bottomLeft: bottomLeftCornerEnabled = enabled
        case .bottomRight: bottomRightCornerEnabled = enabled
        }
    }

    /// The app launched by double-tapping the middle of an edge.
    public func middleApp(for edge: Edge) -> EdgeMiddleApp {
        switch edge {
        case .left: return leftMiddleApp
        case .right: return rightMiddleApp
        case .top: return topMiddleApp
        case .bottom: return bottomMiddleApp
        }
    }

    /// Assigns the app launched by double-tapping an edge's middle.
    public mutating func setMiddleApp(_ app: EdgeMiddleApp, for edge: Edge) {
        switch edge {
        case .left: leftMiddleApp = app
        case .right: rightMiddleApp = app
        case .top: topMiddleApp = app
        case .bottom: bottomMiddleApp = app
        }
    }

    /// Whether middle double-tap app launching is enabled for an edge.
    public func isMiddleEnabled(_ edge: Edge) -> Bool {
        switch edge {
        case .left: return leftMiddleEnabled
        case .right: return rightMiddleEnabled
        case .top: return topMiddleEnabled
        case .bottom: return bottomMiddleEnabled
        }
    }

    /// Enables or disables middle double-tap app launching for an edge.
    public mutating func setMiddleEnabled(_ enabled: Bool, for edge: Edge) {
        switch edge {
        case .left: leftMiddleEnabled = enabled
        case .right: rightMiddleEnabled = enabled
        case .top: topMiddleEnabled = enabled
        case .bottom: bottomMiddleEnabled = enabled
        }
    }

    /// Whether any enabled edge uses media keys and therefore needs
    /// Accessibility permission.
    public var hasEnabledMediaEdge: Bool {
        Edge.allCases.contains { isEdgeEnabled($0) && action(for: $0) == .media }
    }

    /// Whether any enabled edge controls volume or brightness.
    public var hasEnabledLevelEdge: Bool {
        Edge.allCases.contains { edge in
            guard isEdgeEnabled(edge) else { return false }
            let action = action(for: edge)
            return action == .volume || action == .brightness
        }
    }

    /// Whether any enabled corner toggles mute.
    public var hasEnabledMuteCorner: Bool {
        Corner.allCases.contains { isCornerEnabled($0) && action(for: $0) == .mute }
    }

    /// Whether any gesture needs Accessibility: media keys always need it, and
    /// volume, brightness and mute need it while the HUD is shown so the
    /// native macOS HUD can be replayed as key presses.
    public var requiresAccessibility: Bool {
        hasEnabledMediaEdge
            || hasEnabledLevelEdge
            || hasEnabledMuteCorner
    }

    // MARK: - Music Behavior

    /// Whether Music Behavior is on and has at least one active trigger.
    public var hasMusicBehaviorWork: Bool {
        guard musicBehaviorEnabled else { return false }
        if musicYouTubePauseEnabled || musicAnyBrowserAudioEnabled { return true }
        return musicTriggerAppsEnabled && !musicTriggerApps.isEmpty
    }

    /// Whether a bundle identifier is one of the selected trigger apps.
    public func isMusicTriggerApp(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier, !bundleIdentifier.isEmpty else { return false }
        return musicTriggerApps.contains { $0.bundleIdentifier == bundleIdentifier }
    }

    /// Adds or updates a trigger app, keeping the list unique by bundle id.
    public mutating func addMusicTriggerApp(_ app: MusicBehaviorApp) {
        guard !app.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let index = musicTriggerApps.firstIndex(where: { $0.bundleIdentifier == app.bundleIdentifier }) {
            musicTriggerApps[index] = app
        } else {
            musicTriggerApps.append(app)
        }
    }

    /// Removes a trigger app.
    public mutating func removeMusicTriggerApp(bundleIdentifier: String) {
        musicTriggerApps.removeAll { $0.bundleIdentifier == bundleIdentifier }
    }

    /// Whether a media app is an eligible background-music source under the
    /// current source mode. A missing bundle id can only match in any-detected
    /// mode.
    public func isMusicSourceEligible(bundleIdentifier: String?) -> Bool {
        switch musicSourceMode {
        case .anyDetected:
            return true
        case .selected:
            guard let bundleIdentifier, !bundleIdentifier.isEmpty else { return false }
            return musicSourceApps.contains { $0.bundleIdentifier == bundleIdentifier }
        }
    }

    /// Adds or updates a selected music source app.
    public mutating func addMusicSourceApp(_ app: MusicBehaviorApp) {
        guard !app.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if let index = musicSourceApps.firstIndex(where: { $0.bundleIdentifier == app.bundleIdentifier }) {
            musicSourceApps[index] = app
        } else {
            musicSourceApps.append(app)
        }
    }

    /// Removes a selected music source app.
    public mutating func removeMusicSourceApp(bundleIdentifier: String) {
        musicSourceApps.removeAll { $0.bundleIdentifier == bundleIdentifier }
    }
}

/// Observable wrapper around `Settings` that persists on every change.
public final class SettingsStore: ObservableObject {
    public static let shared = SettingsStore()

    private static let key = "io.github.aakku106.hotedge.settings.v1"

    /// Settings written by both older apps live under the old SlideSense key.
    private static let legacyKey = "io.github.slidesense.settings.v1"
    /// Old preference domains in priority order: SwipePad (the direct
    /// predecessor), then SlideSense (the original app). The XHotEdge
    /// developer domain is deliberately absent: production HotEdge must never
    /// copy settings from the local test build.
    static let legacyDomainIdentifiers = [
        "io.github.m-alixon.swipepad",
        "io.github.slidesense"
    ]

    /// Whether this store belongs to the local XHotEdge developer test build.
    /// XHotEdge always keeps the menu bar icon visible and never opens at
    /// login, even when copied settings say otherwise.
    public let isDeveloperBuild: Bool

    /// Serializes reads/writes of `storedSettings`: the touch thread reads
    /// settings while the UI edits them on the main thread.
    private let settingsLock = NSRecursiveLock()
    private var storedSettings: Settings

    /// SwiftUI observes this manually rather than through `@Published` so it
    /// is sent after `settingsLock` has been released.
    public let objectWillChange = ObservableObjectPublisher()

    public var settings: Settings {
        get {
            settingsLock.lock()
            defer { settingsLock.unlock() }
            var value = storedSettings
            if isDeveloperBuild {
                value.applyDeveloperBuildOverrides()
            }
            return value
        }
        set {
            settingsLock.lock()
            var normalized = newValue
            if isDeveloperBuild {
                normalized.applyDeveloperBuildOverrides()
            }
            // Enforce mutual exclusivity: only one of YouTube Pause / Any
            // Browser Audio can be active at a time. Toggling either one on
            // disables the other; toggling one off leaves the other untouched.
            // The direction comes from the change against the previous
            // settings, so the toggle the user just turned on always wins.
            let youTubePauseTurnedOn = normalized.musicYouTubePauseEnabled
                && !storedSettings.musicYouTubePauseEnabled
            let anyBrowserAudioTurnedOn = normalized.musicAnyBrowserAudioEnabled
                && !storedSettings.musicAnyBrowserAudioEnabled
            if youTubePauseTurnedOn && !anyBrowserAudioTurnedOn {
                normalized.musicAnyBrowserAudioEnabled = false
            } else if anyBrowserAudioTurnedOn {
                normalized.musicYouTubePauseEnabled = false
            } else if normalized.musicYouTubePauseEnabled
                && normalized.musicAnyBrowserAudioEnabled {
                // Neither was toggled in this write (e.g. reassigning a value
                // that still carries both): Any Browser Audio takes precedence,
                // matching the pre-exclusivity runtime behavior.
                normalized.musicYouTubePauseEnabled = false
            }
            guard normalized != storedSettings else {
                settingsLock.unlock()
                return
            }
            storedSettings = normalized
            save()
            settingsLock.unlock()
            objectWillChange.send()
            NotificationCenter.default.post(name: .hotEdgeSettingsDidChange, object: self)
        }
    }

    private let defaults: UserDefaults

    /// - Parameters:
    ///   - defaults: Where HotEdge stores its settings.
    ///   - legacyDefaults: Old apps' defaults to migrate from on first launch,
    ///     in priority order (SwipePad, then SlideSense). Defaults to those
    ///     domains only for the real standard defaults, so tests and
    ///     `--demo-hud` never read or write real preferences.
    ///   - isDeveloperBuild: Whether this is the XHotEdge developer test build.
    public init(
        defaults: UserDefaults = .standard,
        legacyDefaults: [UserDefaults]? = nil,
        isDeveloperBuild: Bool = HotEdgeBuild.isDeveloperBuild
    ) {
        self.defaults = defaults
        self.isDeveloperBuild = isDeveloperBuild
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            let normalized = Self.normalized(decoded, isDeveloperBuild: isDeveloperBuild)
            storedSettings = normalized
            if normalized != decoded {
                save()
            }
            return
        }

        // Try each old app in order, skipping missing or malformed data so a
        // corrupt SwipePad file still falls back to SlideSense.
        for legacy in legacyDefaults ?? Self.defaultLegacyDefaults(for: defaults) {
            guard let data = legacy.data(forKey: Self.legacyKey),
                  let decoded = try? JSONDecoder().decode(Settings.self, from: data) else {
                continue
            }
            let normalized = Self.normalized(decoded, isDeveloperBuild: isDeveloperBuild)
            storedSettings = normalized
            if let normalizedData = try? JSONEncoder().encode(normalized) {
                defaults.set(normalizedData, forKey: Self.key)
            } else {
                defaults.set(data, forKey: Self.key)
            }
            return
        }

        storedSettings = Self.normalized(Settings(), isDeveloperBuild: isDeveloperBuild)
    }

    private static func normalized(_ settings: Settings, isDeveloperBuild: Bool) -> Settings {
        var copy = settings
        // Settings persisted before the browser toggles became mutually
        // exclusive may carry both. Any Browser Audio took precedence at
        // runtime back then, so normalize to it and drop YouTube Pause.
        if copy.musicYouTubePauseEnabled && copy.musicAnyBrowserAudioEnabled {
            copy.musicYouTubePauseEnabled = false
        }
        if isDeveloperBuild {
            copy.applyDeveloperBuildOverrides()
        }
        return copy
    }

    private static func defaultLegacyDefaults(for defaults: UserDefaults) -> [UserDefaults] {
        guard defaults === UserDefaults.standard else { return [] }
        return legacyDomainIdentifiers
            .filter { !HotEdgeBuild.isDeveloper(identifier: $0) }
            .compactMap { UserDefaults(suiteName: $0) }
    }

    public func save() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }

    public func resetToDefaults() {
        settings = Settings()
    }
}

private extension Settings {
    /// XHotEdge is a local developer test build: it always keeps the menu bar
    /// item visible and never registers itself to open at login.
    mutating func applyDeveloperBuildOverrides() {
        showMenuBarIcon = true
        openAtLogin = false
    }
}

public extension Notification.Name {
    static let hotEdgeSettingsDidChange = Notification.Name("io.github.aakku106.hotedge.settingsDidChange")
}

/// Decodes a value when possible and yields `nil` otherwise, so one bad entry
/// in an array does not discard the rest or the whole settings file.
private struct LossyDecodable<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}
