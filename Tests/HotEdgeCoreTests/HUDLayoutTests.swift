import AppKit
import XCTest
@testable import HotEdgeCore

/// Geometry and state tests for the HUD, plus an opt-in snapshot harness.
///
/// Set `HOTEDGE_SNAPSHOT_DIR` to write 2× PNGs of every HUD state in both
/// appearances:
///
///     HOTEDGE_SNAPSHOT_DIR=/tmp/hudshots swift test --filter HUDLayoutTests
final class HUDLayoutTests: XCTestCase {

    private let size = NSSize(width: HUDMetrics.panelWidth, height: HUDMetrics.panelHeight)

    // MARK: - Helpers

    /// A HUD laid out at its real size on a 2× backing scale. No window is
    /// created, so `HUDView` falls back to scale 2 deterministically.
    private func makeHUD() -> HUDView {
        let view = HUDView(frame: NSRect(origin: .zero, size: size))
        view.layoutSubtreeIfNeeded()
        view.layout()
        return view
    }

    @discardableResult
    private func laidOut(_ view: HUDView) -> HUDView {
        view.frame = NSRect(origin: .zero, size: size)
        view.layoutSubtreeIfNeeded()
        view.layout()
        return view
    }

    // MARK: - Panel size

    func testPanelSizeConstant() {
        XCTAssertEqual(HUDView.preferredSize.width, 300)
        XCTAssertEqual(HUDView.preferredSize.height, 64)
        XCTAssertEqual(HUDMetrics.panelWidth, 300)
        XCTAssertEqual(HUDMetrics.panelHeight, 64)
        // A full capsule, like the system volume HUD.
        XCTAssertEqual(HUDMetrics.cornerRadius, HUDMetrics.panelHeight / 2)
    }

    func testRetinaContentsScale() {
        let hud = makeHUD()
        XCTAssertEqual(hud.trackLayer.contentsScale, 2, accuracy: 0.0001)
        XCTAssertEqual(hud.fillLayer.contentsScale, 2, accuracy: 0.0001)
    }

    // MARK: - Bar geometry

    func testBarRectIsExact() {
        let hud = laidOut(makeHUD())
        hud.configure(edge: .volume, level: 0.5, muted: false, animated: false)
        laidOut(hud)

        let expected = CGRect(x: 70, y: 30, width: 208, height: 4)
        XCTAssertEqual(hud.barRect, expected)
        XCTAssertEqual(hud.trackLayer.frame, expected)
        XCTAssertEqual(hud.fillLayer.position, CGPoint(x: 70, y: 32))
    }

    func testBarIsFourPointsTallAndSegmented() {
        let hud = laidOut(makeHUD())
        hud.configure(edge: .volume, level: 0.5, muted: false, animated: false)
        laidOut(hud)

        XCTAssertEqual(hud.trackLayer.bounds.height, 4)
        XCTAssertEqual(hud.fillLayer.bounds.height, 4)
        // The segments come from masks on both layers.
        XCTAssertNotNil(hud.trackLayer.mask)
        XCTAssertNotNil(hud.fillLayer.mask)
        XCTAssertEqual(HUDMetrics.segmentCount, 16)
    }

    func testFillWidths() {
        let hud = laidOut(makeHUD())

        let cases: [(level: Double, expected: CGFloat)] = [
            (0.0, 0),
            (0.5, 104),
            (1.0, 208)
        ]

        for testCase in cases {
            hud.configure(
                edge: .volume,
                level: testCase.level,
                muted: false,
                animated: false
            )
            laidOut(hud)
            XCTAssertEqual(hud.fillWidth, testCase.expected, accuracy: 0.0001, "level \(testCase.level)")
            XCTAssertEqual(
                hud.fillLayer.bounds.width,
                testCase.expected,
                accuracy: 0.0001,
                "layer width at level \(testCase.level)"
            )
        }
    }

