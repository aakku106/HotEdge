import AppKit
import Foundation

public protocol StatusItemDataSource: AnyObject {
    var volumeLevel: Double { get }
    var brightnessLevel: Double { get }
    var isMuted: Bool { get }
    func requestSettings()
    func requestQuit()
}

/// The menu bar item and its menu.
///
/// The menu is deliberately minimal — two live readouts, an enable switch,
/// Settings and Quit — and is built exactly once. `refresh()` only rewrites
/// item titles and state, so it stays cheap when called every second and
/// keeps working while the menu is open.
public final class StatusItemController {
    private let store: SettingsStore
    private weak var dataSource: StatusItemDataSource?

    private var statusItem: NSStatusItem?
    private let menuDelegate = PlainTextMenuDelegate()

    // Menu items whose contents are updated in place by `refresh()`.
    private var volumeItem: NSMenuItem?
    private var brightnessItem: NSMenuItem?
    private var enabledItem: NSMenuItem?
    private var resumeItem: NSMenuItem?
    private var pauseOneHourItem: NSMenuItem?
    private var pauseUntilResumedItem: NSMenuItem?

    private static let oneHourPauseDuration: TimeInterval = 60 * 60

    /// The installed menu, exposed for tests and snapshot tooling.
    var menu: NSMenu? { statusItem?.menu }

    /// Whether the item shows in the menu bar, exposed for tests.
    var isVisible: Bool { statusItem?.isVisible ?? false }

    /// Called just before the menu is displayed, so the app can refresh the
    /// live readouts without a timer running in the background.
    public var willOpen: (() -> Void)? {
        get { menuDelegate.onWillOpen }
        set { menuDelegate.onWillOpen = newValue }
    }

    // MARK: - Status item artwork

    /// 22×18 template artwork that matches the HotEdge app icon: a wide
    /// trackpad outline with bars on the left and right, and dimmer bars on
    /// the top and bottom. Template images are tinted by the menu bar.
    private static let enabledIcon = StatusItemController.makeIcon(alpha: 1.0)
    private static let disabledIcon = StatusItemController.makeIcon(alpha: 0.42)

    private static func makeIcon(alpha: CGFloat) -> NSImage {
        let size = NSSize(width: 22, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            let color = NSColor.black.withAlphaComponent(alpha)
            let dimColor = NSColor.black.withAlphaComponent(alpha * 0.55)

            // Trackpad outline
            color.setStroke()
            let outline = NSBezierPath(
                roundedRect: NSRect(x: 2.25, y: 3.25, width: 17.5, height: 11.5),
                xRadius: 3,
                yRadius: 3
            )
            outline.lineWidth = 1.5
            outline.stroke()

            // Left and right bars (volume and brightness)
            color.setFill()
            let leftBar = NSRect(x: 4.5, y: 6, width: 1.5, height: 6)
            let rightBar = NSRect(x: 16, y: 6, width: 1.5, height: 6)
            NSBezierPath(roundedRect: leftBar, xRadius: 0.75, yRadius: 0.75).fill()
            NSBezierPath(roundedRect: rightBar, xRadius: 0.75, yRadius: 0.75).fill()

            // Top and bottom bars (seeking and the media strip), a bit dimmer
            dimColor.setFill()
            let topBar = NSRect(x: 8, y: 11.5, width: 6, height: 1.25)
            let bottomBar = NSRect(x: 8, y: 5.25, width: 6, height: 1.25)
            NSBezierPath(roundedRect: topBar, xRadius: 0.625, yRadius: 0.625).fill()
            NSBezierPath(roundedRect: bottomBar, xRadius: 0.625, yRadius: 0.625).fill()
            return true
        }
        image.isTemplate = true
        return image
    }

    // MARK: - Lifecycle

    public init(store: SettingsStore, dataSource: StatusItemDataSource) {
        self.store = store
        self.dataSource = dataSource

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.imagePosition = .imageOnly
        item.button?.setAccessibilityLabel("HotEdge")
        statusItem = item

        buildMenu()
        refresh()
    }

    // MARK: - Refresh

    /// Cheap update called about once a second and after every settings change.
    /// Never rebuilds the menu, so an open menu keeps its highlight.
    public func refresh() {
        // XHotEdge must always keep a way back to Settings and Quit, even when
        // copied settings or a direct write try to hide the menu bar item.
        statusItem?.isVisible = store.isDeveloperBuild || store.settings.showMenuBarIcon
        updateButtonAppearance()
        updateReadouts()

        let settings = store.settings
        enabledItem?.state = settings.enabled ? .on : .off

        let now = Date()
        let paused = settings.isPaused(at: now)
        resumeItem?.isEnabled = paused
        if settings.pausedUntilResumed {
            pauseOneHourItem?.state = .off
            pauseUntilResumedItem?.state = .on
        } else if let until = settings.pausedUntil, until > now {
            pauseOneHourItem?.state = .on
            pauseUntilResumedItem?.state = .off
        } else {
            pauseOneHourItem?.state = .off
            pauseUntilResumedItem?.state = .off
        }
    }

