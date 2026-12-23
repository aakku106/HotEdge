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

        /// Minimum content height on an unusually small screen.
        static let minimumHeight: CGFloat = 480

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
    private let screenFrameProvider: () -> NSRect?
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
            screenFrameProvider: {
                NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame
            }
        )
    }

    /// Injection points for tests and snapshots (e.g. to render the granted
    /// state or a fixed screen size).
    init(
        store: SettingsStore,
        permissionState: PermissionState,
        onQuit: @escaping () -> Void = { NSApp.terminate(nil) },
        screenFrameProvider: @escaping () -> NSRect? = {
            NSScreen.main?.visibleFrame ?? NSScreen.screens.first?.visibleFrame
        }
    ) {
        self.store = store
        self.permissionState = permissionState
        self.onQuit = onQuit
        self.screenFrameProvider = screenFrameProvider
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
        let contentHeight = targetContentHeight(chromeHeight: chromeHeight)
        let size = NSSize(width: Layout.width, height: contentHeight + chromeHeight)
        window.setContentSize(size)
        window.tabbingMode = .disallowed

        // Restore the last position, otherwise centre on the first show.
        let restored = window.setFrameUsingName(Layout.autosaveName)
        _ = window.setFrameAutosaveName(Layout.autosaveName)
        if restored {
            // Older releases saved a smaller frame; keep the restored position
            // but enforce the current System Settings-like size and keep it on screen.
            window.setContentSize(size)
            clampToVisibleScreen(window)
        } else {
            centerOnVisibleScreen(window)
        }

        return window
    }

    private func targetContentHeight(chromeHeight: CGFloat) -> CGFloat {
        guard let visible = screenFrameProvider(), visible.height > 0 else {
            return Layout.fallbackHeight
        }
        let frameHeight = max(Layout.minimumHeight, visible.height - Layout.screenInset)
        return max(Layout.minimumHeight, frameHeight - chromeHeight)
    }

    private func centerOnVisibleScreen(_ window: NSWindow) {
        guard let visible = screenFrameProvider() else {
            window.center()
            return
        }
        let frame = window.frame
        let origin = NSPoint(
            x: (visible.midX - frame.width / 2).rounded(),
            y: (visible.midY - frame.height / 2).rounded()
        )
        window.setFrameOrigin(origin)
    }

    private func clampToVisibleScreen(_ window: NSWindow) {
        guard let visible = screenFrameProvider() else { return }
        var frame = window.frame
        frame.origin.x = min(
            max(frame.origin.x, visible.minX),
            max(visible.maxX - frame.width, visible.minX)
        )
        frame.origin.y = min(
            max(frame.origin.y, visible.minY),
            max(visible.maxY - frame.height, visible.minY)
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
