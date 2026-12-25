import AppKit
import SwiftUI

/// Holds the settings window's state outside of SwiftUI so the app can drive
/// the selected tab programmatically.
final class SettingsWindowModel: ObservableObject {
    @Published var selection: SettingsTab = .edges
    /// Whether the General tab is showing the pushed Music Behavior screen.
    @Published var musicBehaviorShown = false

    func select(_ tab: SettingsTab) {
        musicBehaviorShown = false
        selection = tab
    }

    func showMusicBehavior() {
        selection = .general
        musicBehaviorShown = true
    }
}

/// Root of the hosted tree. It observes the window model so that
/// `selectTab(_:)` from outside SwiftUI re-renders the sidebar and detail,
/// while `SettingsView` itself keeps the plain `@Binding` API.
private struct SettingsRootView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var permissionState: PermissionState
    @ObservedObject var model: SettingsWindowModel
    var onQuit: () -> Void

    var body: some View {
        SettingsView(
            store: store,
            permissionState: permissionState,
            selection: $model.selection,
            musicBehaviorShown: $model.musicBehaviorShown,
            onQuit: onQuit
        )
    }
}

/// Hosts the SwiftUI settings window.
public final class SettingsWindowController {
    enum Layout {
        /// System Settings-style sidebar width.
        static let sidebarWidth: CGFloat = 232

        /// Width of the detail pane; forms are measured at this width.
        static let detailWidth: CGFloat = 508

        /// Total window width, matching System Settings's 740 pt width.
        static let width: CGFloat = sidebarWidth + detailWidth

        /// Fallback content height used when no screen can be queried.
        static let fallbackHeight: CGFloat = 720

        /// Keeps the window one point inside the visible screen area, matching
        /// how System Settings fills the display vertically.
        static let screenInset: CGFloat = 1

        static let autosaveName = "HotEdgeSettingsWindow"
    }

    /// Nominal content size: the System Settings width and fallback height.
    /// The actual window fills the available screen height like System Settings.
    public static var contentSize: NSSize {
        NSSize(width: Layout.width, height: Layout.fallbackHeight)
    }

    private let store: SettingsStore
    private let permissionState: PermissionState
    private let onQuit: () -> Void
    /// Returns the visible frame for the display containing `preferredFrame`
    /// (a restored window frame), or the current screen when no frame was
    /// restored or its display is unavailable. `nil` means no display could
    /// be queried.
    private let screenFrameProvider: (NSRect?) -> NSRect?
    /// Restores a saved window frame. Injectable so tests can simulate a
    /// window saved on another display.
    private let restoreWindowFrame: (NSWindow, String) -> Bool
    private let model = SettingsWindowModel()
    private var window: NSWindow?
    private var hostingController: NSHostingController<SettingsRootView>?

    // MARK: - Lifecycle

    public convenience init(
        store: SettingsStore,
        onQuit: @escaping () -> Void = { NSApp.terminate(nil) }
    ) {
        self.init(
            store: store,
            permissionState: PermissionState(),
            onQuit: onQuit,
            screenFrameProvider: Self.visibleScreenFrame,
            restoreWindowFrame: { $0.setFrameUsingName($1) }
        )
    }

    /// Injection points for tests and snapshots (e.g. to render the granted
    /// state or a fixed screen size).
    init(
        store: SettingsStore,
        permissionState: PermissionState,
        onQuit: @escaping () -> Void = { NSApp.terminate(nil) },
        screenFrameProvider: @escaping (NSRect?) -> NSRect? = SettingsWindowController.visibleScreenFrame,
        restoreWindowFrame: @escaping (NSWindow, String) -> Bool = { $0.setFrameUsingName($1) }
    ) {
        self.store = store
        self.permissionState = permissionState
        self.onQuit = onQuit
        self.screenFrameProvider = screenFrameProvider
        self.restoreWindowFrame = restoreWindowFrame
    }

    /// The visible frame of the display containing a restored window frame,
    /// falling back to the current screen when none does.
    static func visibleScreenFrame(for preferredFrame: NSRect?) -> NSRect? {
        let screens = NSScreen.screens
        if let preferredFrame {
            let matching = screens
                .map { ($0, Self.intersectionArea($0.frame, preferredFrame)) }
                .filter { $0.1 > 0 }
                .max { $0.1 < $1.1 }
            if let matching {
                return matching.0.visibleFrame
            }
        }
        return NSScreen.main?.visibleFrame ?? screens.first?.visibleFrame
    }

    private static func intersectionArea(_ lhs: NSRect, _ rhs: NSRect) -> CGFloat {
        let intersection = lhs.intersection(rhs)
        guard !intersection.isNull else { return 0 }
        return max(intersection.width, 0) * max(intersection.height, 0)
    }

    // MARK: - Presentation

