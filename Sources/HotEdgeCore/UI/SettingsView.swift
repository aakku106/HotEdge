import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Observable mirror of the accessibility permission so the settings window
/// can re-render the permission row when the system state changes.
final class PermissionState: ObservableObject {
    @Published private(set) var isTrusted: Bool

    /// Where `refresh()` reads the current state from. Defaults to the real
    /// accessibility check; tests inject a stub.
    private let provider: () -> Bool

    init(provider: @escaping () -> Bool = { AccessibilityPermission.isTrusted }) {
        self.provider = provider
        self.isTrusted = provider()
    }

    /// Fixed-value convenience used by previews and snapshots.
    convenience init(isTrusted: Bool) {
        self.init(provider: { isTrusted })
    }

    func refresh() {
        let current = provider()
        if current != isTrusted {
            isTrusted = current
        }
    }
}

/// The tabs of the settings window. Public so the app's snapshot tooling can
/// drive the window programmatically.
public enum SettingsTab: String, CaseIterable, Hashable, Identifiable {
    case exp
    case edges
    case media
    case feel
    case general

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .exp: return "Exp"
        case .edges: return "Edges"
        case .media: return "Media"
        case .feel: return "Feel"
        case .general: return "General"
        }
    }
}

/// The SwiftUI content of the settings window. The tab strip lives in the
/// window toolbar (`SettingsRootView`) and switches which grouped form shows
/// here.
struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @ObservedObject var permissionState: PermissionState
    @Binding var selection: SettingsTab
    var onQuit: () -> Void

    var body: some View {
        SettingsTabContent(
            tab: selection,
            store: store,
            permissionState: permissionState,
            onQuit: onQuit
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .windowBackgroundColor))
        .tint(HotEdgeTheme.accent)
    }
}

/// The titlebar tab strip. SwiftUI's native `TabView` tab strip ignores
/// `.tint` on macOS, so this small segmented control replaces it and paints
/// the active tab with HotEdge's hot orange accent.
struct SettingsTabBar: View {
    @ObservedObject var model: SettingsWindowModel

