import AppKit
import SwiftUI
import XCTest

@testable import HotEdgeCore

@MainActor
final class SettingsWindowTests: XCTestCase {
    // MARK: - Fixtures

    private struct Fixture {
        let store: SettingsStore
        let defaults: UserDefaults
        let suiteName: String
    }

    private func makeFixture(isDeveloperBuild: Bool = false) -> Fixture {
        let suiteName = "HotEdgeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return Fixture(
            store: SettingsStore(defaults: defaults, isDeveloperBuild: isDeveloperBuild),
            defaults: defaults,
            suiteName: suiteName
        )
    }

    private func persistedSettings(_ fixture: Fixture) -> HotEdgeCore.Settings? {
        let domain = fixture.defaults.persistentDomain(forName: fixture.suiteName) ?? [:]
        for value in domain.values {
            guard let data = value as? Data else { continue }
            if let settings = try? JSONDecoder().decode(Settings.self, from: data) {
                return settings
            }
        }
        return nil
    }

    override func setUp() {
        super.setUp()
        _ = NSApplication.shared
    }

    // MARK: - Layout helpers

    /// Representative visible frame of a 1470×956 MacBook display, where
    /// System Settings is 740×922. Injecting it keeps layout assertions stable
    /// across the CI runner's virtual display and macOS font metric changes.
    private let referenceScreenFrame = NSRect(x: 0, y: 0, width: 1470, height: 923)

    /// A few points of slack for OS and SwiftUI metric differences; Settings
    /// layout is intentionally tolerant of small growth instead of pinning pixels.
    private let layoutSlack: CGFloat = 24

    private func makeController(
        store: SettingsStore,
        permissionState: PermissionState? = nil,
        screenFrame: NSRect? = nil,
        screenFrameProvider: ((NSRect?) -> NSRect?)? = nil,
        restoreWindowFrame: ((NSWindow, String) -> Bool)? = nil
    ) -> SettingsWindowController {
        let frame = screenFrame ?? referenceScreenFrame
        return SettingsWindowController(
            store: store,
            permissionState: permissionState ?? PermissionState(),
            screenFrameProvider: screenFrameProvider ?? { _ in frame },
            restoreWindowFrame: restoreWindowFrame ?? { $0.setFrameUsingName($1) }
        )
    }

    /// Measures the natural height of a detail pane at the current detail width.
    private func fittingHeight(
        of tab: SettingsTab,
        region: TrackpadRegion = .leftEdge,
        store: SettingsStore,
        permissionState: PermissionState,
        musicBehaviorShown: Bool = false
    ) -> CGFloat {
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
        .frame(width: SettingsWindowController.Layout.detailWidth)
        let hosting = NSHostingView(rootView: view)
        hosting.layoutSubtreeIfNeeded()
        return hosting.fittingSize.height
    }

    // MARK: - Window chrome

    func testWindowUsesSystemSettingsLikeSizeAndChrome() {
        let fixture = makeFixture()
        let controller = makeController(store: fixture.store)
        let window = controller.prepareWindow()

        XCTAssertEqual(window.title, "HotEdge Settings")
        XCTAssertEqual(window.titleVisibility, .hidden)
        XCTAssertEqual(
            window.contentLayoutRect.size.width,
            SettingsWindowController.Layout.width,
            accuracy: 1
        )
        XCTAssertEqual(window.frame.width, 740, accuracy: 2)

        // Like System Settings, the window fills the available screen height
        // (with a one-point inset), regardless of which pane is selected.
        XCTAssertEqual(
            window.frame.height,
            referenceScreenFrame.height - SettingsWindowController.Layout.screenInset,
            accuracy: 4
        )
        XCTAssertLessThanOrEqual(window.frame.height, referenceScreenFrame.height + 1)
        XCTAssertGreaterThan(window.contentLayoutRect.height, 600)

        XCTAssertTrue(window.styleMask.contains(.titled))
        XCTAssertTrue(window.styleMask.contains(.closable))
        XCTAssertFalse(window.styleMask.contains(.resizable))
        XCTAssertFalse(window.styleMask.contains(.miniaturizable))

        XCTAssertFalse(window.isReleasedWhenClosed)
        XCTAssertEqual(window.tabbingMode, .disallowed)
        XCTAssertTrue(window.styleMask.contains(.fullSizeContentView))
        XCTAssertTrue(window.titlebarAppearsTransparent)
        XCTAssertGreaterThan(
            window.contentView?.bounds.height ?? 0,
            window.contentLayoutRect.height,
            "The full-size content view extends under the titlebar"
        )
    }

    func testShortDisplayWindowNeverExceedsVisibleHeight() {
        let fixture = makeFixture()
        let shortScreen = NSRect(x: 0, y: 0, width: 1280, height: 480)
        let controller = makeController(store: fixture.store, screenFrame: shortScreen)
        let window = controller.prepareWindow()

        XCTAssertEqual(
            window.frame.height,
            shortScreen.height - SettingsWindowController.Layout.screenInset,
            accuracy: 2,
            "The window frame should stay within a short visible display"
        )
        XCTAssertLessThanOrEqual(window.frame.height, shortScreen.height)
        XCTAssertGreaterThan(window.contentLayoutRect.height, 0)
    }

    func testWindowWidthStaysCloseToSystemSettings() {
        XCTAssertEqual(
            SettingsWindowController.Layout.width,
            SettingsWindowController.Layout.sidebarWidth + SettingsWindowController.Layout.detailWidth,
            accuracy: 1
        )
        XCTAssertEqual(SettingsWindowController.Layout.width, 740, accuracy: 8)
        XCTAssertLessThanOrEqual(SettingsWindowController.Layout.width, 760)
        XCTAssertGreaterThanOrEqual(SettingsWindowController.Layout.sidebarWidth, 200)
        XCTAssertGreaterThanOrEqual(SettingsWindowController.Layout.detailWidth, 480)
        XCTAssertEqual(
            SettingsWindowController.contentSize.width,
            SettingsWindowController.Layout.width,
            accuracy: 1
        )
    }

    func testRestoredWindowStaysOnSavedDisplay() {
        let fixture = makeFixture()
        let mainScreen = NSRect(x: 0, y: 0, width: 1470, height: 923)
        let secondaryScreen = NSRect(x: 1600, y: 0, width: 1470, height: 695)
        let savedFrame = NSRect(x: 1700, y: 40, width: 600, height: 600)
        var restoredFrameSeenByProvider: NSRect?
        let controller = makeController(
            store: fixture.store,
            screenFrameProvider: { preferredFrame in
                guard let preferredFrame else { return mainScreen }
                restoredFrameSeenByProvider = preferredFrame
                return secondaryScreen
            },
            restoreWindowFrame: { window, _ in
                window.setFrame(savedFrame, display: false)
                return true
            }
        )
        let window = controller.prepareWindow()

        XCTAssertNotNil(restoredFrameSeenByProvider)
        XCTAssertEqual(
            window.frame.height,
            secondaryScreen.height - SettingsWindowController.Layout.screenInset,
            accuracy: 3,
            "The restored window should size to its own display, not the main screen"
        )
        XCTAssertGreaterThanOrEqual(
            window.frame.minX,
            secondaryScreen.minX,
            "Clamping should keep the restored window on its saved display"
        )
        XCTAssertLessThanOrEqual(window.frame.maxX, secondaryScreen.maxX)
        XCTAssertGreaterThanOrEqual(window.frame.minY, secondaryScreen.minY)
        XCTAssertLessThanOrEqual(window.frame.maxY, secondaryScreen.maxY)
    }

    // MARK: - Sidebar

    func testSidebarSearchMatchesPaneTitlesAndKeywords() {
        XCTAssertTrue(SettingsTab.allCases.allSatisfy { $0.matches(searchText: "") })
        XCTAssertTrue(SettingsTab.allCases.allSatisfy { $0.matches(searchText: "   ") })

        XCTAssertEqual(
            SettingsTab.allCases.filter { $0.matches(searchText: "haptics") },
            [.behavior]
        )
        XCTAssertEqual(
            SettingsTab.allCases.filter { $0.matches(searchText: "menu bar") },
            [.general]
        )
        XCTAssertEqual(
            SettingsTab.allCases.filter { $0.matches(searchText: "volume") },
            [.edges]
        )
        XCTAssertEqual(
            SettingsTab.allCases.filter { $0.matches(searchText: "low power") },
            [.corners]
        )
        XCTAssertEqual(
            SettingsTab.allCases.filter { $0.matches(searchText: "middle") },
            [.trackpad, .media]
        )
        XCTAssertEqual(
            SettingsTab.allCases.filter { $0.matches(searchText: "play/pause") },
            [.trackpad, .media, .general]
        )
        XCTAssertEqual(
            SettingsTab.allCases.filter { $0.matches(searchText: "three-finger") },
            [.trackpad, .media]
        )
        XCTAssertTrue(SettingsTab.allCases.allSatisfy { !$0.matches(searchText: "zzzz") })
    }

    func testSidebarSearchMatchesVisibleSettingLabels() {
        let cases: [(query: String, expected: [SettingsTab])] = [
            ("Open at Login", [.general]),
            ("Show Menu Bar Icon", [.general]),
            ("Quit HotEdge", [.general]),
            ("Automatic Music Pausing", [.general]),
            ("Pause for YouTube Playback", [.general]),
            ("Freeze Cursor", [.behavior]),
            ("Typing Tap Protection", [.behavior]),
            ("Assigned Action", [.trackpad]),
            ("Edge Width", [.edges]),
            ("Bottom Quarter Only", [.trackpad, .edges]),
            ("Reverse Swipe", [.trackpad, .media]),
            ("Three-Finger Tap to Play/Pause", [.trackpad, .media]),
            ("Sensitivity", [.trackpad, .edges]),
            ("Mute / Unmute", [.corners]),
            ("Enable Low Power Mode", [.corners]),
            ("Show Desktop", [.corners])
        ]

        for (query, expected) in cases {
            XCTAssertEqual(
                SettingsTab.allCases.filter { $0.matches(searchText: query) },
                expected,
                "Query \(query) should match \(expected)"
            )
        }
    }

    func testEveryPaneHasSidebarMetadata() {
        let titles = SettingsTab.allCases.map(\.title)
        XCTAssertEqual(Set(titles).count, titles.count)
        for tab in SettingsTab.allCases {
            XCTAssertFalse(tab.symbolName.isEmpty, "\(tab.rawValue) has no symbol")
            XCTAssertFalse(tab.subtitle.isEmpty, "\(tab.rawValue) has no subtitle")
            XCTAssertFalse(tab.searchKeywords.isEmpty, "\(tab.rawValue) has no search keywords")
        }
    }

    // MARK: - Tab sizing

    func testEveryFixedTabFitsWithoutClipping() {
        let fixture = makeFixture()
        let permissionState = PermissionState(isTrusted: true)
        let controller = makeController(store: fixture.store, permissionState: permissionState)
        let window = controller.prepareWindow()

        let contentHeight = window.contentLayoutRect.height
        XCTAssertGreaterThan(contentHeight, 600)
        for tab in SettingsTab.allCases where tab != .general {
            controller.selectTab(tab)
            XCTAssertEqual(controller.selectedTab, tab)

            let height = fittingHeight(
                of: tab,
                store: fixture.store,
                permissionState: permissionState
            )
            XCTAssertLessThanOrEqual(
                height,
                contentHeight + layoutSlack,
                "\(tab.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
            )
        }
    }

    func testGeneralAboutContentScrollsWithinWindow() {
        let fixture = makeFixture()
        let permissionState = PermissionState(isTrusted: true)
        let controller = makeController(store: fixture.store, permissionState: permissionState)
        let window = controller.prepareWindow()
        let generalHeight = fittingHeight(
            of: .general,
            store: fixture.store,
            permissionState: permissionState
        )

        XCTAssertGreaterThan(
            generalHeight,
            window.contentLayoutRect.height,
            "Long General content should scroll inside the fixed-height window"
        )
        XCTAssertLessThanOrEqual(window.frame.height, referenceScreenFrame.height + 1)
    }

    func testEveryConfiguratorRegionFitsWithoutClipping() {
        let fixture = makeFixture()
        let permissionState = PermissionState(isTrusted: true)
        let controller = makeController(store: fixture.store, permissionState: permissionState)
        let window = controller.prepareWindow()
        let contentHeight = window.contentLayoutRect.height

        XCTAssertLessThanOrEqual(window.frame.height, referenceScreenFrame.height + 1)

        for region in TrackpadRegion.allCases {
            let height = fittingHeight(
                of: .trackpad,
                region: region,
                store: fixture.store,
                permissionState: permissionState
            )
            XCTAssertLessThanOrEqual(
                height,
                contentHeight + layoutSlack,
                "\(region.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
            )
        }
    }

    func testDeveloperBuildTabsFitWithoutClipping() {
        let fixture = makeFixture(isDeveloperBuild: true)
        let permissionState = PermissionState(isTrusted: true)
        let controller = makeController(store: fixture.store, permissionState: permissionState)
        let window = controller.prepareWindow()
        let contentHeight = window.contentLayoutRect.height

        for tab in SettingsTab.allCases {
            controller.selectTab(tab)
            if tab == .general { continue }
            let height = fittingHeight(
                of: tab,
                store: fixture.store,
                permissionState: permissionState
            )
            XCTAssertLessThanOrEqual(
                height,
                contentHeight + layoutSlack,
                "\(tab.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
            )
        }
    }

    func testSelectionBindingDrivesVisibleTab() {
        let fixture = makeFixture()
        let controller = makeController(store: fixture.store)
        let window = controller.prepareWindow()
        let size = window.frame.size

        for tab in SettingsTab.allCases {
            controller.selectTab(tab)
            XCTAssertEqual(controller.selectedTab, tab)
            XCTAssertEqual(window.frame.size.width, size.width, accuracy: 0.5)
            XCTAssertEqual(window.frame.size.height, size.height, accuracy: 0.5)
        }
        XCTAssertEqual(SettingsTab.allCases.map(\.title), ["Trackpad", "Edges", "Corners", "Media", "Behavior", "General"])
    }

    func testLongPausedAppsListDoesNotResizeWindow() {
        let baselineFixture = makeFixture()
        let baseline = makeController(store: baselineFixture.store).prepareWindow()

        let fixture = makeFixture()
        for index in 0..<40 {
            fixture.store.settings.addPausedApp(
                PausedApp(bundleIdentifier: "com.example.App\(index)", name: "App \(index)")
            )
        }
        let window = makeController(store: fixture.store).prepareWindow()

        XCTAssertEqual(window.frame.width, baseline.frame.width, accuracy: 1)
        XCTAssertEqual(window.frame.height, baseline.frame.height, accuracy: 1)
        XCTAssertLessThanOrEqual(window.frame.height, referenceScreenFrame.height + 1)
    }

    // MARK: - Permissions

    func testPermissionStateRefreshFlipsWithInjectedState() {
        final class Stub {
            var trusted = false
        }
        let stub = Stub()
        let state = PermissionState(provider: { stub.trusted })

        XCTAssertFalse(state.isTrusted)

        stub.trusted = true
        state.refresh()
        XCTAssertTrue(state.isTrusted)

        stub.trusted = false
        state.refresh()
        XCTAssertFalse(state.isTrusted)
    }

    // MARK: - Store write-through

    func testSettingsControlsWriteThroughToStore() throws {
        let fixture = makeFixture()
        let store = fixture.store
        var changed = HotEdgeCore.Settings()

        changed.sensitivity = 2.35
        changed.leftEdge = .volume
        changed.rightEdge = .brightness
        changed.topEdge = .media
        changed.bottomEdge = .seek
        changed.topEdgeEnabled = false
        changed.bottomEdgeEnabled = false
        changed.hapticsEnabled = false
        changed.openAtLogin = true

        store.settings = changed

        XCTAssertEqual(store.settings.leftEdge, .volume)
        XCTAssertEqual(store.settings.rightEdge, .brightness)
        XCTAssertEqual(store.settings.topEdge, .media)
        XCTAssertEqual(store.settings.bottomEdge, .seek)

        let persisted = try XCTUnwrap(persistedSettings(fixture), "Settings were not written to the defaults store")
        XCTAssertEqual(persisted, changed)
        XCTAssertEqual(persisted.sensitivity, 2.35)
        XCTAssertEqual(persisted.leftEdge, .volume)
        XCTAssertEqual(persisted.rightEdge, .brightness)
        XCTAssertEqual(persisted.topEdge, .media)
        XCTAssertEqual(persisted.bottomEdge, .seek)
        XCTAssertFalse(persisted.topEdgeEnabled)
        XCTAssertFalse(persisted.bottomEdgeEnabled)
        XCTAssertFalse(persisted.hapticsEnabled)
        XCTAssertTrue(persisted.openAtLogin)
    }

    func testEdgeActionsPersistAllEdges() throws {
        let fixture = makeFixture()
        fixture.store.settings.setAction(.volume, for: .left)
        fixture.store.settings.setAction(.brightness, for: .right)
        fixture.store.settings.setAction(.media, for: .top)
        fixture.store.settings.setAction(.seek, for: .bottom)

        XCTAssertEqual(fixture.store.settings.action(for: .left), .volume)
        XCTAssertEqual(fixture.store.settings.action(for: .right), .brightness)
        XCTAssertEqual(fixture.store.settings.action(for: .top), .media)
        XCTAssertEqual(fixture.store.settings.action(for: .bottom), .seek)

        fixture.store.settings.setAction(.brightness, for: .left)
        fixture.store.settings.setAction(.volume, for: .right)
        fixture.store.settings.setAction(.seek, for: .top)
        fixture.store.settings.setAction(.media, for: .bottom)

        let persisted = try XCTUnwrap(persistedSettings(fixture))
        XCTAssertEqual(persisted.leftEdge, .brightness)
        XCTAssertEqual(persisted.rightEdge, .volume)
        XCTAssertEqual(persisted.topEdge, .seek)
        XCTAssertEqual(persisted.bottomEdge, .media)
    }

    func testCornerActionsPersistAllCorners() throws {
        let fixture = makeFixture()
        fixture.store.settings.setAction(.showDesktop, for: .topLeft)
        fixture.store.settings.setAction(.lowPowerMode, for: .topRight)
        fixture.store.settings.setAction(.lockScreen, for: .bottomLeft)
        fixture.store.settings.setAction(.mute, for: .bottomRight)
        fixture.store.settings.setCornerEnabled(false, for: .topRight)
        fixture.store.settings.setCornerEnabled(false, for: .bottomRight)

        let persisted = try XCTUnwrap(persistedSettings(fixture))
        XCTAssertEqual(persisted.action(for: .topLeft), .showDesktop)
        XCTAssertEqual(persisted.action(for: .topRight), .lowPowerMode)
        XCTAssertEqual(persisted.action(for: .bottomLeft), .lockScreen)
        XCTAssertEqual(persisted.action(for: .bottomRight), .mute)
        XCTAssertTrue(persisted.isCornerEnabled(.topLeft))
        XCTAssertFalse(persisted.isCornerEnabled(.topRight))
        XCTAssertTrue(persisted.isCornerEnabled(.bottomLeft))
        XCTAssertFalse(persisted.isCornerEnabled(.bottomRight))
    }

    func testMiddleAppsPersistAllEdges() throws {
        let fixture = makeFixture()
        let editor = EdgeMiddleApp(bundleIdentifier: "com.example.Editor", name: "Editor")
        let terminal = EdgeMiddleApp(bundleIdentifier: "com.example.Terminal", name: "Terminal")
        let notes = EdgeMiddleApp(bundleIdentifier: "com.example.Notes", name: "Notes")
        let browser = EdgeMiddleApp(bundleIdentifier: "com.example.Browser", name: "Browser")
        fixture.store.settings.setMiddleApp(editor, for: .left)
        fixture.store.settings.setMiddleApp(terminal, for: .right)
        fixture.store.settings.setMiddleApp(notes, for: .top)
        fixture.store.settings.setMiddleApp(browser, for: .bottom)
        fixture.store.settings.setMiddleEnabled(false, for: .right)
        fixture.store.settings.setMiddleEnabled(false, for: .top)

        let persisted = try XCTUnwrap(persistedSettings(fixture))
        XCTAssertEqual(persisted.middleApp(for: .left), editor)
        XCTAssertEqual(persisted.middleApp(for: .right), terminal)
        XCTAssertEqual(persisted.middleApp(for: .top), notes)
        XCTAssertEqual(persisted.middleApp(for: .bottom), browser)
        XCTAssertTrue(persisted.isMiddleEnabled(.left))
        XCTAssertFalse(persisted.isMiddleEnabled(.right))
        XCTAssertFalse(persisted.isMiddleEnabled(.top))
        XCTAssertTrue(persisted.isMiddleEnabled(.bottom))
    }

    func testMusicBehaviorNavigationWithinGeneralTab() {
        let fixture = makeFixture()
        let controller = makeController(store: fixture.store)
        let window = controller.prepareWindow()
        let windowCount = NSApp.windows.count

        XCTAssertFalse(controller.isShowingMusicBehavior)

        controller.showMusicBehavior()
        XCTAssertEqual(controller.selectedTab, .general)
        XCTAssertTrue(controller.isShowingMusicBehavior)
        XCTAssertTrue(controller.prepareWindow() === window, "Music Behavior must stay inside the existing Settings window")
        XCTAssertEqual(NSApp.windows.count, windowCount)

        controller.selectTab(.general)
        XCTAssertEqual(controller.selectedTab, .general)
        XCTAssertFalse(controller.isShowingMusicBehavior, "Selecting General returns to the root General screen")

        controller.showMusicBehavior()
        XCTAssertTrue(controller.isShowingMusicBehavior)

        controller.selectTab(.edges)
        XCTAssertEqual(controller.selectedTab, .edges)
        XCTAssertFalse(controller.isShowingMusicBehavior)

        controller.selectTab(.general)
        XCTAssertEqual(controller.selectedTab, .general)
        XCTAssertFalse(controller.isShowingMusicBehavior)
    }

    func testMusicBehaviorScreenFitsWithoutClipping() {
        let fixture = makeFixture()
        let permissionState = PermissionState(isTrusted: true)
        let controller = makeController(store: fixture.store, permissionState: permissionState)
        let window = controller.prepareWindow()
        let contentHeight = window.contentLayoutRect.height

        XCTAssertLessThanOrEqual(window.frame.height, referenceScreenFrame.height + 1)

        let defaultHeight = fittingHeight(
            of: .general,
            store: fixture.store,
            permissionState: permissionState,
            musicBehaviorShown: true
        )
        XCTAssertLessThanOrEqual(
            defaultHeight,
            contentHeight + layoutSlack,
            "Music Behavior (default) needs \(defaultHeight) pt but the window only offers \(contentHeight) pt"
        )

        let selectedFixture = makeFixture()
        selectedFixture.store.settings.musicBehaviorEnabled = true
        selectedFixture.store.settings.musicSourceMode = .selected
        selectedFixture.store.settings.musicSourceApps = [.spotify, .music]
        selectedFixture.store.settings.addMusicTriggerApp(
            MusicBehaviorApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
        )
        let selectedHeight = fittingHeight(
            of: .general,
            store: selectedFixture.store,
            permissionState: permissionState,
            musicBehaviorShown: true
        )
        XCTAssertLessThanOrEqual(
            selectedHeight,
            contentHeight + layoutSlack,
            "Music Behavior (selected) needs \(selectedHeight) pt but the window only offers \(contentHeight) pt"
        )

        let anyBrowserFixture = makeFixture()
        anyBrowserFixture.store.settings.musicBehaviorEnabled = true
        anyBrowserFixture.store.settings.musicAnyBrowserAudioEnabled = true
        anyBrowserFixture.store.settings.musicSourceMode = .selected
        anyBrowserFixture.store.settings.musicSourceApps = [.spotify, .music]
        anyBrowserFixture.store.settings.addMusicTriggerApp(
            MusicBehaviorApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
        )
        let anyBrowserHeight = fittingHeight(
            of: .general,
            store: anyBrowserFixture.store,
            permissionState: permissionState,
            musicBehaviorShown: true
        )
        XCTAssertLessThanOrEqual(
            anyBrowserHeight,
            contentHeight + layoutSlack,
            "Music Behavior (any browser) needs \(anyBrowserHeight) pt but the window only offers \(contentHeight) pt"
        )
    }

    func testMusicBehaviorSettingsWriteThroughToStore() throws {
        let fixture = makeFixture()
        let trigger = MusicBehaviorApp(bundleIdentifier: "us.zoom.xos", name: "Zoom")
        let source = MusicBehaviorApp(bundleIdentifier: "com.example.Player", name: "Player")

        fixture.store.settings.musicBehaviorEnabled = true
        fixture.store.settings.musicYouTubePauseEnabled = false
        fixture.store.settings.musicAnyBrowserAudioEnabled = true
        fixture.store.settings.musicTriggerAppsEnabled = true
        fixture.store.settings.addMusicTriggerApp(trigger)
        fixture.store.settings.musicSourceMode = .selected
        fixture.store.settings.musicSourceApps = [source]

        let persisted = try XCTUnwrap(persistedSettings(fixture))
        XCTAssertTrue(persisted.musicBehaviorEnabled)
        XCTAssertFalse(persisted.musicYouTubePauseEnabled)
        XCTAssertTrue(persisted.musicAnyBrowserAudioEnabled)
        XCTAssertTrue(persisted.musicTriggerAppsEnabled)
        XCTAssertEqual(persisted.musicTriggerApps, [trigger])
        XCTAssertEqual(persisted.musicSourceMode, .selected)
        XCTAssertEqual(persisted.musicSourceApps, [source])
    }

    func testEveryConfiguratorRegionAndActionFitsWithoutClipping() {
        let fixture = makeFixture()
        let permissionState = PermissionState(isTrusted: true)
        let controller = makeController(store: fixture.store, permissionState: permissionState)
        let window = controller.prepareWindow()
        let contentHeight = window.contentLayoutRect.height

        XCTAssertLessThanOrEqual(window.frame.height, referenceScreenFrame.height + 1)

        for region in TrackpadRegion.allCases {
            if let edge = region.edge {
                for action in EdgeAction.allCases {
                    fixture.store.settings.setAction(action, for: edge)
                    let height = fittingHeight(
                        of: .trackpad,
                        region: region,
                        store: fixture.store,
                        permissionState: permissionState
                    )
                    XCTAssertLessThanOrEqual(
                        height,
                        contentHeight + layoutSlack,
                        "\(region.rawValue) with \(action.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
                    )
                }
            } else if let corner = region.corner {
                for action in CornerAction.allCases {
                    fixture.store.settings.setAction(action, for: corner)
                    let height = fittingHeight(
                        of: .trackpad,
                        region: region,
                        store: fixture.store,
                        permissionState: permissionState
                    )
                    XCTAssertLessThanOrEqual(
                        height,
                        contentHeight + layoutSlack,
                        "\(region.rawValue) with \(action.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
                    )
                }
            } else {
                let height = fittingHeight(
                    of: .trackpad,
                    region: region,
                    store: fixture.store,
                    permissionState: permissionState
                )
                XCTAssertLessThanOrEqual(
                    height,
                    contentHeight + layoutSlack,
                    "\(region.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
                )
            }
        }
    }

    // MARK: - Snapshots

    func testWritesSnapshotsWhenRequested() throws {
        guard let directory = ProcessInfo.processInfo.environment["HOTEDGE_SNAPSHOT_DIR"] else {
            throw XCTSkip("HOTEDGE_SNAPSHOT_DIR is not set")
        }

        let fixture = makeFixture()
        let base = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

        let controller = makeController(store: fixture.store)
        let window = controller.prepareWindow()
        window.isReleasedWhenClosed = false
        // Keep the window off-screen: rendering needs a real window for the
        // grouped Form and its visual-effect backdrop, but nobody should see it.
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        let size = window.contentLayoutRect.size
        let scale: CGFloat = 2

        for tab in SettingsTab.allCases {
            controller.selectTab(tab)

            for (appearance, suffix) in [
                (NSAppearance.Name.aqua, "light"),
                (NSAppearance.Name.darkAqua, "dark")
            ] {
                window.appearance = NSAppearance(named: appearance)
                window.layoutIfNeeded()

                guard let hosting = window.contentView else {
                    return XCTFail("Window has no hosted content view")
                }
                hosting.layoutSubtreeIfNeeded()
                hosting.displayIfNeeded()

                guard let rep = NSBitmapImageRep(
                    bitmapDataPlanes: nil,
                    pixelsWide: Int(size.width * scale),
                    pixelsHigh: Int(size.height * scale),
                    bitsPerSample: 8,
                    samplesPerPixel: 4,
                    hasAlpha: true,
                    isPlanar: false,
                    colorSpaceName: .deviceRGB,
                    bytesPerRow: 0,
                    bitsPerPixel: 0
                ) else {
                    return XCTFail("Could not create bitmap for \(tab.rawValue)")
                }
                rep.size = size
                hosting.cacheDisplay(in: hosting.convert(window.contentLayoutRect, from: nil), to: rep)

                guard let png = rep.representation(using: .png, properties: [:]) else {
                    return XCTFail("Could not encode PNG for \(tab.rawValue)")
                }
                let url = base.appendingPathComponent("settings-\(tab.rawValue)-\(suffix).png")
                try png.write(to: url)

                XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
                XCTAssertEqual(rep.pixelsWide, Int(size.width * scale))
                XCTAssertEqual(rep.pixelsHigh, Int(size.height * scale))
            }
        }
    }

    /// Renders the General tab with paused apps, which the empty fixture cannot show.
    func testWritesPausedAppsSnapshot() throws {
        guard let directory = ProcessInfo.processInfo.environment["HOTEDGE_SNAPSHOT_DIR"] else {
            throw XCTSkip("HOTEDGE_SNAPSHOT_DIR is not set")
        }

        let fixture = makeFixture()
        fixture.store.settings.pausedApps = [
            PausedApp(bundleIdentifier: "com.apple.Preview", name: "Preview"),
            PausedApp(bundleIdentifier: "com.apple.dt.Xcode", name: "Xcode"),
            PausedApp(bundleIdentifier: "com.example.Sketch", name: "Sketch")
        ]
        let base = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

        let controller = makeController(store: fixture.store)
        let window = controller.prepareWindow()
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        controller.selectTab(.general)
        for (appearance, suffix) in [
            (NSAppearance.Name.aqua, "light"),
            (NSAppearance.Name.darkAqua, "dark")
        ] {
            window.appearance = NSAppearance(named: appearance)
            try writeSnapshot(of: window, to: base, named: "settings-general-paused-\(suffix).png")
        }
    }

    private func writeSnapshot(
        of window: NSWindow,
        to directory: URL,
        named name: String
    ) throws {
        window.layoutIfNeeded()
        guard let hosting = window.contentView else {
            return XCTFail("Window has no hosted content view")
        }
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()

        let size = window.contentLayoutRect.size
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return XCTFail("Could not create bitmap for \(name)")
        }
        rep.size = size
        hosting.cacheDisplay(in: hosting.convert(window.contentLayoutRect, from: nil), to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else {
            return XCTFail("Could not encode PNG for \(name)")
        }
        let url = directory.appendingPathComponent(name)
        try png.write(to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    /// Renders the granted state of the General tab, which the normal pass
    /// cannot reach without Accessibility being granted on the test machine.
    func testWritesGrantedPermissionSnapshot() throws {
        guard let directory = ProcessInfo.processInfo.environment["HOTEDGE_SNAPSHOT_DIR"] else {
            throw XCTSkip("HOTEDGE_SNAPSHOT_DIR is not set")
        }

        let fixture = makeFixture()
        let base = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

        let controller = makeController(
            store: fixture.store,
            permissionState: PermissionState(isTrusted: true)
        )
        let window = controller.prepareWindow()
        window.isReleasedWhenClosed = false
        window.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        controller.selectTab(.general)
        window.appearance = NSAppearance(named: .darkAqua)
        window.layoutIfNeeded()

        guard let hosting = window.contentView else {
            return XCTFail("Window has no hosted content view")
        }
        hosting.layoutSubtreeIfNeeded()
        hosting.displayIfNeeded()

        let size = window.contentLayoutRect.size
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * 2),
            pixelsHigh: Int(size.height * 2),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return XCTFail("Could not create bitmap")
        }
        rep.size = size
        hosting.cacheDisplay(in: hosting.convert(window.contentLayoutRect, from: nil), to: rep)

        guard let png = rep.representation(using: .png, properties: [:]) else {
            return XCTFail("Could not encode PNG")
        }
        let url = base.appendingPathComponent("settings-general-granted-dark.png")
        try png.write(to: url)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    /// Renders the Music Behavior screen in its default (disabled/any-detected)
    /// and expanded (enabled/selected-sources with trigger app) states.
    func testWritesMusicBehaviorSnapshots() throws {
        guard let directory = ProcessInfo.processInfo.environment["HOTEDGE_SNAPSHOT_DIR"] else {
            throw XCTSkip("HOTEDGE_SNAPSHOT_DIR is not set")
        }

        let base = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)

        let defaultFixture = makeFixture()
        let defaultController = makeController(store: defaultFixture.store)
        let defaultWindow = defaultController.prepareWindow()
        defaultWindow.isReleasedWhenClosed = false
        defaultWindow.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        defaultWindow.orderBack(nil)
        defer { defaultWindow.orderOut(nil) }

        defaultController.showMusicBehavior()
        for (appearance, suffix) in [
            (NSAppearance.Name.aqua, "light"),
            (NSAppearance.Name.darkAqua, "dark")
        ] {
            defaultWindow.appearance = NSAppearance(named: appearance)
            try writeSnapshot(
                of: defaultWindow,
                to: base,
                named: "settings-music-behavior-\(suffix).png"
            )
        }

        let selectedFixture = makeFixture()
        selectedFixture.store.settings.musicBehaviorEnabled = true
        selectedFixture.store.settings.musicSourceMode = .selected
        selectedFixture.store.settings.musicSourceApps = [.spotify, .music]
        selectedFixture.store.settings.addMusicTriggerApp(
            MusicBehaviorApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
        )
        let selectedController = makeController(store: selectedFixture.store)
        let selectedWindow = selectedController.prepareWindow()
        selectedWindow.isReleasedWhenClosed = false
        selectedWindow.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        selectedWindow.orderBack(nil)
        defer { selectedWindow.orderOut(nil) }

        selectedController.showMusicBehavior()
        for (appearance, suffix) in [
            (NSAppearance.Name.aqua, "light"),
            (NSAppearance.Name.darkAqua, "dark")
        ] {
            selectedWindow.appearance = NSAppearance(named: appearance)
            try writeSnapshot(
                of: selectedWindow,
                to: base,
                named: "settings-music-behavior-selected-\(suffix).png"
            )
        }

        let anyBrowserFixture = makeFixture()
        anyBrowserFixture.store.settings.musicBehaviorEnabled = true
        anyBrowserFixture.store.settings.musicAnyBrowserAudioEnabled = true
        let anyBrowserController = makeController(store: anyBrowserFixture.store)
        let anyBrowserWindow = anyBrowserController.prepareWindow()
        anyBrowserWindow.isReleasedWhenClosed = false
        anyBrowserWindow.setFrameOrigin(NSPoint(x: -4000, y: -4000))
        anyBrowserWindow.orderBack(nil)
        defer { anyBrowserWindow.orderOut(nil) }

        anyBrowserController.showMusicBehavior()
        for (appearance, suffix) in [
            (NSAppearance.Name.aqua, "light"),
            (NSAppearance.Name.darkAqua, "dark")
        ] {
            anyBrowserWindow.appearance = NSAppearance(named: appearance)
            try writeSnapshot(
                of: anyBrowserWindow,
                to: base,
                named: "settings-music-behavior-any-browser-\(suffix).png"
            )
        }
    }
}
