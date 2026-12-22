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

    // MARK: - Window chrome

    func testWindowUsesDocumentedSizeAndChrome() {
        let fixture = makeFixture()
        let controller = SettingsWindowController(store: fixture.store)
        let window = controller.prepareWindow()

        XCTAssertEqual(window.title, "HotEdge Settings")
        XCTAssertEqual(window.titleVisibility, .hidden)
        XCTAssertEqual(window.contentLayoutRect.size.width, SettingsWindowController.contentSize.width)
        XCTAssertGreaterThanOrEqual(window.contentLayoutRect.size.height, SettingsWindowController.contentSize.height)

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

    func testWindowMetricsMatchSidebarLayout() {
        XCTAssertEqual(SettingsWindowController.Layout.sidebarWidth, 220)
        XCTAssertEqual(SettingsWindowController.Layout.detailWidth, 540)
        XCTAssertEqual(SettingsWindowController.Layout.width, 760)
        XCTAssertEqual(
            SettingsWindowController.contentSize,
            NSSize(width: 760, height: 515)
        )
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
            [.media]
        )
        XCTAssertEqual(
            SettingsTab.allCases.filter { $0.matches(searchText: "play/pause") },
            [.media]
        )
        XCTAssertEqual(
            SettingsTab.allCases.filter { $0.matches(searchText: "three-finger") },
            [.media]
        )
        XCTAssertTrue(SettingsTab.allCases.allSatisfy { !$0.matches(searchText: "zzzz") })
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
        let controller = SettingsWindowController(store: fixture.store)
        let window = controller.prepareWindow()

        let contentHeight = window.contentLayoutRect.height
        XCTAssertGreaterThanOrEqual(contentHeight, SettingsWindowController.contentSize.height)

        for tab in SettingsTab.allCases where tab != .general {
            controller.selectTab(tab)
            XCTAssertEqual(controller.selectedTab, tab)

            let height = SettingsWindowController.fittingHeight(
                of: tab,
                store: fixture.store,
                permissionState: permissionState
            )
            XCTAssertLessThanOrEqual(
                height,
                contentHeight + 0.5,
                "\(tab.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
            )
        }
    }

    func testGeneralAboutContentScrollsWithinWindowHeightCap() {
        let fixture = makeFixture()
        let controller = SettingsWindowController(store: fixture.store)
        let window = controller.prepareWindow()
        let generalHeight = SettingsWindowController.fittingHeight(
            of: .general,
            store: fixture.store,
            permissionState: PermissionState(isTrusted: true)
        )

        XCTAssertGreaterThan(generalHeight, window.contentLayoutRect.height)
        XCTAssertLessThanOrEqual(
            window.contentLayoutRect.height,
            SettingsWindowController.Layout.maximumHeight + 0.5
        )
    }

    func testEveryConfiguratorRegionFitsWithoutClipping() {
        let fixture = makeFixture()
        let permissionState = PermissionState(isTrusted: true)
        let controller = SettingsWindowController(store: fixture.store)
        let window = controller.prepareWindow()
        let contentHeight = window.contentLayoutRect.height

        XCTAssertLessThanOrEqual(
            contentHeight,
            SettingsWindowController.Layout.maximumHeight + 1,
            "The window must stay within the height cap"
        )

        for region in TrackpadRegion.allCases {
            let height = SettingsWindowController.regionFittingHeight(
                of: .trackpad,
                region: region,
                store: fixture.store,
                permissionState: permissionState
            )
            XCTAssertLessThanOrEqual(
                height,
                contentHeight + 0.5,
                "\(region.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
            )
        }
    }

    func testDeveloperBuildTabsFitWithoutClipping() {
        let fixture = makeFixture(isDeveloperBuild: true)
        let permissionState = PermissionState(isTrusted: true)
        let controller = SettingsWindowController(store: fixture.store)
        let window = controller.prepareWindow()

        for tab in SettingsTab.allCases {
            controller.selectTab(tab)
            let height = SettingsWindowController.fittingHeight(
                of: tab,
                store: fixture.store,
                permissionState: permissionState
            )
            if tab == .general {
                XCTAssertLessThanOrEqual(
                    window.contentLayoutRect.height,
                    SettingsWindowController.Layout.maximumHeight + 0.5
                )
                continue
            }
            XCTAssertLessThanOrEqual(
                height,
                window.contentLayoutRect.height + 0.5,
                "\(tab.rawValue) needs \(height) pt but the window only offers \(window.contentLayoutRect.height) pt"
            )
        }
    }

    func testSelectionBindingDrivesVisibleTab() {
        let fixture = makeFixture()
        let controller = SettingsWindowController(store: fixture.store)
        _ = controller.prepareWindow()

        for tab in SettingsTab.allCases {
            controller.selectTab(tab)
            XCTAssertEqual(controller.selectedTab, tab)
        }
        XCTAssertEqual(SettingsTab.allCases.map(\.title), ["Trackpad", "Edges", "Corners", "Media", "Behavior", "General"])
    }

    func testLongPausedAppsListDoesNotGrowWindowPastCap() {
        let fixture = makeFixture()
        for index in 0..<40 {
            fixture.store.settings.addPausedApp(
                PausedApp(bundleIdentifier: "com.example.App\(index)", name: "App \(index)")
            )
        }
        let controller = SettingsWindowController(store: fixture.store)
        let window = controller.prepareWindow()

        XCTAssertGreaterThanOrEqual(
            window.contentLayoutRect.height,
            SettingsWindowController.contentSize.height
        )
        XCTAssertLessThanOrEqual(
            window.contentLayoutRect.height,
            SettingsWindowController.Layout.maximumHeight + 1
        )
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
        let controller = SettingsWindowController(store: fixture.store)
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
        let controller = SettingsWindowController(store: fixture.store)
        let window = controller.prepareWindow()
        let contentHeight = window.contentLayoutRect.height

        XCTAssertLessThanOrEqual(
            contentHeight,
            SettingsWindowController.Layout.maximumHeight + 1,
            "The window must stay within the height cap"
        )

        let defaultHeight = SettingsWindowController.regionFittingHeight(
            of: .general,
            region: .leftEdge,
            store: fixture.store,
            permissionState: permissionState,
            musicBehaviorShown: true
        )
        XCTAssertLessThanOrEqual(
            defaultHeight,
            contentHeight + 0.5,
            "Music Behavior (default) needs \(defaultHeight) pt but the window only offers \(contentHeight) pt"
        )

        let selectedFixture = makeFixture()
        selectedFixture.store.settings.musicBehaviorEnabled = true
        selectedFixture.store.settings.musicSourceMode = .selected
        selectedFixture.store.settings.musicSourceApps = [.spotify, .music]
        selectedFixture.store.settings.addMusicTriggerApp(
            MusicBehaviorApp(bundleIdentifier: "com.apple.Safari", name: "Safari")
        )
        let selectedHeight = SettingsWindowController.regionFittingHeight(
            of: .general,
            region: .leftEdge,
            store: selectedFixture.store,
            permissionState: permissionState,
            musicBehaviorShown: true
        )
        XCTAssertLessThanOrEqual(
            selectedHeight,
            contentHeight + 0.5,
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
        let anyBrowserHeight = SettingsWindowController.regionFittingHeight(
            of: .general,
            region: .leftEdge,
            store: anyBrowserFixture.store,
            permissionState: permissionState,
            musicBehaviorShown: true
        )
        XCTAssertLessThanOrEqual(
            anyBrowserHeight,
            contentHeight + 0.5,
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
        let controller = SettingsWindowController(store: fixture.store)
        let window = controller.prepareWindow()
        let contentHeight = window.contentLayoutRect.height

        XCTAssertLessThanOrEqual(
            contentHeight,
            SettingsWindowController.Layout.maximumHeight + 1,
            "The window must stay within the height cap"
        )

        for region in TrackpadRegion.allCases {
            if let edge = region.edge {
                for action in EdgeAction.allCases {
                    fixture.store.settings.setAction(action, for: edge)
                    let height = SettingsWindowController.regionFittingHeight(
                        of: .trackpad,
                        region: region,
                        store: fixture.store,
                        permissionState: permissionState
                    )
                    XCTAssertLessThanOrEqual(
                        height,
                        contentHeight + 0.5,
                        "\(region.rawValue) with \(action.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
                    )
                }
            } else if let corner = region.corner {
                for action in CornerAction.allCases {
                    fixture.store.settings.setAction(action, for: corner)
                    let height = SettingsWindowController.regionFittingHeight(
                        of: .trackpad,
                        region: region,
                        store: fixture.store,
                        permissionState: permissionState
                    )
                    XCTAssertLessThanOrEqual(
                        height,
                        contentHeight + 0.5,
                        "\(region.rawValue) with \(action.rawValue) needs \(height) pt but the window only offers \(contentHeight) pt"
                    )
                }
            } else {
                let height = SettingsWindowController.regionFittingHeight(
                    of: .trackpad,
                    region: region,
                    store: fixture.store,
                    permissionState: permissionState
                )
                XCTAssertLessThanOrEqual(
                    height,
                    contentHeight + 0.5,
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

        let controller = SettingsWindowController(store: fixture.store)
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

        let controller = SettingsWindowController(store: fixture.store)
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

        let controller = SettingsWindowController(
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
        let defaultController = SettingsWindowController(store: defaultFixture.store)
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
        let selectedController = SettingsWindowController(store: selectedFixture.store)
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
        let anyBrowserController = SettingsWindowController(store: anyBrowserFixture.store)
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