    func testTinyLevelsSnapToZeroOrShowASliver() {
        let hud = laidOut(makeHUD())

        hud.configure(edge: .volume, level: 0.001, muted: false, animated: false)
        laidOut(hud)
        XCTAssertEqual(hud.fillWidth, 0, "0.001 is below the visibility threshold")
        XCTAssertEqual(hud.fillLayer.bounds.width, 0)

        hud.configure(edge: .volume, level: 0.01, muted: false, animated: false)
        laidOut(hud)
        XCTAssertEqual(hud.fillWidth, 208 * 0.01, accuracy: 0.0001, "1 % shows a sliver of the first segment")
    }

    // MARK: - Icon geometry

    func testLevelIconFrame() {
        let hud = laidOut(makeHUD())
        hud.configure(edge: .volume, level: 0.5, muted: false, animated: false)
        laidOut(hud)

        let expected = CGRect(x: 22, y: 14, width: 36, height: 36)
        XCTAssertEqual(hud.iconFrame, expected)
        XCTAssertEqual(hud.iconView.frame, expected)
    }

    func testMediaIconFrameIsCentred() {
        let hud = laidOut(makeHUD())
        hud.configure(media: .playPause)
        laidOut(hud)

        let expected = CGRect(x: 130, y: 17, width: 40, height: 30)
        XCTAssertEqual(hud.iconFrame, expected)
        XCTAssertEqual(hud.iconView.frame, expected)
        XCTAssertTrue(hud.trackLayer.isHidden)
        XCTAssertTrue(hud.fillLayer.isHidden)
    }

    // MARK: - Scrub state

    func testScrubShowsTimeAndShortensBar() {
        let hud = laidOut(makeHUD())
        hud.configure(scrubPosition: 83, duration: 244, forward: true, animated: false)
        laidOut(hud)

        XCTAssertTrue(hud.showsTime)
        XCTAssertFalse(hud.timeLabel.isHidden)
        XCTAssertEqual(hud.timeLabel.stringValue, "1:23 / 4:04")
        XCTAssertEqual(hud.timeLabel.frame, CGRect(x: 194, y: 23, width: 84, height: 18))
        XCTAssertEqual(hud.barRect, CGRect(x: 70, y: 30, width: 114, height: 4))
        XCTAssertEqual(hud.fillWidth, 114 * 83 / 244, accuracy: 0.0001)
        XCTAssertEqual(hud.iconSymbolName, "forward.fill")

        hud.configure(scrubPosition: 83, duration: 244, forward: false, animated: false)
        laidOut(hud)

        XCTAssertEqual(hud.iconSymbolName, "backward.fill")
        XCTAssertEqual(hud.timeLabel.stringValue, "1:23 / 4:04")
    }

    // MARK: - Message state

    func testMessageHidesBarAndCentresText() {
        let hud = laidOut(makeHUD())
        hud.configure(message: "Nothing playing")
        laidOut(hud)

        XCTAssertEqual(hud.messageLabel.stringValue, "Nothing playing")
        XCTAssertFalse(hud.messageLabel.isHidden)
        XCTAssertTrue(hud.iconView.isHidden)
        XCTAssertTrue(hud.trackLayer.isHidden)
        XCTAssertTrue(hud.fillLayer.isHidden)
        XCTAssertEqual(hud.messageLabel.frame, CGRect(x: 22, y: 22, width: 256, height: 20))
    }

    func testMessageDoesNotLeakIntoLevelHUD() {
        let hud = laidOut(makeHUD())
        hud.configure(message: "Nothing playing")
        laidOut(hud)

        hud.configure(edge: .volume, level: 0.5, muted: false, animated: false)
        laidOut(hud)

        XCTAssertTrue(hud.messageLabel.isHidden)
        XCTAssertFalse(hud.iconView.isHidden)
        XCTAssertFalse(hud.trackLayer.isHidden)
    }

    // MARK: - Muted state

