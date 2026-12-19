import AppKit
import SwiftUI

/// A selectable area on the trackpad diagram in the experimental configurator.
enum TrackpadRegion: String, CaseIterable, Identifiable {
    case leftEdge
    case rightEdge
    case topEdge
    case bottomEdge
    case topLeftCorner
    case topRightCorner
    case bottomLeftCorner
    case bottomRightCorner
    case centerTap

    var id: String { rawValue }

    var title: String {
        if let corner { return corner.title }
        switch self {
        case .leftEdge: return "Left Edge"
        case .rightEdge: return "Right Edge"
        case .topEdge: return "Top Edge"
        case .bottomEdge: return "Bottom Edge"
        case .centerTap: return "Three-Finger Tap"
        default: return ""
        }
    }

    /// The configured edge for edge regions; corners and taps return nil.
    var edge: Edge? {
        switch self {
        case .leftEdge: return .left
        case .rightEdge: return .right
        case .topEdge: return .top
        case .bottomEdge: return .bottom
        case .topLeftCorner, .topRightCorner, .bottomLeftCorner, .bottomRightCorner, .centerTap:
            return nil
        }
    }

    /// The configured corner for corner regions; edges and taps return nil.
    var corner: Corner? {
        switch self {
        case .topLeftCorner: return .topLeft
        case .topRightCorner: return .topRight
        case .bottomLeftCorner: return .bottomLeft
        case .bottomRightCorner: return .bottomRight
        case .leftEdge, .rightEdge, .topEdge, .bottomEdge, .centerTap:
            return nil
        }
    }

    func gestureLabel(settings: Settings) -> String {
        guard let edge else {
            if corner != nil { return "One-finger double-tap" }
            return self == .centerTap ? "Three-finger tap" : ""
        }
        let vertical = edge == .left || edge == .right
        if settings.action(for: edge) == .media {
            return vertical ? "Vertical swipe & double-tap" : "Sideways swipe & double-tap"
        }
        return vertical ? "Vertical slide" : "Sideways slide"
    }

    func gestureSymbol(settings: Settings) -> String {
        guard let edge else { return "hand.tap.fill" }
        if settings.action(for: edge) == .media { return "hand.draw.fill" }
        return edge == .left || edge == .right ? "arrow.up.and.down" : "arrow.left.and.right"
    }

    func actionLabel(settings: Settings) -> String {
        if let edge {
            return settings.action(for: edge).label
        }
        if let corner {
            return settings.action(for: corner).label
        }
        return self == .centerTap ? "Play / Pause" : ""
    }

    func actionSymbol(settings: Settings) -> String {
        if let edge {
            return settings.action(for: edge).symbolName
        }
        if let corner {
            return settings.action(for: corner).symbolName
        }
        return self == .centerTap ? "playpause.fill" : "hand.tap.fill"
    }

    /// Compact label drawn inside the trackpad diagram.
    func mapLabel(settings: Settings) -> String {
        if let corner {
            return settings.action(for: corner).shortLabel
        }
        if let edge {
            switch edge {
            case .left: return "L"
            case .right: return "R"
            case .top, .bottom: return settings.action(for: edge).label
            }
        }
        return self == .centerTap ? "3-Finger Tap" : ""
    }

    func summary(settings: Settings) -> String {
        if let edge {
            let action = settings.action(for: edge)
            let vertical = edge == .left || edge == .right
            let location = "the \(edge.label.lowercased())"
            switch action {
            case .volume, .brightness:
                let axis = vertical ? "up or down" : "left or right"
                return "Slide \(axis) along \(location) to change \(action.label.lowercased())."
            case .seek:
                if vertical {
                    return "Slide up along \(location) to move forward, or down to move backward."
                }
                return "Slide sideways along \(location) to move through the current song or video."
            case .media:
                if vertical {
                    return "Swipe up or down along \(location) to skip tracks, or double-tap it to play or pause."
                }
                return "Swipe sideways along \(location) to skip tracks, or double-tap it to play or pause."
            }
        }
        if let corner {
            let action = settings.action(for: corner)
            return "Double-tap the \(corner.positionLabel) corner with one finger to \(action.label.lowercased())."
        }
        return self == .centerTap ? "Tap anywhere with three fingers to play or pause." : ""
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
            .frame(width: 430, height: 236)
            .frame(maxWidth: .infinity)

            TrackpadRegionInspector(store: store, region: state.selectedRegion)
        }
        .padding(.horizontal, 24)
        .padding(.top, 16)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                Text("Trackpad")
                    .font(.system(size: 15, weight: .semibold))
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

