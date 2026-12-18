import AppKit
import XCTest
@testable import HotEdgeCore

final class StatusItemTests: XCTestCase {
    private final class StubSource: StatusItemDataSource {
        var volumeLevel: Double = 0.81
        var brightnessLevel: Double = 0.69
        var isMuted = false

        private(set) var settingsRequests = 0
        private(set) var quitRequests = 0

        func requestSettings() { settingsRequests += 1 }
        func requestQuit() { quitRequests += 1 }
    }

    private var store: SettingsStore!
    private var source: StubSource!

    override func setUp() {
        super.setUp()
        let suiteName = "io.github.aakku106.hotedge.statusitem.\(UUID().uuidString)"
        store = SettingsStore(defaults: UserDefaults(suiteName: suiteName)!)
        source = StubSource()
    }

    private func makeController() -> StatusItemController {
        StatusItemController(store: store, dataSource: source)
    }

    private func items(_ controller: StatusItemController) -> [NSMenuItem] {
        controller.menu?.items ?? []
    }

    // MARK: - Structure

    func testMenuIsMinimalAndOrdered() {
        let controller = makeController()
        let items = items(controller)

        XCTAssertEqual(items.count, 11)
        XCTAssertTrue(items[0].title.hasPrefix("Volume"))
        XCTAssertTrue(items[1].title.hasPrefix("Brightness"))
        XCTAssertTrue(items[2].isSeparatorItem)
        XCTAssertEqual(items[3].title, "Resume")
        XCTAssertEqual(items[4].title, "Pause for 1 Hour")
        XCTAssertEqual(items[5].title, "Pause Until Resumed")
        XCTAssertTrue(items[6].isSeparatorItem)
        XCTAssertEqual(items[7].title, "Enabled")
        XCTAssertEqual(items[8].title, "Settings…")
        XCTAssertTrue(items[9].isSeparatorItem)
        XCTAssertEqual(items[10].title, "Quit HotEdge")
    }

    func testReadoutItemsAreDisabledAndPlain() {
        let controller = makeController()
        let menuItems = items(controller)
        let volume = menuItems[0]
        let brightness = menuItems[1]

        for item in [volume, brightness] {
            XCTAssertFalse(item.isEnabled)
            XCTAssertNil(item.image)
            XCTAssertNil(item.action)
            let text = item.attributedTitle?.string ?? ""
            XCTAssertFalse(text.isEmpty)
        }
        XCTAssertTrue(volume.attributedTitle?.string.contains("Volume") ?? false)
        XCTAssertTrue(volume.attributedTitle?.string.contains("81%") ?? false)
        XCTAssertTrue(brightness.attributedTitle?.string.contains("69%") ?? false)
    }

    func testMenuHasNoImagesAnywhere() {
        let controller = makeController()
        for item in items(controller) {
            XCTAssertNil(item.image, "\(item.title) should not carry an image")
        }
    }

    func testKeyEquivalents() {
        let controller = makeController()
        let menuItems = items(controller)
        let settings = menuItems.first { $0.title == "Settings…" }
        let quit = menuItems.first { $0.title == "Quit HotEdge" }

        XCTAssertEqual(settings?.keyEquivalent, ",")
        XCTAssertEqual(settings?.keyEquivalentModifierMask, .command)
        XCTAssertEqual(quit?.keyEquivalent, "q")
        XCTAssertEqual(quit?.keyEquivalentModifierMask, .command)
    }

    // MARK: - State

    func testEnabledCheckmarkFollowsSettings() {
        let controller = makeController()
        let enabled = items(controller).first { $0.title == "Enabled" }
        XCTAssertEqual(enabled?.state, .on)

        store.settings.enabled = false
        controller.refresh()
        XCTAssertEqual(enabled?.state, .off)

        store.settings.enabled = true
        controller.refresh()
        XCTAssertEqual(enabled?.state, .on)
    }

    func testMenuBarIconFollowsSettings() {
        let controller = makeController()
        XCTAssertTrue(controller.isVisible)

        store.settings.showMenuBarIcon = false
        controller.refresh()
        XCTAssertFalse(controller.isVisible)

        store.settings.showMenuBarIcon = true
        controller.refresh()
        XCTAssertTrue(controller.isVisible)
    }

    func testDeveloperBuildAlwaysKeepsMenuBarIconVisible() throws {
        let suiteName = "io.github.aakku106.hotedge.statusitem.dev.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        // Copied production settings cannot hide XHotEdge's menu bar item.
        let raw = #"{"showMenuBarIcon": false, "openAtLogin": true}"#
        defaults.set(Data(raw.utf8), forKey: "io.github.aakku106.hotedge.settings.v1")

        let devStore = SettingsStore(defaults: defaults, isDeveloperBuild: true)
        let controller = StatusItemController(store: devStore, dataSource: source)
        XCTAssertTrue(controller.isVisible)
        XCTAssertTrue(devStore.settings.showMenuBarIcon)
        XCTAssertFalse(devStore.settings.openAtLogin)

        devStore.settings.showMenuBarIcon = false
        controller.refresh()
        XCTAssertTrue(controller.isVisible)
    }