    public func show() {
        let window = self.window ?? makeWindow()
        self.window = window

        store.settings.hasCompletedSetup = true
        permissionState.refresh()

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Selects a tab, creating the window if needed. Used by the app's
    /// snapshot tooling and by deep links from the menu.
    public func selectTab(_ tab: SettingsTab) {
        if window == nil {
            window = makeWindow()
        }
        model.select(tab)
    }

    /// Opens the Music Behavior subscreen in General. Used by tests, snapshots
    /// and future deep links.
    public func showMusicBehavior() {
        if window == nil {
            window = makeWindow()
        }
        model.showMusicBehavior()
    }

    /// Called by the coordinator so the window can update the permission row.
    public func refreshPermissionState() {
        permissionState.refresh()
    }

    // MARK: - Window

    private func makeWindow() -> NSWindow {
        let root = SettingsRootView(
            store: store,
            permissionState: permissionState,
            model: model,
            onQuit: onQuit
        )
        let hosting = NSHostingController(rootView: root)
        hosting.sizingOptions = []
        hostingController = hosting

        let fallbackSize = NSSize(width: Layout.width, height: Layout.fallbackHeight)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: fallbackSize),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "HotEdge Settings"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentViewController = hosting
        window.setContentSize(fallbackSize)

        // The full-size content view lets the sidebar material extend under
        // the titlebar, but `setContentSize` then sets the full content view
        // (including the titlebar). Account for that chrome so the usable
        // content layout height fills the screen like System Settings.
        let chromeHeight = max(Layout.fallbackHeight - window.contentLayoutRect.height, 0)
        window.tabbingMode = .disallowed

        // Restore the last frame, otherwise centre on the current screen.
        let restored = restoreWindowFrame(window, Layout.autosaveName)
        _ = window.setFrameAutosaveName(Layout.autosaveName)
        let restoredFrame = restored ? window.frame : nil
        let visibleFrame = screenFrameProvider(restoredFrame)
        let contentHeight = targetContentHeight(chromeHeight: chromeHeight, visibleFrame: visibleFrame)
        let requestedFrameHeight = contentHeight + chromeHeight
        let frameHeight = maximumFrameHeight(for: visibleFrame).map {
            min(requestedFrameHeight, $0)
        } ?? requestedFrameHeight
        let size = NSSize(width: Layout.width, height: frameHeight)

        if restoredFrame != nil {
            // Older releases saved a smaller frame; keep the restored position
            // on its display but enforce the current System Settings-like size.
            window.setContentSize(size)
            clampToVisibleScreen(window, visibleFrame: visibleFrame)
        } else {
            window.setContentSize(size)
            centerOnVisibleScreen(window, visibleFrame: visibleFrame)
        }

        return window
    }

    /// The tallest window frame that fits on the visible screen, leaving a
    /// one-point inset, or `nil` when no display could be queried.
    private func maximumFrameHeight(for visibleFrame: NSRect?) -> CGFloat? {
        guard let visibleFrame, visibleFrame.height > 0 else { return nil }
        return max(0, visibleFrame.height - Layout.screenInset)
    }

    private func targetContentHeight(chromeHeight: CGFloat, visibleFrame: NSRect?) -> CGFloat {
        guard let maximumFrameHeight = maximumFrameHeight(for: visibleFrame) else {
            return Layout.fallbackHeight
        }
        // Leave room for the titlebar chrome while keeping the final frame
        // within the display; on short screens the detail panes scroll inside
        // the smaller viewport instead of overflowing the visible area.
        return max(0, maximumFrameHeight - chromeHeight)
    }

    private func centerOnVisibleScreen(_ window: NSWindow, visibleFrame: NSRect?) {
        guard let visibleFrame else {
            window.center()
            return
        }
        let frame = window.frame
        let origin = NSPoint(
            x: (visibleFrame.midX - frame.width / 2).rounded(),
            y: (visibleFrame.midY - frame.height / 2).rounded()
        )
        window.setFrameOrigin(origin)
    }

    private func clampToVisibleScreen(_ window: NSWindow, visibleFrame: NSRect?) {
        guard let visibleFrame else { return }
        var frame = window.frame
        frame.origin.x = min(
            max(frame.origin.x, visibleFrame.minX),
            max(visibleFrame.maxX - frame.width, visibleFrame.minX)
        )
        frame.origin.y = min(
            max(frame.origin.y, visibleFrame.minY),
            max(visibleFrame.maxY - frame.height, visibleFrame.minY)
        )
        window.setFrameOrigin(frame.origin)
    }

    // MARK: - Testing hooks

    /// Creates the window without ordering it on screen.
    func prepareWindow() -> NSWindow {
        if let window { return window }
        let window = makeWindow()
        self.window = window
        return window
    }

    var selectedTab: SettingsTab { model.selection }
    var isShowingMusicBehavior: Bool { model.musicBehaviorShown }
}
