import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @StateObject private var settings = AppSettings.shared
    @ObservedObject private var store = VaultStore.shared

    var body: some View {
        TabView {
            GeneralSettingsView(settings: settings, store: store)
                .tabItem { Label("General", systemImage: "gearshape") }

            AppearanceSettingsView(settings: settings)
                .tabItem { Label("Appearance", systemImage: "paintpalette") }

            SizesSettingsView(settings: settings)
                .tabItem { Label("Sizes", systemImage: "arrow.up.left.and.arrow.down.right") }
        }
        .frame(width: 580, height: 520)
        .tint(settings.tint)
    }
}

// MARK: - General

private struct GeneralSettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var store: VaultStore
    @State private var showResetConfirmation = false

    var body: some View {
        Form {
            Section("Vault") {
                LabeledContent("Location") {
                    HStack(spacing: 8) {
                        Text(store.vaultURL?.path ?? "No vault open")
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                            .help(store.vaultURL?.path ?? "")
                        Button("Change…") { store.openVault() }
                        Button("Reveal") { revealVault() }
                            .disabled(store.vaultURL == nil)
                        Button("Close") { store.closeVault() }
                            .disabled(store.vaultURL == nil)
                    }
                }
            }

            Section("Editing") {
                Toggle("Auto-save changes", isOn: $settings.autoSaveEnabled)

                LabeledContent("Auto-save delay") {
                    Stepper(value: $settings.autoSaveDelay, in: 0.5...10, step: 0.5) {
                        Text(String(format: "%.1f s", settings.autoSaveDelay))
                            .monospacedDigit()
                    }
                    .disabled(!settings.autoSaveEnabled)
                }

                Toggle("Show properties panel by default", isOn: $settings.showProperties)
                Toggle("Confirm before deleting notes", isOn: $settings.confirmBeforeDelete)

                LabeledContent("Default folder for new notes") {
                    HStack(spacing: 6) {
                        TextField("Vault root", text: $settings.newNoteFolder)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                        Menu {
                            Button("Vault root") { settings.newNoteFolder = "" }
                            if !store.folders.isEmpty {
                                Divider()
                                ForEach(store.folders, id: \.self) { folder in
                                    Button(folder) { settings.newNoteFolder = folder }
                                }
                            }
                        } label: {
                            Image(systemName: "chevron.down")
                        }
                        .menuStyle(.borderlessButton)
                        .frame(width: 24)
                    }
                }
                Text("Used when no folder is selected in the sidebar.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Sidebar") {
                Toggle("Show folders", isOn: $settings.showFoldersSection)
                Toggle("Show tags", isOn: $settings.showTagsSection)
            }

            Section("Note list") {
                Toggle("Show folder names", isOn: $settings.showFolderInList)
                Toggle("Compact rows", isOn: $settings.compactRows)
            }

            Section("Reminders") {
                LabeledContent("Reminders file") {
                    HStack(spacing: 6) {
                        TextField("Reminders.md", text: $settings.remindersFile)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 220)
                    }
                }
                Text("Vault-relative path to the md file that stores reminders. Per-vault override below.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Show completed reminders", isOn: $settings.remindersShowCompleted)
                Toggle("Keep reminders window on top", isOn: $settings.remindersKeepOnTop)
                Toggle("Enable notifications", isOn: $settings.remindersNotifications)
                LabeledContent("Quiet hours start") {
                    Stepper(value: $settings.remindersQuietStart, in: 0...23) {
                        Text("\\(settings.remindersQuietStart):00")
                    }
                }
                LabeledContent("Quiet hours end") {
                    Stepper(value: $settings.remindersQuietEnd, in: 0...23) {
                        Text("\\(settings.remindersQuietEnd):00")
                    }
                }
            }

            Section("Per-vault overrides") {
                if let vaultURL = store.vaultURL {
                    Text(vaultURL.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Toggle("Override 'Show properties by default' for this vault", isOn: Binding(
                        get: { settings.vaultOverride(for: vaultURL, key: "settings.showProperties") as? Bool ?? settings.showProperties },
                        set: { settings.setVaultOverride(for: vaultURL, key: "settings.showProperties", value: $0) }
                    ))
                    Toggle("Override 'Confirm before deleting' for this vault", isOn: Binding(
                        get: { settings.vaultOverride(for: vaultURL, key: "settings.confirmBeforeDelete") as? Bool ?? settings.confirmBeforeDelete },
                        set: { settings.setVaultOverride(for: vaultURL, key: "settings.confirmBeforeDelete", value: $0) }
                    ))
                    LabeledContent("Override default folder") {
                        TextField("Vault root", text: Binding(
                            get: { settings.vaultOverride(for: vaultURL, key: "settings.newNoteFolder") as? String ?? settings.newNoteFolder },
                            set: { settings.setVaultOverride(for: vaultURL, key: "settings.newNoteFolder", value: $0) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                    }
                    LabeledContent("Override reminders file") {
                        TextField("Reminders.md", text: Binding(
                            get: { settings.vaultOverride(for: vaultURL, key: "settings.remindersFile") as? String ?? settings.remindersFile },
                            set: { settings.setVaultOverride(for: vaultURL, key: "settings.remindersFile", value: $0) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                    }
                    LabeledContent("Override reminders new folder") {
                        TextField("Vault root", text: Binding(
                            get: { settings.vaultOverride(for: vaultURL, key: "settings.remindersNewFolder") as? String ?? settings.remindersNewFolder },
                            set: { settings.setVaultOverride(for: vaultURL, key: "settings.remindersNewFolder", value: $0) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                    }
                    HStack {
                        Spacer()
                        Button("Clear Overrides for This Vault") {
                            settings.clearVaultOverrides(for: vaultURL)
                        }
                        .disabled(!settings.hasVaultOverrides(for: vaultURL))
                    }
                } else {
                    Text("Open a vault to configure per-vault overrides.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Settings data") {
                HStack {
                    Button("Export Settings…") { exportSettings() }
                    Button("Import Settings…") { importSettings() }
                    Spacer()
                    Button("Reset All Settings…", role: .destructive) {
                        showResetConfirmation = true
                    }
                }
            }
        }
        .formStyle(.grouped)
        .alert("Reset all settings?", isPresented: $showResetConfirmation) {
            Button("Cancel", role: .cancel) { }
            Button("Reset", role: .destructive) { settings.resetAll() }
        } message: {
            Text("Appearance, fonts, sizes, and general preferences return to their defaults. Your vault and notes are not affected.")
        }
    }

    private func revealVault() {
        guard let url = store.vaultURL else { return }
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: url.path)
    }

    private func exportSettings() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "MacD-settings.json"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try settings.exportJSON()
                try data.write(to: url)
            } catch {
                store.errorMessage = error.localizedDescription
            }
        }
    }

    private func importSettings() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try Data(contentsOf: url)
                try settings.importJSON(data)
            } catch {
                store.errorMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Appearance

private struct AppearanceSettingsView: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Theme") {
                Picker("Appearance", selection: $settings.appearance) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                LabeledContent("Accent color") {
                    AccentColorPicker(selection: $settings.accent)
                }
            }

            Section("Preview") {
                Picker("Markdown theme", selection: $settings.previewTheme) {
                    ForEach(PreviewThemeChoice.allCases) { theme in
                        Text(theme.label).tag(theme)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("Text") {
                LabeledContent("Editor font size") {
                    HStack(spacing: 10) {
                        Slider(value: $settings.editorFontSize, in: 10...24, step: 1)
                            .frame(width: 180)
                        Text("\(Int(settings.editorFontSize)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 46, alignment: .trailing)
                    }
                }

                Toggle("Use monospaced font in the editor", isOn: $settings.editorMonospaced)

                LabeledContent("Preview font size") {
                    HStack(spacing: 10) {
                        Slider(value: $settings.previewFontSize, in: 11...28, step: 1)
                            .frame(width: 180)
                        Text("\(Int(settings.previewFontSize)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 46, alignment: .trailing)
                    }
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Preview sample")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Text("The quick brown fox jumps over the lazy dog.")
                        .font(.system(size: settings.previewFontSize))
                    Text("# Heading · **bold** · `code` · [[wikilink]]")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
        }
        .formStyle(.grouped)
    }
}

/// Row of accent swatches. The leading swatch follows the system accent.
private struct AccentColorPicker: View {
    @Binding var selection: AccentChoice

    var body: some View {
        HStack(spacing: 7) {
            ForEach(AccentChoice.allCases) { choice in
                Button {
                    selection = choice
                } label: {
                    ZStack {
                        if choice == .system {
                            Circle()
                                .fill(AngularGradient(
                                    colors: [.red, .orange, .yellow, .green, .blue, .purple, .red],
                                    center: .center
                                ))
                        } else {
                            Circle().fill(choice.color ?? .accentColor)
                        }
                        if selection == choice {
                            Circle()
                                .strokeBorder(.primary, lineWidth: 2)
                                .padding(-3)
                        }
                    }
                    .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .help(choice.label)
                .accessibilityLabel(choice.label)
            }
        }
    }
}

// MARK: - Sizes

private struct SizesSettingsView: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Form {
            Section("Columns") {
                LabeledContent("Sidebar width") {
                    sizeSlider(value: $settings.sidebarWidth, range: 180...340, step: 10)
                }
                LabeledContent("Note list width") {
                    sizeSlider(value: $settings.noteListWidth, range: 220...440, step: 10)
                }
            }

            Section("Preview") {
                LabeledContent("Line width") {
                    sizeSlider(value: $settings.previewLineWidth, range: 480...1400, step: 20)
                }
                Text("Caps how wide the rendered Markdown grows on large windows.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Spacer()
                    Button("Restore Default Sizes") {
                        settings.sidebarWidth = 220
                        settings.noteListWidth = 280
                        settings.previewLineWidth = 760
                    }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func sizeSlider(
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        HStack(spacing: 10) {
            Slider(value: value, in: range, step: step)
                .frame(width: 180)
            Text("\(Int(value.wrappedValue)) pt")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 46, alignment: .trailing)
        }
    }
}

#Preview {
    SettingsView()
}