    func testMutedStateUsesSlashSymbolAndDimmedFill() {
        let hud = laidOut(makeHUD())

        hud.configure(edge: .volume, level: 0.6, muted: true, animated: false)
        laidOut(hud)

        XCTAssertEqual(hud.iconSymbolName, "speaker.slash.fill")
        XCTAssertNotNil(hud.fillLayer.backgroundColor)
        XCTAssertEqual(hud.fillLayer.backgroundColor?.alpha ?? -1, 0.40, accuracy: 0.001)
        XCTAssertEqual(hud.fillWidth, 208 * 0.6, accuracy: 0.5)

        hud.configure(edge: .volume, level: 0.6, muted: false, animated: false)
        laidOut(hud)

        XCTAssertEqual(hud.iconSymbolName, "speaker.wave.2.fill")
        XCTAssertGreaterThan(hud.fillLayer.backgroundColor?.alpha ?? -1, 0.40)
    }

    // MARK: - Appearance

    func testHUDRecolorsLiveWhenSystemAppearanceChanges() {
        let light = NSAppearance(named: .aqua)!
        let dark = NSAppearance(named: .darkAqua)!

        let states: [(
            name: String,
            configure: (HUDView) -> Void,
            hasIcon: Bool,
            hasTime: Bool,
            hasMessage: Bool
        )] = [
            ("level", { $0.configure(edge: .volume, level: 0.5, muted: false, animated: false) }, true, false, false),
            ("muted", { $0.configure(edge: .volume, level: 0.6, muted: true, animated: false) }, true, false, false),
            ("media", { $0.configure(media: .playPause) }, true, false, false),
            ("scrub", { $0.configure(scrubPosition: 83, duration: 244, forward: true, animated: false) }, true, true, false),
            ("message", { $0.configure(message: "Nothing playing") }, false, false, true)
        ]

        for state in states {
            let hud = makeHUD()
            hud.appearance = light
            state.configure(hud)

            let lightColor = hud.currentContentColor
            let lightTrack = hud.trackLayer.backgroundColor
            let lightIconTint = hud.iconView.contentTintColor
            let lightTime = hud.timeLabel.textColor
            let lightMessage = hud.messageLabel.textColor

            // Setting the inherited appearance is what AppKit does when the
            // user changes macOS appearance from Settings, Control Center or
            // a Shortcut.
            hud.appearance = dark

            XCTAssertNotNil(hud.currentContentColor, state.name)
            XCTAssertNotEqual(
                hud.currentContentColor,
                lightColor,
                "\(state.name) should resolve a new content colour"
            )
            XCTAssertNotEqual(
                hud.trackLayer.backgroundColor,
                lightTrack,
                "\(state.name) should recolour the track"
            )
            if state.hasIcon {
                XCTAssertEqual(
                    hud.iconView.contentTintColor,
                    hud.currentContentColor,
                    "\(state.name) icon tint should follow the new colour"
                )
                XCTAssertNotEqual(
                    hud.iconView.contentTintColor,
                    lightIconTint,
                    "\(state.name) icon palette should follow the new colour"
                )
            } else {
                XCTAssertTrue(hud.iconView.isHidden, "\(state.name) should keep the icon hidden")
            }
            if state.hasTime {
                XCTAssertEqual(
                    hud.timeLabel.textColor,
                    hud.currentContentColor,
                    "\(state.name) time label should follow the new colour"
                )
                XCTAssertNotEqual(
                    hud.timeLabel.textColor,
                    lightTime,
                    "\(state.name) time label should be recoloured"
                )
            }
            if state.hasMessage {
                XCTAssertEqual(
                    hud.messageLabel.textColor,
                    hud.currentContentColor,
                    "\(state.name) message label should follow the new colour"
                )
                XCTAssertNotEqual(
                    hud.messageLabel.textColor,
                    lightMessage,
                    "\(state.name) message label should be recoloured"
                )
            }
        }
    }

    // MARK: - Symbols

    func testEveryMediaSymbolIsAValidSFSymbol() {
        for symbol in MediaSymbol.allCases {
            let name = symbol.hudSymbolName
            XCTAssertNotNil(
                NSImage(systemSymbolName: name, accessibilityDescription: nil),
                "\(name) is not a valid SF Symbol"
            )
        }
    }