    var body: some View {
        HStack(spacing: 2) {
            ForEach(SettingsTab.allCases) { tab in
                let isSelected = model.selection == tab
                Button {
                    model.selection = tab
                } label: {
                    Text(tab.title)
                        .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background {
                            if isSelected {
                                Capsule()
                                    .fill(HotEdgeTheme.accent)
                                    .overlay(
                                        Capsule().stroke(
                                            HotEdgeTheme.accentGlow.opacity(0.6),
                                            lineWidth: 1
                                        )
                                    )
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.thinMaterial, in: Capsule())
        .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 1))
        .fixedSize()
    }
}

/// The grouped form for one tab. Kept separate from `SettingsView` so each tab
/// can be measured on its own with `NSHostingView.fittingSize`.
struct SettingsTabContent: View {
    let tab: SettingsTab
    @ObservedObject var store: SettingsStore
    @ObservedObject var permissionState: PermissionState
    var onQuit: () -> Void = { NSApp.terminate(nil) }
    var initialRegion: TrackpadRegion = .leftEdge

    // @StateObject instead of @State: the @State macro needs a SwiftUI
    // plugin that only ships with full Xcode, not the Command Line Tools.
    @StateObject private var restoreAlert = RestoreAlertState()
    @StateObject private var appPickerState = AppPickerState()

    var body: some View {
        Group {
            switch tab {
            case .exp: expForm
            case .edges: edgesForm
            case .media: mediaForm
            case .feel: feelForm
            case .general: generalForm
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tint(HotEdgeTheme.accent)
    }

    // MARK: - Exp

    private var expForm: some View {
        TrackpadConfiguratorView(store: store, initialRegion: initialRegion)
    }

    // MARK: - Edges

    private var edgesForm: some View {
        Form {
            Section {
                LabeledContent("Left Edge") {
                    actionPicker($store.settings.leftEdge)
                }
                LabeledContent("Right Edge") {
                    actionPicker($store.settings.rightEdge)
                }
                LabeledContent("Top Edge") {
                    actionPicker($store.settings.topEdge)
                }
                LabeledContent("Bottom Edge") {
                    actionPicker($store.settings.bottomEdge)
                }
            } header: {
                Text("Edge Actions")
            } footer: {
                Text("Each edge can use any action. Volume and Brightness change by sliding; Seek moves through playback; Media swipes to skip tracks and double-taps to play or pause.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Edge Width") {
                    slider($store.settings.edgeWidth, in: 0.05...0.45, step: 0.01) {
                        Text(percent(store.settings.edgeWidth))
                    }
                }
                Toggle("Bottom Quarter Only", isOn: $store.settings.bottomQuarterOnly)
                    .toggleStyle(.switch)
            } header: {
                Text("Gesture Area")
            } footer: {
                Text("Edge Width controls how much of the trackpad counts as an edge. Bottom Quarter Only restricts side-edge gestures to the lower quarter.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Sensitivity") {
                    slider($store.settings.sensitivity, in: 0.5...2.5, step: 0.05) {
                        Text(String(format: "%.2f×", store.settings.sensitivity))
                    }
                }
            } header: {
                Text("Sensitivity")
            } footer: {
                Text("Sensitivity controls how far a slide has to travel to cover the full range. Every edge gesture uses two fingers: rest one finger on the trackpad and slide along an edge with the other.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Feel

    private var feelForm: some View {
        Form {
            Section {
                Toggle("Freeze Cursor", isOn: $store.settings.freezeCursor)
                    .toggleStyle(.switch)
                Toggle("Precise Sliding", isOn: $store.settings.preciseSliding)
                    .toggleStyle(.switch)
                Toggle("Fine Control with ⇧⌥", isOn: $store.settings.fineControlWithModifiers)
                    .toggleStyle(.switch)
            } header: {
                Text("While Sliding")
            } footer: {
                Text("Precise Sliding uses quarter steps. Fine Control uses finer steps while ⇧ and ⌥ are held, the only keyboard modifiers HotEdge uses.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Haptics", isOn: $store.settings.hapticsEnabled)
                    .toggleStyle(.switch)
                LabeledContent("Strength") {
                    Picker("Strength", selection: $store.settings.hapticStrength) {
                        ForEach(HapticStrength.allCases) { strength in
                            Text(strength.label).tag(strength)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                    .disabled(!store.settings.hapticsEnabled)
                }
            } header: {
                Text("Haptics")
            } footer: {
                Text("A soft tick for every step of the level.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Show HUD", isOn: $store.settings.showHUD)
                    .toggleStyle(.switch)
                LabeledContent("Appearance") {
                    Picker("Appearance", selection: $store.settings.appearance) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            } header: {
                Text("HUD")
            } footer: {
                Text("The HUD appears while you slide an edge or use a media gesture.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Media

    private var mediaForm: some View {
        Form {
            Section {
                Toggle("Reverse Swipe", isOn: $store.settings.mediaStripReverse)
                    .toggleStyle(.switch)
                Toggle("Tap to Play/Pause", isOn: $store.settings.tapToPlayEnabled)
                    .toggleStyle(.switch)
            } header: {
                Text("Media Edges")
            } footer: {
                Text("On Media edges, swipe with two fingers to skip tracks and double-tap to play or pause. An enabled middle app owns double-taps in that region.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 14),
                        GridItem(.flexible(), spacing: 14)
                    ],
                    alignment: .leading,
                    spacing: 8
                ) {
                    ForEach(Self.middleAppEdgeOrder, id: \.self) { edge in
                        middleEdgeAppCell(edge)
                    }
                }
            } header: {
                Text("Edge Middle Double-Taps")
            } footer: {
                Text("Double-tap an edge’s middle to open its app; corners stay separate.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                ForEach(Corner.allCases) { corner in
                    LabeledContent(corner.title) {
                        HStack(spacing: 10) {
                            Picker(corner.title, selection: cornerActionBinding(corner)) {
                                ForEach(CornerAction.allCases) { action in
                                    Text(action.label).tag(action)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .fixedSize()
                            .disabled(!store.settings.isCornerEnabled(corner))

                            Toggle("\(corner.title) Double-Tap", isOn: cornerEnabledBinding(corner))
                                .labelsHidden()
                                .toggleStyle(.switch)
                        }
                    }
                }
            } header: {
                Text("Corner Double-Taps")
            } footer: {
                Text("Double-tap a corner with one finger to run its action, separate from edges. Low Power Mode asks for administrator approval unless passwordless sudo is configured.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Three-Finger Tap to Play/Pause", isOn: $store.settings.tripleTapPlayPause)
                    .toggleStyle(.switch)
            } header: {
                Text("Tap Gestures")
            } footer: {
                Text("Tap once with three fingers anywhere on the trackpad to play or pause.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .alert(appPickerState.failureTitle, isPresented: $appPickerState.isFailureShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(appPickerState.failureMessage)
        }
    }

    // MARK: - General

    private var generalForm: some View {
        Form {
            Section {
                LabeledContent("Accessibility") {
                    if permissionState.isTrusted {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                            Text("Granted")
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Button("Open System Settings…") {
                            AccessibilityPermission.requestIfNeeded()
                            AccessibilityPermission.openSystemSettings()
                            permissionState.refresh()
                        }
                        .hotEdgeGlassButton()
                    }
                }
            } header: {
                Text("Permissions")
            } footer: {
                Text("Accessibility access lets HotEdge send the media keys used by Media edges and the three-finger tap. Volume, Brightness and Seek work without it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                if store.settings.pausedApps.isEmpty {
                    Text("No paused apps. HotEdge stays active in every app.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.settings.pausedApps) { app in
                        HStack(spacing: 10) {
                            Image(nsImage: appIcon(for: app))
                                .resizable()
                                .frame(width: 24, height: 24)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(app.name)
                                Text(app.bundleIdentifier)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer(minLength: 8)
                            Button {
                                store.settings.removePausedApp(bundleIdentifier: app.bundleIdentifier)
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.borderless)
                            .help("Remove \(app.name)")
                            .accessibilityLabel("Remove \(app.name)")
                        }
                    }
                }

                Button("Add App…") {
                    chooseAppsToPause()
                }
                .hotEdgeGlassButton()
            } header: {
                Text("Paused Apps")
            } footer: {
                Text("HotEdge turns all gestures off while one of these apps is in front. Add games or drawing apps where edge touches happen by accident.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Open at Login", isOn: $store.settings.openAtLogin)
                    .toggleStyle(.switch)
                    .disabled(!LoginItem.isSupported || store.isDeveloperBuild)
                Toggle("Show Menu Bar Icon", isOn: $store.settings.showMenuBarIcon)
                    .toggleStyle(.switch)
                    .disabled(store.isDeveloperBuild)
            } header: {
                Text("Startup & Menu Bar")
            } footer: {
                Text(startupAndMenuBarFootnote)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Button("Quit HotEdge", role: .destructive) {
                    onQuit()
                }
                .hotEdgeGlassButton()
                .tint(.red)

                Button("Restore Defaults…") {
                    restoreAlert.isShown = true
                }
                .hotEdgeGlassButton()
            } header: {
                Text("Application")
            } footer: {
                Text("HotEdge \(Self.appVersion) · based on SlideSense by shashvat1965, thank you! · MIT licensed")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .alert("Restore default settings?", isPresented: $restoreAlert.isShown) {
            Button("Cancel", role: .cancel) {}
            Button("Restore Defaults", role: .destructive) {
                store.resetToDefaults()
            }
        } message: {
            Text("All settings will return to their defaults.")
        }
        .alert(appPickerState.failureTitle, isPresented: $appPickerState.isFailureShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(appPickerState.failureMessage)
        }
    }

    private var startupAndMenuBarFootnote: String {
        if store.isDeveloperBuild {
            return "XHotEdge is a local developer test build; it never opens at login and always keeps its menu bar icon visible."
        }
        let menuBar = "With the menu bar icon hidden, HotEdge keeps working; open HotEdge again from Finder, Spotlight, or Launchpad to get back to these settings."
        if LoginItem.isSupported {
            return "Open at Login launches HotEdge when you log in. " + menuBar
        }
        return "Open at Login is available when HotEdge runs from an app bundle. " + menuBar
    }

    // MARK: - Controls

    private func chooseAppsToPause() {
        let panel = NSOpenPanel()
        panel.title = "Pause HotEdge in Apps"
        panel.message = "Choose apps where HotEdge should turn gestures off."
        panel.prompt = "Add"
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        guard panel.runModal() == .OK else { return }

        var updated = store.settings
        var failed: [String] = []
        for url in panel.urls {
            if let app = PausedApp(applicationURL: url) {
                updated.addPausedApp(app)
            } else {
                failed.append(url.deletingPathExtension().lastPathComponent)
            }
        }
        store.settings = updated

        if !failed.isEmpty {
            appPickerState.failureTitle = "Couldn’t Add App"
            appPickerState.failureMessage = failed.count == 1
                ? "“\(failed[0])” has no bundle identifier, so HotEdge can’t pause in it."
                : "These apps have no bundle identifier, so HotEdge can’t pause in them: \(failed.joined(separator: ", "))."
            appPickerState.isFailureShown = true
        }
    }

    private func chooseMiddleApp(for edge: Edge) {
        guard let message = pickMiddleApp(for: edge, store: store) else { return }
        appPickerState.failureTitle = "Couldn’t Choose App"
        appPickerState.failureMessage = message
        appPickerState.isFailureShown = true
    }

    private static let middleAppEdgeOrder: [Edge] = [.left, .right, .top, .bottom]

    private func middleEdgeAppCell(_ edge: Edge) -> some View {
        let app = store.settings.middleApp(for: edge)
        return HStack(spacing: 6) {
            Button {
                chooseMiddleApp(for: edge)
            } label: {
                HStack(spacing: 5) {
                    Text(edge.middleTitle)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Image(nsImage: AppIcon.image(forBundleIdentifier: app.bundleIdentifier))
                        .resizable()
                        .frame(width: 16, height: 16)
                    Text(app.name)
                        .font(.system(size: 11.5))
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .controlSize(.small)
            .hotEdgeGlassButton()
            .help("Choose the app to open when double-tapping the middle of the \(edge.label.lowercased()).")

            Toggle("\(edge.middleTitle) App", isOn: middleEnabledBinding(edge))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
    }

    private func middleEnabledBinding(_ edge: Edge) -> Binding<Bool> {
        Binding(
            get: { store.settings.isMiddleEnabled(edge) },
            set: { store.settings.setMiddleEnabled($0, for: edge) }
        )
    }

    private func appIcon(for app: PausedApp) -> NSImage {
        AppIcon.image(forBundleIdentifier: app.bundleIdentifier)
    }

    private func actionPicker(_ selection: Binding<EdgeAction>) -> some View {
        Picker("", selection: selection) {
            ForEach(EdgeAction.allCases) { action in
                Text(action.label).tag(action)
            }
        }
        .labelsHidden()
        .pickerStyle(.menu)
        .fixedSize()
    }

    private func cornerActionBinding(_ corner: Corner) -> Binding<CornerAction> {
        Binding(
            get: { store.settings.action(for: corner) },
            set: { store.settings.setAction($0, for: corner) }
        )
    }

    private func cornerEnabledBinding(_ corner: Corner) -> Binding<Bool> {
        Binding(
            get: { store.settings.isCornerEnabled(corner) },
            set: { store.settings.setCornerEnabled($0, for: corner) }
        )
    }

    private func slider(
        _ value: Binding<Double>,
        in range: ClosedRange<Double>,
        step: Double,
        @ViewBuilder valueText: () -> Text
    ) -> some View {
        // A stepped SwiftUI slider draws tick marks on macOS, which no Apple
        // preferences slider does. Keep it continuous and round on the way in.
        let snapped = Binding<Double>(
            get: { value.wrappedValue },
            set: { raw in
                let clamped = min(max(raw, range.lowerBound), range.upperBound)
                let rounded = (clamped / step).rounded() * step
                if rounded != value.wrappedValue {
                    value.wrappedValue = rounded
                }
            }
        )
        return HStack(spacing: 8) {
            Slider(value: snapped, in: range)
            valueText()
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .trailing)
        }
        .frame(width: 280)
    }

    private func percent(_ value: Double) -> String {
        String(format: "%.0f%%", value * 100)
    }

    private static var appVersion: String {
        HotEdgeVersion.marketing
    }
}

/// Whether the "Restore default settings?" alert is showing.
final class RestoreAlertState: ObservableObject {
    @Published var isShown = false
}

/// Whether the Paused Apps section's "couldn't add app" alert is showing.
final class AppPickerState: ObservableObject {
    @Published var isFailureShown = false
    @Published var failureTitle = "Couldn’t Add App"
    @Published var failureMessage = ""
}

/// Liquid Glass buttons on macOS 26+, standard bordered buttons before that.
///
/// `GlassButtonStyle` only exists in the macOS 26 SDK, so the typed code is
/// compiled out when building with an older toolchain, matching the HUD's
/// `NSGlassEffectView` fallback.
private struct HotEdgeGlassButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) {
            content.buttonStyle(.glass)
        } else {
            content.buttonStyle(.bordered)
        }
        #else
        content.buttonStyle(.bordered)
        #endif
    }
}

private extension View {
    func hotEdgeGlassButton() -> some View {
        modifier(HotEdgeGlassButtonModifier())
    }
}
