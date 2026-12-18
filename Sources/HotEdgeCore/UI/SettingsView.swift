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
    case edges
    case feel
    case extras
    case apps
    case startup
    case general

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .edges: return "Edges"
        case .feel: return "Feel"
        case .extras: return "Media"
        case .apps: return "Apps"
        case .startup: return "Startup"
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

    // @StateObject instead of @State: the @State macro needs a SwiftUI
    // plugin that only ships with full Xcode, not the Command Line Tools.
    @StateObject private var restoreAlert = RestoreAlertState()
    @StateObject private var appPickerState = AppPickerState()

    var body: some View {
        Group {
            switch tab {
            case .edges: edgesForm
            case .feel: feelForm
            case .extras: extrasForm
            case .apps: appsForm
            case .startup: startupForm
            case .general: generalForm
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .tint(HotEdgeTheme.accent)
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
                Toggle("Swap Sides", isOn: swappedBinding)
                    .toggleStyle(.switch)
                LabeledContent("Edge Width") {
                    slider($store.settings.edgeWidth, in: 0.05...0.45, step: 0.01) {
                        Text(percent(store.settings.edgeWidth))
                    }
                }
                Toggle("Bottom Quarter Only", isOn: $store.settings.bottomQuarterOnly)
                    .toggleStyle(.switch)
                Toggle("Flip Vertical Edges", isOn: $store.settings.flipVerticalEdges)
                    .toggleStyle(.switch)
            } header: {
                Text("Edges")
            } footer: {
                Text("Drag along an edge of the trackpad to change its level. Bottom Quarter Only restricts gestures to the lower quarter, and Flip Vertical Edges fixes a trackpad that reports the axis backwards.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("Sensitivity") {
                    slider($store.settings.sensitivity, in: 0.5...2.5, step: 0.05) {
                        Text(String(format: "%.2f×", store.settings.sensitivity))
                    }
                }
                LabeledContent("Require Modifier") {
                    Picker("Require Modifier", selection: $store.settings.requireModifier) {
                        ForEach(ModifierRequirement.allCases) { modifier in
                            Text(modifier.label).tag(modifier)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            } header: {
                Text("Sensitivity")
            } footer: {
                Text("Sensitivity controls how far a slide has to travel to cover the full range. Require Modifier prevents accidental slides. With Second Finger, rest one finger on the trackpad and slide on an edge with another.")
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
                Text("Precise Sliding uses quarter steps without modifiers. Fine Control narrows the step size while ⇧ and ⌥ are held.")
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
        }
        .formStyle(.grouped)
    }

    // MARK: - Extras

    private var extrasForm: some View {
        Form {
            Section {
                Toggle("Double-Tap Top Right", isOn: $store.settings.quickMuteEnabled)
                    .toggleStyle(.switch)
            } header: {
                Text("Quick Mute")
            } footer: {
                Text("Mutes or unmutes when you double-tap the top-right corner of the trackpad.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Show Media Strip", isOn: $store.settings.mediaStripEnabled)
                    .toggleStyle(.switch)
                Toggle("Reverse Swipe", isOn: $store.settings.mediaStripReverse)
                    .toggleStyle(.switch)
                    .disabled(!store.settings.mediaStripEnabled)
                Toggle("Tap to Play/Pause", isOn: $store.settings.tapToPlayEnabled)
                    .toggleStyle(.switch)
                Toggle("One-Finger Swipe in Second Finger Mode", isOn: $store.settings.mediaStripOneFinger)
                    .toggleStyle(.switch)
                    .disabled(!store.settings.mediaStripEnabled)
            } header: {
                Text("Media Strip")
            } footer: {
                Text("Swipe along the bottom edge to skip tracks; double-tap to play or pause. With One-Finger Swipe on, a single finger on the very bottom edge also skips tracks, even in Second Finger mode.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Slide to Seek", isOn: $store.settings.topScrubEnabled)
                    .toggleStyle(.switch)
            } header: {
                Text("Top Edge")
            } footer: {
                Text("Slide sideways along the top edge to move backward or forward in the song or video that is playing.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Three-Finger Tap to Play/Pause", isOn: $store.settings.tripleTapPlayPause)
                    .toggleStyle(.switch)
            } header: {
                Text("Three-Finger Tap")
            } footer: {
                Text("Tap once with three fingers anywhere on the trackpad to play or pause.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    // MARK: - Apps

    private var appsForm: some View {
        Form {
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
        }
        .formStyle(.grouped)
        .alert("Couldn’t Add App", isPresented: $appPickerState.isFailureShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(appPickerState.failureMessage)
        }
    }

    // MARK: - Startup

    private var startupForm: some View {
        Form {
            Section {
                Toggle("Open at Login", isOn: $store.settings.openAtLogin)
                    .toggleStyle(.switch)
                    .disabled(!LoginItem.isSupported || store.isDeveloperBuild)
            } header: {
                Text("Startup")
            } footer: {
                if store.isDeveloperBuild {
                    Text("XHotEdge is a local developer test build; it never opens at login.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else if LoginItem.isSupported {
                    Text("Launches HotEdge when you log in.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Available when HotEdge runs from an app bundle.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

        }
        .formStyle(.grouped)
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
                Text("Accessibility access lets HotEdge send the media keys used by the three-finger tap and the bottom-edge media strip. Volume and brightness work without it.")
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
                Text("The HUD appears while you slide an edge.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("Show Menu Bar Icon", isOn: $store.settings.showMenuBarIcon)
                    .toggleStyle(.switch)
                    .disabled(store.isDeveloperBuild)
            } header: {
                Text("Menu Bar")
            } footer: {
                if store.isDeveloperBuild {
                    Text("XHotEdge is a local developer test build; the menu bar icon always stays visible.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("With the icon hidden, HotEdge keeps working. Open HotEdge again from Finder, Spotlight, or Launchpad to get back to these settings.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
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
            Text("All edge, feel, extra, and appearance settings will return to their defaults.")
        }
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
            appPickerState.failureMessage = failed.count == 1
                ? "“\(failed[0])” has no bundle identifier, so HotEdge can’t pause in it."
                : "These apps have no bundle identifier, so HotEdge can’t pause in them: \(failed.joined(separator: ", "))."
            appPickerState.isFailureShown = true
        }
    }

    private func appIcon(for app: PausedApp) -> NSImage {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleIdentifier) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return NSImage(named: NSImage.applicationIconName) ?? NSImage()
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

    private var swappedBinding: Binding<Bool> {
        Binding(
            get: { store.settings.swapped },
            set: { store.settings.swapped = $0 }
        )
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

/// Whether the Apps tab's "couldn't add app" alert is showing.
final class AppPickerState: ObservableObject {
    @Published var isFailureShown = false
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