    func testMutedReadout() {
        let controller = makeController()
        source.isMuted = true
        controller.refresh()
        let volume = items(controller)[0]
        XCTAssertTrue(volume.attributedTitle?.string.contains("Muted") ?? false)
    }

    func testReadoutsClampOutOfRangeValues() {
        let controller = makeController()
        source.volumeLevel = 1.4
        source.brightnessLevel = -0.3
        controller.refresh()

        let menuItems = items(controller)
        XCTAssertTrue(menuItems[0].attributedTitle?.string.contains("100%") ?? false)
        XCTAssertTrue(menuItems[1].attributedTitle?.string.contains("0%") ?? false)
    }

    func testRefreshKeepsTheSameMenuObject() {
        let controller = makeController()
        let first = controller.menu
        controller.refresh()
        XCTAssertTrue(controller.menu === first, "refresh must not rebuild the menu")
    }

    func testPauseMenuStatesFollowSettings() {
        let controller = makeController()
        let menuItems = items(controller)
        let resume = menuItems.first { $0.title == "Resume" }
        let oneHour = menuItems.first { $0.title == "Pause for 1 Hour" }
        let untilResumed = menuItems.first { $0.title == "Pause Until Resumed" }

        XCTAssertEqual(resume?.isEnabled, false)
        XCTAssertEqual(oneHour?.state, .off)
        XCTAssertEqual(untilResumed?.state, .off)

        store.settings.pause(for: 3600)
        controller.refresh()
        XCTAssertEqual(resume?.isEnabled, true)
        XCTAssertEqual(oneHour?.state, .on)
        XCTAssertEqual(untilResumed?.state, .off)

        store.settings.pauseIndefinitely()
        controller.refresh()
        XCTAssertEqual(resume?.isEnabled, true)
        XCTAssertEqual(oneHour?.state, .off)
        XCTAssertEqual(untilResumed?.state, .on)

        store.settings.resume()
        controller.refresh()
        XCTAssertEqual(resume?.isEnabled, false)
        XCTAssertEqual(oneHour?.state, .off)
        XCTAssertEqual(untilResumed?.state, .off)
    }

    func testExpiredTimedPauseShowsAsResumed() {
        let controller = makeController()
        store.settings.pausedUntil = Date().addingTimeInterval(-5)
        controller.refresh()

        let resume = items(controller).first { $0.title == "Resume" }
        let oneHour = items(controller).first { $0.title == "Pause for 1 Hour" }
        XCTAssertEqual(resume?.isEnabled, false)
        XCTAssertEqual(oneHour?.state, .off)
    }

    // MARK: - Actions

    func testSettingsAndQuitRouteToTheDataSource() {
        let controller = makeController()
        let menuItems = items(controller)

        let settings = menuItems.first { $0.title == "Settings…" }
        XCTAssertNotNil(settings?.target)
        _ = settings?.target?.perform(settings?.action, with: settings)
        XCTAssertEqual(source.settingsRequests, 1)

        let quit = menuItems.first { $0.title == "Quit HotEdge" }
        XCTAssertNotNil(quit?.target)
        _ = quit?.target?.perform(quit?.action, with: quit)
        XCTAssertEqual(source.quitRequests, 1)
    }

    func testPauseActionsUpdateStoreAndMenu() {
        let controller = makeController()
        let menuItems = items(controller)
        let resume = menuItems.first { $0.title == "Resume" }
        let oneHour = menuItems.first { $0.title == "Pause for 1 Hour" }
        let untilResumed = menuItems.first { $0.title == "Pause Until Resumed" }

        // Pause for 1 Hour.
        let beforePause = Date()
        _ = oneHour?.target?.perform(oneHour?.action, with: oneHour)
        let afterPause = Date()
        let pausedUntil = store.settings.pausedUntil
        XCTAssertNotNil(pausedUntil)
        XCTAssertGreaterThanOrEqual(pausedUntil ?? .distantPast, beforePause.addingTimeInterval(3600))
        XCTAssertLessThanOrEqual(pausedUntil ?? .distantFuture, afterPause.addingTimeInterval(3600))
        XCTAssertFalse(store.settings.pausedUntilResumed)
        XCTAssertEqual(resume?.isEnabled, true)
        XCTAssertEqual(oneHour?.state, .on)
        XCTAssertEqual(untilResumed?.state, .off)

        // Pause Until Resumed.
        _ = untilResumed?.target?.perform(untilResumed?.action, with: untilResumed)
        XCTAssertTrue(store.settings.pausedUntilResumed)
        XCTAssertNil(store.settings.pausedUntil)
        XCTAssertEqual(resume?.isEnabled, true)
        XCTAssertEqual(oneHour?.state, .off)
        XCTAssertEqual(untilResumed?.state, .on)

        // Resume.
        _ = resume?.target?.perform(resume?.action, with: resume)
        XCTAssertFalse(store.settings.pausedUntilResumed)
        XCTAssertNil(store.settings.pausedUntil)
        XCTAssertEqual(resume?.isEnabled, false)
        XCTAssertEqual(oneHour?.state, .off)
        XCTAssertEqual(untilResumed?.state, .off)
    }
}