    func testLevelSymbolsAreValidSFSymbols() {
        for edge in EdgeAction.allCases {
            XCTAssertNotNil(
                NSImage(systemSymbolName: edge.symbolName, accessibilityDescription: nil),
                "\(edge.symbolName) is not a valid SF Symbol"
            )
        }
        XCTAssertNotNil(NSImage(systemSymbolName: "speaker.slash.fill", accessibilityDescription: nil))
        XCTAssertNotNil(NSImage(systemSymbolName: "forward.fill", accessibilityDescription: nil))
        XCTAssertNotNil(NSImage(systemSymbolName: "backward.fill", accessibilityDescription: nil))
    }

    // MARK: - Snapshots

    private enum SnapshotState {
        case level(EdgeAction, Double, Bool)
        case scrub(position: Double, duration: Double, forward: Bool)
        case media(MediaSymbol)
        case message(String)

        var name: String {
            switch self {
            case let .level(edge, level, muted):
                if muted {
                    return "muted-\(Int((level * 100).rounded()))"
                }
                return "\(edge.rawValue)-\(Int((level * 100).rounded()))"
            case let .scrub(_, _, forward):
                return forward ? "scrub-forward" : "scrub-backward"
            case let .media(symbol):
                switch symbol {
                case .playPause: return "media-playpause"
                case .next: return "media-next"
                case .previous: return "media-previous"
                }
            case .message:
                return "message-nothing-playing"
            }
        }
    }

    private static let snapshotStates: [SnapshotState] = [
        .level(.volume, 0.0, false),
        .level(.volume, 0.01, false),
        .level(.volume, 0.5, false),
        .level(.volume, 1.0, false),
        .level(.volume, 0.6, true),
        .level(.brightness, 0.86, false),
        .scrub(position: 83, duration: 244, forward: true),
        .scrub(position: 150, duration: 244, forward: false),
        .media(.playPause),
        .media(.next),
        .media(.previous),
        .message("Nothing playing")
    ]

    func testSnapshotRendersEveryState() throws {
        guard let directory = ProcessInfo.processInfo.environment["HOTEDGE_SNAPSHOT_DIR"],
              !directory.isEmpty
        else {
            throw XCTSkip("HOTEDGE_SNAPSHOT_DIR not set; skipping HUD snapshots")
        }

        let folder = URL(fileURLWithPath: directory, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let appearances: [(NSAppearance.Name, String, NSColor)] = [
            (.aqua, "light", NSColor(srgbRed: 0.95, green: 0.95, blue: 0.97, alpha: 1)),
            (.darkAqua, "dark", NSColor(srgbRed: 0.11, green: 0.11, blue: 0.13, alpha: 1))
        ]

        for state in Self.snapshotStates {
            for (appearance, appearanceName, backdrop) in appearances {
                let hud = HUDView(frame: NSRect(origin: .zero, size: size))
                hud.appearance = NSAppearance(named: appearance)

                switch state {
                case let .level(edge, level, muted):
                    hud.configure(
                        edge: edge,
                        level: level,
                        muted: muted,
                        animated: false
                    )
                case let .scrub(position, duration, forward):
                    hud.configure(
                        scrubPosition: position,
                        duration: duration,
                        forward: forward,
                        animated: false
                    )
                case let .media(symbol):
                    hud.configure(media: symbol)
                case let .message(text):
                    hud.configure(message: text)
                }

                hud.replaceBackgroundForSnapshot(color: backdrop)
                laidOut(hud)

                let data = try XCTUnwrap(renderPNG(hud), "could not render \(state.name)-\(appearanceName)")
                let file = folder.appendingPathComponent("hud-\(state.name)-\(appearanceName).png")
                try data.write(to: file)
                print("snapshot: \(file.path)")
            }
        }
    }

    /// Renders the view hierarchy at 2× into PNG data.
    private func renderPNG(_ view: NSView) -> Data? {
        let scale: CGFloat = 2
        let bounds = view.bounds
        guard bounds.width > 0, bounds.height > 0 else { return nil }

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int((bounds.width * scale).rounded()),
            pixelsHigh: Int((bounds.height * scale).rounded()),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return nil
        }
        rep.size = bounds.size

        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        view.cacheDisplay(in: bounds, to: rep)

        return rep.representation(using: .png, properties: [:])
    }
}