            HStack(alignment: .center, spacing: 10) {
                Text("Select a region to configure its gesture.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Text("Sensitivity")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                    Slider(value: globalSensitivityBinding, in: 0.5...2.5)
                        .frame(width: 92)
                    Text(String(format: "%.2f×", store.settings.sensitivity))
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 38, alignment: .trailing)
                }
                .help("Global sensitivity — applies to every edge slide, seek and media swipe.")
            }
        }
    }

    private var globalSensitivityBinding: Binding<Double> {
        Binding(
            get: { store.settings.sensitivity },
            set: { raw in
                let clamped = min(max(raw, 0.5), 2.5)
                let rounded = (clamped / 0.05).rounded() * 0.05
                if rounded != store.settings.sensitivity {
                    store.settings.sensitivity = rounded
                }
            }
        )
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

                ForEach(TrackpadRegion.allCases) { region in
                    regionButton(
                        region,
                        frame: frames[region] ?? .zero,
                        icon: region.actionSymbol(settings: store.settings),
                        label: region.mapLabel(settings: store.settings),
                        vertical: region.edge == .left || region.edge == .right
                    )
                }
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
            .topLeftCorner: CGRect(
                x: inner.minX,
                y: inner.minY,
                width: cornerWidth,
                height: cornerHeight
            ),
            .topRightCorner: CGRect(
                x: inner.maxX - cornerWidth,
                y: inner.minY,
                width: cornerWidth,
                height: cornerHeight
            ),
            .bottomLeftCorner: CGRect(
                x: inner.minX,
                y: inner.maxY - cornerHeight,
                width: cornerWidth,
                height: cornerHeight
            ),
            .bottomRightCorner: CGRect(
                x: inner.maxX - cornerWidth,
                y: inner.maxY - cornerHeight,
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
        let isCorner = region.corner != nil
        let cornerRadius: CGFloat = region == .centerTap
            ? min(frame.height / 2, 24)
            : (isCorner ? 12 : 10)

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
                    HStack(spacing: isCorner ? 3 : 4) {
                        Image(systemName: icon)
                            .font(.system(size: isCorner ? 9 : 10, weight: .semibold))
                        Text(label)
                            .font(.system(size: isCorner ? 9 : 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(isCorner ? 0.6 : 0.8)
                    }
                    .padding(.horizontal, isCorner ? 2 : 4)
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
        if let corner = region.corner {
            return settings.isCornerEnabled(corner)
        }
        switch region {
        case .leftEdge: return settings.leftEdgeEnabled
        case .rightEdge: return settings.rightEdgeEnabled
        case .topEdge: return settings.topEdgeEnabled
        case .bottomEdge: return settings.bottomEdgeEnabled
        case .centerTap: return settings.tripleTapPlayPause
        default: return false
        }
    }
}

// MARK: - Region inspector

private struct TrackpadRegionInspector: View {
    @ObservedObject var store: SettingsStore
    let region: TrackpadRegion
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var appPickerState = AppPickerState()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            Divider()
                .opacity(0.6)

            VStack(alignment: .leading, spacing: 7) {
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
                        title: region.gestureLabel(settings: store.settings),
                        icon: region.gestureSymbol(settings: store.settings)
                    )
                }
            }

            if hasRelatedSettings {
                Divider()
                    .opacity(0.4)
                relatedSettings
                    .disabled(!isEnabled)
                    .opacity(isEnabled ? 1 : 0.5)
            }

            Text(footnote)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.07), lineWidth: 1)
        )
        .alert(appPickerState.failureTitle, isPresented: $appPickerState.isFailureShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(appPickerState.failureMessage)
        }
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
        .frame(minHeight: 22)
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
        } else if let corner = region.corner {
            Picker("Assigned Action", selection: cornerActionBinding(corner)) {
                ForEach(CornerAction.allCases) { action in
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
                title: region.actionLabel(settings: store.settings),
                icon: region.actionSymbol(settings: store.settings)
            )
        }
    }

    private var hasRelatedSettings: Bool {
        switch region {
        case .topLeftCorner, .topRightCorner, .bottomLeftCorner, .bottomRightCorner, .centerTap:
            return false
        case .leftEdge, .rightEdge, .topEdge, .bottomEdge:
            return true
        }
    }

    @ViewBuilder
    private var relatedSettings: some View {
        switch region {
        case .leftEdge, .rightEdge:
            settingRow("Edge Width") {
                edgeWidthControl
            }
            settingRow("Bottom Quarter Only") {
                Toggle("Bottom Quarter Only", isOn: $store.settings.bottomQuarterOnly)
                    .labelsHidden()
                    .toggleStyle(.switch)
            }
            if edgeAction == .media {
                mediaSettings()
            }
            middleAppRow

        case .topEdge, .bottomEdge:
            settingRow("Edge Width") {
                edgeWidthControl
            }
            if edgeAction == .media {
                mediaSettings()
            }
            middleAppRow

        case .topLeftCorner, .topRightCorner, .bottomLeftCorner, .bottomRightCorner, .centerTap:
            EmptyView()
        }
    }

    @ViewBuilder
    private var middleAppRow: some View {
        if let edge = region.edge {
            let app = store.settings.middleApp(for: edge)
            settingRow("Middle Double-Tap") {
                HStack(spacing: 8) {
                    Button {
                        chooseMiddleApp(for: edge)
                    } label: {
                        HStack(spacing: 5) {
                            Image(nsImage: AppIcon.image(forBundleIdentifier: app.bundleIdentifier))
                                .resizable()
                                .frame(width: 16, height: 16)
                            Text(app.name)
                                .font(.system(size: 12))
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .frame(maxWidth: 150, alignment: .leading)
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .help("Choose the app to open when double-tapping the middle of the \(edge.label.lowercased()).")

                    Toggle("\(edge.middleTitle) App", isOn: middleEnabledBinding(edge))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
        }
    }

    private func chooseMiddleApp(for edge: Edge) {
        guard let message = pickMiddleApp(for: edge, store: store) else { return }
        appPickerState.failureTitle = "Couldn’t Choose App"
        appPickerState.failureMessage = message
        appPickerState.isFailureShown = true
    }

    private func middleEnabledBinding(_ edge: Edge) -> Binding<Bool> {
        Binding(
            get: { store.settings.isMiddleEnabled(edge) },
            set: { store.settings.setMiddleEnabled($0, for: edge) }
        )
    }

    @ViewBuilder
    private func mediaSettings() -> some View {
        togglePair(
            ("Reverse Swipe", $store.settings.mediaStripReverse),
            ("Tap to Play/Pause", $store.settings.tapToPlayEnabled)
        )
    }

    private var edgeWidthControl: some View {
        HStack(spacing: 8) {
            Slider(value: edgeWidthBinding, in: 0.05...0.45)
                .frame(width: 190)
            Text(String(format: "%.0f%%", store.settings.edgeWidth * 100))
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
    }

    private var edgeWidthBinding: Binding<Double> {
        Binding(
            get: { store.settings.edgeWidth },
            set: { raw in
                let clamped = min(max(raw, 0.05), 0.45)
                let rounded = (clamped / 0.01).rounded() * 0.01
                if rounded != store.settings.edgeWidth {
                    store.settings.edgeWidth = rounded
                }
            }
        )
    }

    private func togglePair(
        _ first: (title: String, binding: Binding<Bool>),
        _ second: (title: String, binding: Binding<Bool>)
    ) -> some View {
        HStack(spacing: 12) {
            toggleCell(first.title, isOn: first.binding)
            toggleCell(second.title, isOn: second.binding)
        }
        .frame(minHeight: 22)
    }

    private func toggleCell(_ title: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12.5))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
        if let corner = region.corner {
            return settings.isCornerEnabled(corner)
        }
        switch region {
        case .leftEdge: return settings.leftEdgeEnabled
        case .rightEdge: return settings.rightEdgeEnabled
        case .topEdge: return settings.topEdgeEnabled
        case .bottomEdge: return settings.bottomEdgeEnabled
        case .centerTap: return settings.tripleTapPlayPause
        default: return false
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { isEnabled },
            set: { value in
                if let corner = region.corner {
                    store.settings.setCornerEnabled(value, for: corner)
                    return
                }
                switch region {
                case .leftEdge: store.settings.leftEdgeEnabled = value
                case .rightEdge: store.settings.rightEdgeEnabled = value
                case .topEdge: store.settings.topEdgeEnabled = value
                case .bottomEdge: store.settings.bottomEdgeEnabled = value
                case .centerTap: store.settings.tripleTapPlayPause = value
                default: break
                }
            }
        )
    }

    private var edgeAction: EdgeAction? {
        guard let edge = region.edge else { return nil }
        return store.settings.action(for: edge)
    }

    private var actionBinding: Binding<EdgeAction>? {
        guard let edge = region.edge else { return nil }
        return Binding(
            get: { store.settings.action(for: edge) },
            set: { store.settings.setAction($0, for: edge) }
        )
    }

    private func cornerActionBinding(_ corner: Corner) -> Binding<CornerAction> {
        Binding(
            get: { store.settings.action(for: corner) },
            set: { store.settings.setAction($0, for: corner) }
        )
    }

    private var footnote: String {
        switch region {
        case .leftEdge, .rightEdge:
            return "Rest one finger and slide the edge with another. Edge Width and Bottom Quarter Only apply to both side edges; Sensitivity applies to every edge."
        case .topEdge:
            return "Rest one finger and slide sideways along the top edge with another. Edge Width sets the top strip size; Sensitivity applies to every edge."
        case .bottomEdge:
            return "Rest one finger and slide sideways along the bottom edge with another. Edge Width sets the bottom strip size; Sensitivity applies to every edge."
        case .topLeftCorner, .topRightCorner, .bottomLeftCorner, .bottomRightCorner:
            let base = "Corner double-taps use one finger with no second finger or modifier, and work separately from two-finger edge gestures."
            if let corner = region.corner, store.settings.action(for: corner) == .lowPowerMode {
                return base + " Enabling Low Power Mode asks for administrator approval unless passwordless sudo is configured."
            }
            return base
        case .centerTap:
            return "Three-finger tap works anywhere on the trackpad."
        }
    }
}
