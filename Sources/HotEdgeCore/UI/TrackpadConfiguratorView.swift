import AppKit
import SwiftUI

/// A selectable area on the trackpad diagram in the experimental configurator.
enum TrackpadRegion: String, CaseIterable, Identifiable {
    case leftEdge
    case rightEdge
    case topEdge
    case bottomEdge
    case topRightCorner
    case centerTap

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leftEdge: return "Left Edge"
        case .rightEdge: return "Right Edge"
        case .topEdge: return "Top Edge"
        case .bottomEdge: return "Bottom Edge"
        case .topRightCorner: return "Top-Right Corner"
        case .centerTap: return "Three-Finger Tap"
        }
    }

    var gestureLabel: String {
        switch self {
        case .leftEdge, .rightEdge: return "Vertical slide"
        case .topEdge: return "Sideways slide"
        case .bottomEdge: return "Swipe & double-tap"
        case .topRightCorner: return "Double-tap"
        case .centerTap: return "Three-finger tap"
        }
    }

    var gestureSymbol: String {
        switch self {
        case .leftEdge, .rightEdge: return "arrow.up.and.down"
        case .topEdge: return "arrow.left.and.right"
        case .bottomEdge: return "hand.draw.fill"
        case .topRightCorner, .centerTap: return "hand.tap.fill"
        }
    }

    var fixedActionLabel: String {
        switch self {
        case .leftEdge, .rightEdge: return ""
        case .topEdge: return "Seek"
        case .bottomEdge: return "Next / Previous Track"
        case .topRightCorner: return "Mute / Unmute"
        case .centerTap: return "Play / Pause"
        }
    }

    var fixedActionSymbol: String {
        switch self {
        case .leftEdge, .rightEdge: return "slider.vertical.3"
        case .topEdge: return "arrow.left.and.right"
        case .bottomEdge: return "forward.end.fill"
        case .topRightCorner: return "speaker.slash.fill"
        case .centerTap: return "playpause.fill"
        }
    }

    /// Tap regions have no travel distance to scale.
    var supportsSensitivity: Bool {
        switch self {
        case .leftEdge, .rightEdge, .topEdge, .bottomEdge: return true
        case .topRightCorner, .centerTap: return false
        }
    }

    func actionLabel(settings: Settings) -> String {
        switch self {
        case .leftEdge: return settings.leftEdge.label
        case .rightEdge: return settings.rightEdge.label
        default: return fixedActionLabel
        }
    }

    func actionSymbol(settings: Settings) -> String {
        switch self {
        case .leftEdge: return settings.leftEdge.symbolName
        case .rightEdge: return settings.rightEdge.symbolName
        default: return fixedActionSymbol
        }
    }

    func summary(settings: Settings) -> String {
        switch self {
        case .leftEdge:
            return "Slide up or down along the left edge to change \(settings.leftEdge.label.lowercased())."
        case .rightEdge:
            return "Slide up or down along the right edge to change \(settings.rightEdge.label.lowercased())."
        case .topEdge:
            return "Slide sideways along the top edge to seek in the current song or video."
        case .bottomEdge:
            return "Swipe sideways to skip tracks, or double-tap to play or pause."
        case .topRightCorner:
            return "Double-tap the top-right corner to mute or unmute."
        case .centerTap:
            return "Tap anywhere with three fingers to play or pause."
        }
    }
}

/// Selection and hover state for the interactive trackpad diagram.
final class TrackpadConfiguratorState: ObservableObject {
    @Published var selectedRegion: TrackpadRegion
    @Published var hoveredRegion: TrackpadRegion?

    init(selectedRegion: TrackpadRegion = .leftEdge) {
        self.selectedRegion = selectedRegion
    }
}

/// Experimental visual trackpad configurator: pick a region on the large
/// trackpad diagram and tune it in the inspector below.
struct TrackpadConfiguratorView: View {
    @ObservedObject var store: SettingsStore
    @StateObject private var state: TrackpadConfiguratorState