    private func updateButtonAppearance() {
        guard let button = statusItem?.button else { return }
        let enabled = store.settings.enabled
        let icon = enabled ? Self.enabledIcon : Self.disabledIcon
        if button.image !== icon {
            button.image = icon
        }
        button.toolTip = enabled ? "HotEdge" : "HotEdge (Off)"
    }

    // MARK: - Readouts

    private func updateReadouts() {
        let volume = clamped(dataSource?.volumeLevel ?? 0)
        let brightness = clamped(dataSource?.brightnessLevel ?? 0)
        let muted = dataSource?.isMuted ?? false

        volumeItem?.attributedTitle = readout(
            label: "Volume",
            value: muted ? "Muted" : percent(volume)
        )
        brightnessItem?.attributedTitle = readout(
            label: "Brightness",
            value: percent(brightness)
        )
    }

    /// A menu row with the label on the left and the value right-aligned,
    /// like the informational rows in Apple's own menu extras.
    private func readout(label: String, value: String) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = [NSTextTab(textAlignment: .right, location: 190, options: [:])]

        let font = NSFont.monospacedDigitSystemFont(
            ofSize: NSFont.systemFontSize,
            weight: .regular
        )
        let title = NSMutableAttributedString(
            string: "\(label)\t\(value)",
            attributes: [
                .font: font,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: paragraph
            ]
        )
        if let range = title.string.range(of: value, options: .backwards) {
            title.addAttribute(
                .foregroundColor,
                value: NSColor.secondaryLabelColor,
                range: NSRange(range, in: title.string)
            )
        }
        return title
    }

    private func percent(_ value: Double) -> String {
        String(format: "%.0f%%", clamped(value) * 100)
    }

    private func clamped(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }

    // MARK: - Menu construction

    /// Builds the menu exactly once. Plain text only — no images, no bullets.
    private func buildMenu() {
        guard let statusItem else { return }

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = menuDelegate

        let volume = readoutItem()
        menu.addItem(volume)

        let brightness = readoutItem()
        menu.addItem(brightness)

        menu.addItem(.separator())

        let resume = actionItem(title: "Resume", action: #selector(resume))
        let pauseOneHour = actionItem(title: "Pause for 1 Hour", action: #selector(pauseForOneHour))
        let pauseUntilResumed = actionItem(title: "Pause Until Resumed", action: #selector(pauseUntilResumed))
        menu.addItem(resume)
        menu.addItem(pauseOneHour)
        menu.addItem(pauseUntilResumed)

        menu.addItem(.separator())

        let enabled = NSMenuItem(
            title: "Enabled",
            action: #selector(toggleEnabled),
            keyEquivalent: ""
        )
        enabled.target = self
        menu.addItem(enabled)

        let settings = NSMenuItem(
            title: "Settings…",
            action: #selector(openSettings),
            keyEquivalent: ","
        )
        settings.keyEquivalentModifierMask = .command
        settings.target = self
        // macOS attaches a gear symbol to items titled like Settings; the
        // menu is text-only by design.
        settings.image = nil
        menu.addItem(settings)

        menu.addItem(.separator())

        let quit = NSMenuItem(
            title: "Quit HotEdge",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quit.keyEquivalentModifierMask = .command
        quit.target = self
        menu.addItem(quit)

        volumeItem = volume
        brightnessItem = brightness
        enabledItem = enabled
        resumeItem = resume
        pauseOneHourItem = pauseOneHour
        pauseUntilResumedItem = pauseUntilResumed
        statusItem.menu = menu

        // AppKit decorates the "Settings…" item with a gear symbol as soon as
        // the menu is installed; clear every image so the menu is text-only.
        for item in menu.items where item.image != nil {
            item.image = nil
        }
    }

    /// A disabled, non-highlighting item used for the live level readouts.
    private func readoutItem() -> NSMenuItem {
        let item = NSMenuItem()
        item.isEnabled = false
        item.action = nil
        item.target = nil
        return item
    }

    private func actionItem(title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    // MARK: - Actions

    @objc private func toggleEnabled() {
        store.settings.enabled.toggle()
        refresh()
    }

    @objc private func resume() {
        store.settings.resume()
        refresh()
    }

    @objc private func pauseForOneHour() {
        store.settings.pause(for: Self.oneHourPauseDuration)
        refresh()
    }

    @objc private func pauseUntilResumed() {
        store.settings.pauseIndefinitely()
        refresh()
    }

    @objc private func openSettings() {
        dataSource?.requestSettings()
    }

    @objc private func quit() {
        dataSource?.requestQuit()
    }
}

// MARK: - Menu delegate

/// Strips the SF Symbol gear that macOS attaches to items with standard
/// titles such as "Settings…", keeping the menu plain text.
private final class PlainTextMenuDelegate: NSObject, NSMenuDelegate {
    var onWillOpen: (() -> Void)?

    func menuWillOpen(_ menu: NSMenu) {
        onWillOpen?()
        for item in menu.items where item.image != nil {
            item.image = nil
        }
    }
}
