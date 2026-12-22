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
        /// Fixed sidebar width, matching the System Settings source list.
        static let sidebarWidth: CGFloat = 220

        /// Width of the detail pane; forms are measured at this width.
        static let detailWidth: CGFloat = 540

        /// Total content width: sidebar plus detail pane.
        static let width: CGFloat = sidebarWidth + detailWidth

        /// The base content height, and the fixed height shared by every pane
        /// once `measuredHeight()` fits the tallest pane at `detailWidth`. A
        /// window that changes size when the user switches panes is the Apple
        /// anti-pattern; this one never moves.
        ///
        /// These are content layout heights (excluding the titlebar, which the
        /// full-size sidebar extends under). Measured at 540 pt wide with the
        /// footnotes wrapped; 515 is the floor, and taller panes grow the fixed
        /// window at creation.
        static let height: CGFloat = 515

        /// Dynamic lists (the Paused Apps section) scroll inside the form
        /// instead of stretching the fixed window past the screen.
        static let maximumHeight: CGFloat = 720

        static let autosaveName = "HotEdgeSettingsWindow"
    }

    /// The documented, fixed content size of the settings window.
    public static var contentSize: NSSize {
        NSSize(width: Layout.width, height: Layout.height)
    }

    private let store: SettingsStore
    private let permissionState: PermissionState
    private let onQuit: () -> Void
    private let model = SettingsWindowModel()
    private var window: NSWindow?
    private var hostingController: NSHostingController<SettingsRootView>?

    // MARK: - Lifecycle

    public init(
        store: SettingsStore,
        onQuit: @escaping () -> Void = { NSApp.terminate(nil) }
    ) {
        self.store = store
        self.permissionState = PermissionState()
        self.onQuit = onQuit
    }

    /// Injection point for tests and snapshots (e.g. to render the granted state).
    init(
        store: SettingsStore,
        permissionState: PermissionState,
        onQuit: @escaping () -> Void = { NSApp.terminate(nil) }
    ) {
        self.store = store
        self.permissionState = permissionState
        self.onQuit = onQuit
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

        let contentHeight = measuredHeight()
        let size = NSSize(width: Layout.width, height: contentHeight)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "HotEdge Settings"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentViewController = hosting
        window.setContentSize(size)

        // The full-size content view lets the sidebar material extend under
        // the titlebar, but `setContentSize` then sets the full content view
        // (including the titlebar). Grow it by the titlebar height so the
        // usable content layout rect still matches `size`.
        let chromeHeight = max(contentHeight - window.contentLayoutRect.height, 0)
        window.setContentSize(NSSize(width: Layout.width, height: contentHeight + chromeHeight))
        window.tabbingMode = .disallowed

        // Restore the last position, otherwise centre on the first show.
        let restored = window.setFrameUsingName(Layout.autosaveName)
        _ = window.setFrameAutosaveName(Layout.autosaveName)
        if restored {
            // Older releases saved a narrower, non-full-size frame; keep the
            // restored position but enforce the current layout size.
            window.setContentSize(NSSize(width: Layout.width, height: contentHeight + chromeHeight))
        } else {
            window.center()
        }

        return window
    }

    // MARK: - Measurement

    /// Fitting height of every tab at the shared window width. Exposed so the
    /// tests can verify that no tab is clipped by the fixed window height.
    static func measuredHeights(
        store: SettingsStore,
        permissionState: PermissionState
    ) -> [(tab: SettingsTab, height: CGFloat)] {
        SettingsTab.allCases.map { tab in
            (tab, fittingHeight(of: tab, store: store, permissionState: permissionState))
        }
    }

    static func fittingHeight(
        of tab: SettingsTab,
        store: SettingsStore,
        permissionState: PermissionState
    ) -> CGFloat {
        guard tab == .general else {
            return fittingHeightWithoutMusicBehavior(
                of: tab,
                store: store,
                permissionState: permissionState
            )
        }

        let rootHeight = fittingHeightWithoutMusicBehavior(
            of: tab,
            store: store,
            permissionState: permissionState
        )
        return max(rootHeight, musicBehaviorFittingHeight(store: store, permissionState: permissionState))
    }

    /// Measures the pushed Music Behavior screen, including the taller
    /// selected-sources layout and a representative trigger list.
    static func musicBehaviorFittingHeight(
        store: SettingsStore,
        permissionState: PermissionState
    ) -> CGFloat {
        var heights: [CGFloat] = [
            regionFittingHeight(
                of: .general,
                region: .leftEdge,
                store: store,
                permissionState: permissionState,
                musicBehaviorShown: true
            )
        ]
        let selected = variantStore(from: store) { settings in
            settings.musicBehaviorEnabled = true
            settings.musicSourceMode = .selected
            if settings.musicSourceApps.isEmpty {
                settings.musicSourceApps = [.spotify, .music]
            }
            if settings.musicTriggerApps.isEmpty {
                settings.addMusicTriggerApp(MusicBehaviorApp(bundleIdentifier: "com.apple.Safari", name: "Safari"))
            }
        }
        heights.append(
            regionFittingHeight(
                of: .general,
                region: .leftEdge,
                store: selected,
                permissionState: permissionState,
                musicBehaviorShown: true
            )
        )
        let anyBrowser = variantStore(from: store) { settings in
            settings.musicBehaviorEnabled = true
            settings.musicAnyBrowserAudioEnabled = true
            settings.musicSourceMode = .selected
            if settings.musicSourceApps.isEmpty {
                settings.musicSourceApps = [.spotify, .music]
            }
            if settings.musicTriggerApps.isEmpty {
                settings.addMusicTriggerApp(MusicBehaviorApp(bundleIdentifier: "com.apple.Safari", name: "Safari"))
            }
        }
        heights.append(
            regionFittingHeight(
                of: .general,
                region: .leftEdge,
                store: anyBrowser,
                permissionState: permissionState,
                musicBehaviorShown: true
            )
        )
        return heights.max() ?? 0
    }

    private static func fittingHeightWithoutMusicBehavior(
        of tab: SettingsTab,
        store: SettingsStore,
        permissionState: PermissionState
    ) -> CGFloat {
        guard tab == .trackpad else {
            return regionFittingHeight(
                of: tab,
                region: .leftEdge,
                store: store,
                permissionState: permissionState
            )
        }

        // The custom configurator shows extra controls for some selected
        // regions and some assignments (Media edges add related toggles and
        // long corner summaries wrap differently), so measure every region
        // and every action assignment and fit the tallest one.
        var heights: [CGFloat] = []
        for region in TrackpadRegion.allCases {
            if let edge = region.edge {
                for action in EdgeAction.allCases {
                    let variant = variantStore(from: store) { $0.setAction(action, for: edge) }
                    heights.append(
                        regionFittingHeight(
                            of: tab,
                            region: region,
                            store: variant,
                            permissionState: permissionState
                        )
                    )
                }
            } else if let corner = region.corner {
                for action in CornerAction.allCases {
                    let variant = variantStore(from: store) { $0.setAction(action, for: corner) }
                    heights.append(
                        regionFittingHeight(
                            of: tab,
                            region: region,
                            store: variant,
                            permissionState: permissionState
                        )
                    )
                }
            } else {
                heights.append(
                    regionFittingHeight(
                        of: tab,
                        region: region,
                        store: store,
                        permissionState: permissionState
                    )
                )
            }
        }
        return heights.max() ?? 0
    }

    /// A throwaway store with one settings mutation applied, used to measure
    /// the tallest configurator layout without touching the live store.
    private static func variantStore(
        from store: SettingsStore,
        mutate: (inout Settings) -> Void
    ) -> SettingsStore {
        let suiteName = "HotEdgeMeasure.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else { return store }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let variant = SettingsStore(
            defaults: defaults,
            legacyDefaults: [],
            isDeveloperBuild: store.isDeveloperBuild
        )
        var settings = store.settings
        mutate(&settings)
        variant.settings = settings
        return variant
    }

    static func regionFittingHeight(
        of tab: SettingsTab,
        region: TrackpadRegion,
        store: SettingsStore,
        permissionState: PermissionState,
        musicBehaviorShown: Bool = false
    ) -> CGFloat {
        // Pinning the width is what makes this useful: without it SwiftUI
        // reports the form's natural width (wider than the pane) and the
        // footnotes would not be wrapped, so the height would come out short.
        //
        // Only the detail pane is measured: the sidebar shares the window's
        // height instead of adding to it, and the titlebar overlays the
        // content layout rect rather than consuming content height.
        let view = SettingsDetailView(
            tab: tab,
            store: store,
            permissionState: permissionState,
            musicBehaviorShown: musicBehaviorShown,
            initialRegion: region,
            onQuit: {},
            onShowMusicBehavior: {},
            onBackToGeneral: {}
        )
        .frame(width: Layout.detailWidth)
        let hosting = NSHostingView(rootView: view)
        hosting.layoutSubtreeIfNeeded()
        return hosting.fittingSize.height
    }

    /// The window height: the tallest tab, but never below the documented
    /// size, so the window only ever grows if a tab outgrows its budget, and
    /// never beyond `maximumHeight` so long app lists stay scrollable.
    private func measuredHeight() -> CGFloat {
        let tallest = Self.measuredHeights(store: store, permissionState: permissionState)
            .map(\.height)
            .max() ?? Layout.height
        return max(Layout.height, min(tallest.rounded(.up), Layout.maximumHeight))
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
