import SwiftUI

/// A System Settings-style sidebar: a search field at the top and colored
/// icon rows grouped into sections.
struct SettingsSidebarView: View {
    @Binding var selection: SettingsTab
    @Binding var musicBehaviorShown: Bool
    @Binding var searchText: String

    private static let groups: [SettingsSidebarGroup] = [
        SettingsSidebarGroup(title: "Gestures", tabs: [.trackpad, .edges, .corners, .media]),
        SettingsSidebarGroup(title: "App", tabs: [.behavior, .general])
    ]

    private var filteredGroups: [SettingsSidebarGroup] {
        Self.groups.compactMap { group in
            let tabs = group.tabs.filter { $0.matches(searchText: searchText) }
            return tabs.isEmpty ? nil : SettingsSidebarGroup(title: group.title, tabs: tabs)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            SettingsSidebarSearchField(text: $searchText)
                .padding(.horizontal, 10)
                .padding(.top, 8)
                .padding(.bottom, 6)

            ScrollView {
                if filteredGroups.isEmpty {
                    Text("No Results")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 28)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(filteredGroups) { group in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(group.title)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.leading, 8)
                                    .padding(.bottom, 2)

                                ForEach(group.tabs) { tab in
                                    SettingsSidebarRow(
                                        tab: tab,
                                        isSelected: tab == selection,
                                        action: { select(tab) }
                                    )
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, 6)
                    .padding(.bottom, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .scrollIndicators(.never)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            Rectangle()
                .fill(.regularMaterial)
                .ignoresSafeArea()
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)
                .ignoresSafeArea()
        }
    }

    private func select(_ tab: SettingsTab) {
        musicBehaviorShown = false
        selection = tab
    }
}

private struct SettingsSidebarGroup: Identifiable {
    let title: String
    let tabs: [SettingsTab]
    var id: String { title }
}

private struct SettingsSidebarRow: View {
    let tab: SettingsTab
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(tab.iconColor)
                    Image(systemName: tab.symbolName)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .frame(width: 20, height: 20)

                Text(tab.title)
                    .font(.system(size: 13))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .frame(height: 28)
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(backgroundFill)
            }
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var backgroundFill: Color {
        if isSelected {
            return Color.primary.opacity(0.10)
        }
        if isHovered {
            return Color.primary.opacity(0.055)
        }
        return .clear
    }
}

private struct SettingsSidebarSearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)

            TextField("Search", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear Search")
            }
        }
        .padding(.horizontal, 7)
        .frame(height: 24)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(0.055))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(Color.primary.opacity(0.09), lineWidth: 1)
        }
    }
}