    init(store: SettingsStore, initialRegion: TrackpadRegion = .leftEdge) {
        self.store = store
        _state = StateObject(wrappedValue: TrackpadConfiguratorState(selectedRegion: initialRegion))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            TrackpadMapView(
                store: store,
                selectedRegion: $state.selectedRegion,
                hoveredRegion: $state.hoveredRegion
            )
            .frame(width: 430, height: 258)
            .frame(maxWidth: .infinity)

            TrackpadRegionInspector(store: store, region: state.selectedRegion)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Trackpad")
                    .font(.system(size: 15, weight: .semibold))
                Text("Select a region to configure its gesture.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text("EXPERIMENTAL")
                .font(.system(size: 9, weight: .bold))
                .tracking(0.6)
                .foregroundStyle(HotEdgeTheme.accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(HotEdgeTheme.accent.opacity(0.12)))
                .overlay(Capsule().stroke(HotEdgeTheme.accent.opacity(0.28), lineWidth: 0.5))
        }
    }
}

// MARK: - Trackpad diagram

private struct TrackpadMapView: View {
    @ObservedObject var store: SettingsStore
    @Binding var selectedRegion: TrackpadRegion
    @Binding var hoveredRegion: TrackpadRegion?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let frames = regionFrames(in: size)
            ZStack {
                surface

                regionButton(
                    .topEdge,
                    frame: frames[.topEdge] ?? .zero,
                    icon: TrackpadRegion.topEdge.actionSymbol(settings: store.settings),
                    label: "Seek",
                    vertical: false
                )
                regionButton(
                    .bottomEdge,
                    frame: frames[.bottomEdge] ?? .zero,
                    icon: TrackpadRegion.bottomEdge.actionSymbol(settings: store.settings),
                    label: "Media",
                    vertical: false
                )
                regionButton(
                    .leftEdge,
                    frame: frames[.leftEdge] ?? .zero,
                    icon: TrackpadRegion.leftEdge.actionSymbol(settings: store.settings),
                    label: "L",
                    vertical: true
                )
                regionButton(
                    .rightEdge,
                    frame: frames[.rightEdge] ?? .zero,
                    icon: TrackpadRegion.rightEdge.actionSymbol(settings: store.settings),
                    label: "R",
                    vertical: true
                )
                regionButton(
                    .topRightCorner,
                    frame: frames[.topRightCorner] ?? .zero,
                    icon: TrackpadRegion.topRightCorner.actionSymbol(settings: store.settings),
                    label: "Mute",
                    vertical: false
                )
                regionButton(
                    .centerTap,
                    frame: frames[.centerTap] ?? .zero,
                    icon: TrackpadRegion.centerTap.actionSymbol(settings: store.settings),
                    label: "3-Finger Tap",
                    vertical: false
                )
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var surface: some View {
        let cornerRadius: CGFloat = 26
        let topColor: Color = colorScheme == .dark
            ? Color(red: 0.22, green: 0.22, blue: 0.24)
            : Color(white: 0.98)
        let bottomColor: Color = colorScheme == .dark
            ? Color(red: 0.11, green: 0.11, blue: 0.13)
            : Color(white: 0.86)

        return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [topColor, bottomColor],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.08 : 0.42),
                                Color.clear
                            ],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                    .allowsHitTesting(false)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius - 4, style: .continuous)
                    .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07), lineWidth: 1)
                    .padding(5)
                    .allowsHitTesting(false)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.22 : 0.9),
                                Color.black.opacity(colorScheme == .dark ? 0.35 : 0.16)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.45 : 0.18),
                radius: 16,
                x: 0,
                y: 9
            )
    }

    private func regionFrames(in size: CGSize) -> [TrackpadRegion: CGRect] {
        let settings = store.settings
        let inset: CGFloat = 11
        let inner = CGRect(
            x: inset,
            y: inset,
            width: max(size.width - inset * 2, 0),
            height: max(size.height - inset * 2, 0)
        )

        let edgeWidth = CGFloat(min(max(settings.edgeWidth, 0.05), 0.45))
        let stripFraction = max(edgeWidth, 0.15)
        let sideWidth = max(inner.width * edgeWidth, 28)
        let sideHeight = settings.bottomQuarterOnly ? inner.height * 0.25 : inner.height
        let sideY = settings.bottomQuarterOnly ? inner.maxY - sideHeight : inner.minY
        let topHeight = max(inner.height * stripFraction, 34)
        let bottomHeight = max(inner.height * stripFraction, 34)
        let topX = inner.minX + inner.width * edgeWidth
        let topWidth = max(inner.width * (1 - edgeWidth * 2), 120)
        let cornerWidth = max(inner.width * 0.16, 66)
        let cornerHeight = max(inner.height * 0.16, 36)
        let centerWidth = inner.width * 0.44
        let centerHeight = inner.height * 0.28

        return [
            .leftEdge: CGRect(x: inner.minX, y: sideY, width: sideWidth, height: sideHeight),
            .rightEdge: CGRect(x: inner.maxX - sideWidth, y: sideY, width: sideWidth, height: sideHeight),
            .topEdge: CGRect(x: topX, y: inner.minY, width: topWidth, height: topHeight),
            .bottomEdge: CGRect(
                x: inner.minX,
                y: inner.maxY - bottomHeight,
                width: inner.width,
                height: bottomHeight
            ),
            .topRightCorner: CGRect(
                x: inner.maxX - cornerWidth,
                y: inner.minY,
                width: cornerWidth,
                height: cornerHeight
            ),
            .centerTap: CGRect(
                x: inner.midX - centerWidth / 2,
                y: inner.midY - centerHeight / 2,
                width: centerWidth,
                height: centerHeight
            )
        ]
    }

    private func regionButton(
        _ region: TrackpadRegion,
        frame: CGRect,
        icon: String,
        label: String,
        vertical: Bool
    ) -> some View {
        let isSelected = selectedRegion == region
        let isHovered = hoveredRegion == region
        let isEnabled = isRegionEnabled(region)
        let cornerRadius: CGFloat = region == .centerTap
            ? min(frame.height / 2, 24)
            : (region == .topRightCorner ? 12 : 10)

        let fill: Color = {
            if isSelected {
                return HotEdgeTheme.accent.opacity(colorScheme == .dark ? 0.34 : 0.30)
            }
            if isHovered {
                return HotEdgeTheme.accent.opacity(0.18)
            }
            if isEnabled {
                return HotEdgeTheme.accent.opacity(colorScheme == .dark ? 0.12 : 0.10)
            }
            return Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.05)
        }()

        let stroke: Color = {
            if isSelected {
                return HotEdgeTheme.accent
            }
            if isHovered {
                return HotEdgeTheme.accent.opacity(0.65)
            }
            if isEnabled {
                return HotEdgeTheme.accent.opacity(0.38)
            }
            return Color.primary.opacity(0.14)
        }()

        return Button {
            selectedRegion = region
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
                    .overlay(
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(stroke, lineWidth: isSelected ? 1.8 : 1)
                    )
                    .shadow(
                        color: isSelected ? HotEdgeTheme.accent.opacity(0.38) : Color.clear,
                        radius: 7
                    )

                if vertical {
                    VStack(spacing: 3) {
                        Image(systemName: icon)
                            .font(.system(size: 11, weight: .semibold))
                        Text(label)
                            .font(.system(size: 8.5, weight: .bold))
                    }
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: icon)
                            .font(.system(size: 10, weight: .semibold))
                        Text(label)
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.horizontal, 4)
                }
            }
            .foregroundStyle(
                isSelected
                    ? Color.primary
                    : (isEnabled ? Color.primary.opacity(0.78) : Color.secondary.opacity(0.75))
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .frame(width: frame.width, height: frame.height)
        .position(x: frame.midX, y: frame.midY)
        .onHover { hovering in
            if hovering {
                hoveredRegion = region
            } else if hoveredRegion == region {
                hoveredRegion = nil
            }
        }
        .help(region.title)
        .accessibilityLabel(region.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func isRegionEnabled(_ region: TrackpadRegion) -> Bool {
        let settings = store.settings
        switch region {
        case .leftEdge: return settings.leftEdgeEnabled
        case .rightEdge: return settings.rightEdgeEnabled
        case .topEdge: return settings.topScrubEnabled
        case .bottomEdge: return settings.mediaStripEnabled
        case .topRightCorner: return settings.quickMuteEnabled
        case .centerTap: return settings.tripleTapPlayPause
        }
    }
}

// MARK: - Region inspector

private struct TrackpadRegionInspector: View {
    @ObservedObject var store: SettingsStore
    let region: TrackpadRegion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            Divider()
                .opacity(0.6)

            VStack(alignment: .leading, spacing: 10) {
                settingRow("Enabled") {
                    Toggle("Enabled", isOn: enabledBinding)
                        .labelsHidden()
                        .toggleStyle(.switch)
                }

                settingRow("Assigned Action") {
                    actionControl
                }

                settingRow("Gesture Type") {
                    pill(
                        title: region.gestureLabel,
                        icon: region.gestureSymbol
                    )
                }

                sensitivityRow
            }

            Text(footnote)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07), lineWidth: 1)
        )
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(HotEdgeTheme.accent.opacity(0.14))
                    .frame(width: 38, height: 38)
                Image(systemName: region.actionSymbol(settings: store.settings))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(HotEdgeTheme.accent)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(region.title)
                        .font(.system(size: 14, weight: .semibold))
                    if !isEnabled {
                        Text("Off")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color.primary.opacity(0.08)))
                    }
                }
                Text(region.summary(settings: store.settings))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
    }

    private func settingRow<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.system(size: 13))
            Spacer(minLength: 12)
            content()
        }
        .frame(minHeight: 24)
    }

    @ViewBuilder
    private var actionControl: some View {
        if let binding = actionBinding {
            Picker("Assigned Action", selection: binding) {
                ForEach(EdgeAction.allCases) { action in
                    Text(action.label).tag(action)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .fixedSize()
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.5)
        } else {
            pill(
                title: region.fixedActionLabel,
                icon: region.fixedActionSymbol
            )
        }
    }

    private var sensitivityRow: some View {
        settingRow("Sensitivity") {
            if let binding = sensitivityBinding {
                HStack(spacing: 8) {
                    Slider(value: snapped(binding), in: 0.5...2.5)
                        .frame(width: 190)
                    Text(String(format: "%.2f×", binding.wrappedValue))
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 46, alignment: .trailing)
                }
                .disabled(!isEnabled)
                .opacity(isEnabled ? 1 : 0.5)
            } else {
                Text("Not used for taps")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func pill(title: String, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(title)
                .font(.system(size: 12, weight: .medium))
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
        .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
    }

    private var isEnabled: Bool {
        let settings = store.settings
        switch region {
        case .leftEdge: return settings.leftEdgeEnabled
        case .rightEdge: return settings.rightEdgeEnabled
        case .topEdge: return settings.topScrubEnabled
        case .bottomEdge: return settings.mediaStripEnabled
        case .topRightCorner: return settings.quickMuteEnabled
        case .centerTap: return settings.tripleTapPlayPause
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { isEnabled },
            set: { value in
                switch region {
                case .leftEdge: store.settings.leftEdgeEnabled = value
                case .rightEdge: store.settings.rightEdgeEnabled = value
                case .topEdge: store.settings.topScrubEnabled = value
                case .bottomEdge: store.settings.mediaStripEnabled = value
                case .topRightCorner: store.settings.quickMuteEnabled = value
                case .centerTap: store.settings.tripleTapPlayPause = value
                }
            }
        )
    }

    private var actionBinding: Binding<EdgeAction>? {
        switch region {
        case .leftEdge:
            return Binding(
                get: { store.settings.leftEdge },
                set: { store.settings.leftEdge = $0 }
            )
        case .rightEdge:
            return Binding(
                get: { store.settings.rightEdge },
                set: { store.settings.rightEdge = $0 }
            )
        default:
            return nil
        }
    }

    private var sensitivityBinding: Binding<Double>? {
        switch region {
        case .leftEdge, .rightEdge:
            return Binding(
                get: { store.settings.sensitivity },
                set: { store.settings.sensitivity = $0 }
            )
        case .topEdge:
            return Binding(
                get: { store.settings.topScrubSensitivity },
                set: { store.settings.topScrubSensitivity = $0 }
            )
        case .bottomEdge:
            return Binding(
                get: { store.settings.mediaStripSensitivity },
                set: { store.settings.mediaStripSensitivity = $0 }
            )
        default:
            return nil
        }
    }

    private func snapped(_ binding: Binding<Double>) -> Binding<Double> {
        Binding(
            get: { binding.wrappedValue },
            set: { raw in
                let clamped = min(max(raw, 0.5), 2.5)
                let rounded = (clamped / 0.05).rounded() * 0.05
                if rounded != binding.wrappedValue {
                    binding.wrappedValue = rounded
                }
            }
        )
    }

    private var footnote: String {
        switch region {
        case .leftEdge, .rightEdge:
            return "Sensitivity is shared by both side edges. More gesture types and custom actions are coming later."
        case .topEdge:
            return "Higher sensitivity seeks further for the same sideways slide. More actions are coming later."
        case .bottomEdge:
            return "Higher sensitivity skips tracks with a shorter swipe. More actions are coming later."
        case .topRightCorner, .centerTap:
            return "Tap gestures do not use sensitivity. More actions are coming later."
        }
    }
}
