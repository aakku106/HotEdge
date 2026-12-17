import XCTest
@testable import HotEdgeCore

final class SettingsTests: XCTestCase {
    func testRoundTrip() throws {
        var settings = Settings()
        settings.leftEdge = .volume
        settings.rightEdge = .brightness
        settings.edgeWidth = 0.24
        settings.sensitivity = 1.75
        settings.requireModifier = .option
        settings.hapticsEnabled = false
        settings.hapticStrength = .strong
        settings.mediaStripReverse = true
        settings.appearance = .dark

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(decoded, settings)
    }

    /// Old settings files must keep working: unknown future keys are ignored and
    /// missing keys fall back to defaults instead of failing to decode.
    func testForgivingDecoding() throws {
        let json = #"{"edgeWidth": 0.3, "somethingFromTheFuture": true}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        let defaults = Settings()

        XCTAssertEqual(decoded.edgeWidth, 0.3)
        XCTAssertEqual(decoded.leftEdge, defaults.leftEdge)
        XCTAssertEqual(decoded.rightEdge, defaults.rightEdge)
        XCTAssertEqual(decoded.hapticsEnabled, defaults.hapticsEnabled)
    }

    func testSwappedReadsAndWritesBothEdges() {
        var settings = Settings()
        XCTAssertFalse(settings.swapped)

        settings.swapped = true
        XCTAssertEqual(settings.leftEdge, .volume)
        XCTAssertEqual(settings.rightEdge, .brightness)
        XCTAssertTrue(settings.swapped)

        settings.swapped = false
        XCTAssertEqual(settings.leftEdge, .brightness)
        XCTAssertEqual(settings.rightEdge, .volume)
    }

    func testActionForEdge() {
        var settings = Settings()
        settings.leftEdge = .brightness
        settings.rightEdge = .volume

        XCTAssertEqual(settings.action(for: .left), .brightness)
        XCTAssertEqual(settings.action(for: .right), .volume)
        XCTAssertNil(settings.action(for: .bottom))
    }

    func testStorePersistsAcrossInstances() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = SettingsStore(defaults: defaults)
        store.settings.sensitivity = 2.1
        store.settings.mediaStripEnabled = false

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.settings.sensitivity, 2.1)
        XCTAssertFalse(reloaded.settings.mediaStripEnabled)
    }

    func testMigratesLegacySwipePadSettingsOnce() throws {
        let legacySuite = "io.github.aakku106.hotedge.legacy.\(UUID().uuidString)"
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let legacy = try XCTUnwrap(UserDefaults(suiteName: legacySuite))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            legacy.removePersistentDomain(forName: legacySuite)
            defaults.removePersistentDomain(forName: suiteName)
        }

        var old = Settings()
        old.sensitivity = 1.9
        old.mediaStripEnabled = false
        legacy.set(
            try JSONEncoder().encode(old),
            forKey: "io.github.slidesense.settings.v1"
        )

        let store = SettingsStore(defaults: defaults, legacyDefaults: legacy)
        XCTAssertEqual(store.settings.sensitivity, 1.9)
        XCTAssertFalse(store.settings.mediaStripEnabled)
        XCTAssertNotNil(defaults.data(forKey: "io.github.aakku106.hotedge.settings.v1"))

        // Once migrated, the new copy wins over the old settings.
        store.settings.sensitivity = 0.5
        let reloaded = SettingsStore(defaults: defaults, legacyDefaults: legacy)
        XCTAssertEqual(reloaded.settings.sensitivity, 0.5)
    }

    func testResetToDefaults() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = SettingsStore(defaults: defaults)
        store.settings.edgeWidth = 0.4
        store.resetToDefaults()

        XCTAssertEqual(store.settings, Settings())
    }

    func testSettingsChangePostsNotification() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = SettingsStore(defaults: defaults)
        let expectation = expectation(forNotification: .hotEdgeSettingsDidChange, object: store)
        store.settings.sensitivity = 1.2
        wait(for: [expectation], timeout: 1)
    }
}
