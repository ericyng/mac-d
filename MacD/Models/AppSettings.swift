import AppKit
import SwiftUI

// MARK: - Choices

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max"
        case .dark: "moon"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

enum AccentChoice: String, CaseIterable, Identifiable {
    case system
    case blue
    case indigo
    case purple
    case pink
    case red
    case orange
    case yellow
    case green
    case teal
    case graphite

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: "Default"
        default: rawValue.capitalized
        }
    }

    /// `nil` means "follow the system accent color".
    var color: Color? {
        switch self {
        case .system: nil
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .teal: .teal
        case .graphite: .gray
        }
    }
}

enum PreviewThemeChoice: String, CaseIterable, Identifiable {
    case basic
    case gitHub
    case docC

    var id: String { rawValue }

    var label: String {
        switch self {
        case .basic: "Basic"
        case .gitHub: "GitHub"
        case .docC: "DocC"
        }
    }
}

enum EditorMode: String, CaseIterable, Identifiable {
    case livePreview
    case source
    case reading

    var id: String { rawValue }

    var label: String {
        switch self {
        case .livePreview: "Live Preview"
        case .source: "Source"
        case .reading: "Reading"
        }
    }

    var symbol: String {
        switch self {
        case .livePreview: "pencil.and.scribble"
        case .source: "chevron.left.forwardslash.chevron.right"
        case .reading: "doc.richtext"
        }
    }
}

// MARK: - Settings

/// Persisted user preferences. A single shared instance keeps every window in
/// sync; changes are written straight through to `UserDefaults`.
@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private enum Keys {
        static let appearance = "settings.appearance"
        static let accent = "settings.accent"
        static let previewTheme = "settings.previewTheme"
        static let editorMode = "settings.editorMode"

        static let editorFontSize = "settings.editorFontSize"
        static let editorMonospaced = "settings.editorMonospaced"
        static let previewFontSize = "settings.previewFontSize"

        static let sidebarWidth = "settings.sidebarWidth"
        static let noteListWidth = "settings.noteListWidth"
        static let previewLineWidth = "settings.previewLineWidth"

        static let autoSaveEnabled = "settings.autoSaveEnabled"
        static let autoSaveDelay = "settings.autoSaveDelay"
        static let showProperties = "settings.showProperties"
        static let confirmBeforeDelete = "settings.confirmBeforeDelete"
        static let newNoteFolder = "settings.newNoteFolder"
        static let showFoldersSection = "settings.showFoldersSection"
        static let showTagsSection = "settings.showTagsSection"
        static let showFolderInList = "settings.showFolderInList"
        static let compactRows = "settings.compactRows"
        static let vaultOverrides = "settings.vaultOverrides"

        static let remindersFile = "settings.remindersFile"
        static let remindersNewFolder = "settings.remindersNewFolder"
        static let remindersShowCompleted = "settings.remindersShowCompleted"
        static let remindersKeepOnTop = "settings.remindersKeepOnTop"
        static let remindersNotifications = "settings.remindersNotifications"
        static let remindersQuietStart = "settings.remindersQuietStart"
        static let remindersQuietEnd = "settings.remindersQuietEnd"
    }

    private let defaults: UserDefaults
    @Published private(set) var vaultOverridesVersion = 0

    // MARK: Appearance

    @Published var appearance: AppearanceMode {
        didSet {
            defaults.set(appearance.rawValue, forKey: Keys.appearance)
            applyAppearance()
        }
    }

    @Published var accent: AccentChoice {
        didSet { defaults.set(accent.rawValue, forKey: Keys.accent) }
    }

    @Published var previewTheme: PreviewThemeChoice {
        didSet { defaults.set(previewTheme.rawValue, forKey: Keys.previewTheme) }
    }

    @Published var editorMode: EditorMode {
        didSet { defaults.set(editorMode.rawValue, forKey: Keys.editorMode) }
    }

    // MARK: Fonts

    @Published var editorFontSize: Double {
        didSet { defaults.set(editorFontSize, forKey: Keys.editorFontSize) }
    }

    @Published var editorMonospaced: Bool {
        didSet { defaults.set(editorMonospaced, forKey: Keys.editorMonospaced) }
    }

    @Published var previewFontSize: Double {
        didSet { defaults.set(previewFontSize, forKey: Keys.previewFontSize) }
    }

    // MARK: Layout

    @Published var sidebarWidth: Double {
        didSet { defaults.set(sidebarWidth, forKey: Keys.sidebarWidth) }
    }

    @Published var noteListWidth: Double {
        didSet { defaults.set(noteListWidth, forKey: Keys.noteListWidth) }
    }

    @Published var previewLineWidth: Double {
        didSet { defaults.set(previewLineWidth, forKey: Keys.previewLineWidth) }
    }

    // MARK: General

    @Published var autoSaveEnabled: Bool {
        didSet { defaults.set(autoSaveEnabled, forKey: Keys.autoSaveEnabled) }
    }

    @Published var autoSaveDelay: Double {
        didSet { defaults.set(autoSaveDelay, forKey: Keys.autoSaveDelay) }
    }

    @Published var showProperties: Bool {
        didSet { defaults.set(showProperties, forKey: Keys.showProperties) }
    }

    @Published var confirmBeforeDelete: Bool {
        didSet { defaults.set(confirmBeforeDelete, forKey: Keys.confirmBeforeDelete) }
    }

    @Published var newNoteFolder: String {
        didSet { defaults.set(newNoteFolder, forKey: Keys.newNoteFolder) }
    }

    @Published var showFoldersSection: Bool {
        didSet { defaults.set(showFoldersSection, forKey: Keys.showFoldersSection) }
    }

    @Published var showTagsSection: Bool {
        didSet { defaults.set(showTagsSection, forKey: Keys.showTagsSection) }
    }

    @Published var showFolderInList: Bool {
        didSet { defaults.set(showFolderInList, forKey: Keys.showFolderInList) }
    }

    @Published var compactRows: Bool {
        didSet { defaults.set(compactRows, forKey: Keys.compactRows) }
    }

    // MARK: Reminders

    @Published var remindersFile: String {
        didSet { defaults.set(remindersFile, forKey: Keys.remindersFile) }
    }

    @Published var remindersNewFolder: String {
        didSet { defaults.set(remindersNewFolder, forKey: Keys.remindersNewFolder) }
    }

    @Published var remindersShowCompleted: Bool {
        didSet { defaults.set(remindersShowCompleted, forKey: Keys.remindersShowCompleted) }
    }

    @Published var remindersKeepOnTop: Bool {
        didSet { defaults.set(remindersKeepOnTop, forKey: Keys.remindersKeepOnTop) }
    }

    @Published var remindersNotifications: Bool {
        didSet { defaults.set(remindersNotifications, forKey: Keys.remindersNotifications) }
    }

    @Published var remindersQuietStart: Int {
        didSet { defaults.set(remindersQuietStart, forKey: Keys.remindersQuietStart) }
    }

    @Published var remindersQuietEnd: Int {
        didSet { defaults.set(remindersQuietEnd, forKey: Keys.remindersQuietEnd) }
    }

    /// Accent to apply with `.tint`, falling back to the system accent.
    var tint: Color { accent.color ?? .accentColor }

    // MARK: Init

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        func bool(_ key: String, _ fallback: Bool) -> Bool {
            (defaults.object(forKey: key) as? Bool) ?? fallback
        }
        func double(_ key: String, _ fallback: Double) -> Double {
            guard defaults.object(forKey: key) != nil else { return fallback }
            return defaults.double(forKey: key)
        }
        func string(_ key: String, _ fallback: String) -> String {
            defaults.string(forKey: key) ?? fallback
        }

        _appearance = Published(initialValue:
            AppearanceMode(rawValue: string(Keys.appearance, "system")) ?? .system)
        _accent = Published(initialValue:
            AccentChoice(rawValue: string(Keys.accent, "system")) ?? .system)
        _previewTheme = Published(initialValue:
            PreviewThemeChoice(rawValue: string(Keys.previewTheme, "gitHub")) ?? .gitHub)
        _editorMode = Published(initialValue:
            EditorMode(rawValue: string(Keys.editorMode, "livePreview")) ?? .livePreview)

        _editorFontSize = Published(initialValue: double(Keys.editorFontSize, 13))
        _editorMonospaced = Published(initialValue: bool(Keys.editorMonospaced, true))
        _previewFontSize = Published(initialValue: double(Keys.previewFontSize, 15))

        _sidebarWidth = Published(initialValue: double(Keys.sidebarWidth, 220))
        _noteListWidth = Published(initialValue: double(Keys.noteListWidth, 280))
        _previewLineWidth = Published(initialValue: double(Keys.previewLineWidth, 760))

        _autoSaveEnabled = Published(initialValue: bool(Keys.autoSaveEnabled, true))
        _autoSaveDelay = Published(initialValue: double(Keys.autoSaveDelay, 1.5))
        _showProperties = Published(initialValue: bool(Keys.showProperties, true))
        _confirmBeforeDelete = Published(initialValue: bool(Keys.confirmBeforeDelete, true))
        _newNoteFolder = Published(initialValue: string(Keys.newNoteFolder, ""))
        _showFoldersSection = Published(initialValue: bool(Keys.showFoldersSection, true))
        _showTagsSection = Published(initialValue: bool(Keys.showTagsSection, true))
        _showFolderInList = Published(initialValue: bool(Keys.showFolderInList, true))
        _compactRows = Published(initialValue: bool(Keys.compactRows, false))

        _remindersFile = Published(initialValue: string(Keys.remindersFile, "Reminders.md"))
        _remindersNewFolder = Published(initialValue: string(Keys.remindersNewFolder, ""))
        _remindersShowCompleted = Published(initialValue: bool(Keys.remindersShowCompleted, false))
        _remindersKeepOnTop = Published(initialValue: bool(Keys.remindersKeepOnTop, false))
        _remindersNotifications = Published(initialValue: bool(Keys.remindersNotifications, false))
        _remindersQuietStart = Published(initialValue: (defaults.object(forKey: Keys.remindersQuietStart) as? Int) ?? 22)
        _remindersQuietEnd = Published(initialValue: (defaults.object(forKey: Keys.remindersQuietEnd) as? Int) ?? 8)

        applyAppearance()
    }

    // MARK: Actions

    /// Applies the chosen appearance to every window (including Settings).
    func applyAppearance() {
        NSApplication.shared.appearance = appearance.nsAppearance
    }

    func resetAll() {
        appearance = .system
        accent = .system
        previewTheme = .gitHub
        editorMode = .livePreview
        editorFontSize = 13
        editorMonospaced = true
        previewFontSize = 15
        sidebarWidth = 220
        noteListWidth = 280
        previewLineWidth = 760
        autoSaveEnabled = true
        autoSaveDelay = 1.5
        showProperties = true
        confirmBeforeDelete = true
        newNoteFolder = ""
        showFoldersSection = true
        showTagsSection = true
        showFolderInList = true
        compactRows = false
        remindersFile = "Reminders.md"
        remindersNewFolder = ""
        remindersShowCompleted = false
        remindersKeepOnTop = false
        remindersNotifications = false
        remindersQuietStart = 22
        remindersQuietEnd = 8
    }

    // MARK: - Export / Import

    func exportDictionary() -> [String: Any] {
        [
            Keys.appearance: appearance.rawValue,
            Keys.accent: accent.rawValue,
            Keys.previewTheme: previewTheme.rawValue,
            Keys.editorMode: editorMode.rawValue,
            Keys.editorFontSize: editorFontSize,
            Keys.editorMonospaced: editorMonospaced,
            Keys.previewFontSize: previewFontSize,
            Keys.sidebarWidth: sidebarWidth,
            Keys.noteListWidth: noteListWidth,
            Keys.previewLineWidth: previewLineWidth,
            Keys.autoSaveEnabled: autoSaveEnabled,
            Keys.autoSaveDelay: autoSaveDelay,
            Keys.showProperties: showProperties,
            Keys.confirmBeforeDelete: confirmBeforeDelete,
            Keys.newNoteFolder: newNoteFolder,
            Keys.showFoldersSection: showFoldersSection,
            Keys.showTagsSection: showTagsSection,
            Keys.showFolderInList: showFolderInList,
            Keys.compactRows: compactRows,
            Keys.vaultOverrides: defaults.dictionary(forKey: Keys.vaultOverrides) ?? [:],
        ]
    }

    func exportJSON() throws -> Data {
        try JSONSerialization.data(withJSONObject: exportDictionary(), options: [.prettyPrinted, .sortedKeys])
    }

    func importJSON(_ data: Data) throws {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        if let v = obj[Keys.appearance] as? String, let x = AppearanceMode(rawValue: v) { appearance = x }
        if let v = obj[Keys.accent] as? String, let x = AccentChoice(rawValue: v) { accent = x }
        if let v = obj[Keys.previewTheme] as? String, let x = PreviewThemeChoice(rawValue: v) { previewTheme = x }
        if let v = obj[Keys.editorMode] as? String, let x = EditorMode(rawValue: v) { editorMode = x }
        if let v = obj[Keys.editorFontSize] as? Double { editorFontSize = v }
        if let v = obj[Keys.editorMonospaced] as? Bool { editorMonospaced = v }
        if let v = obj[Keys.previewFontSize] as? Double { previewFontSize = v }
        if let v = obj[Keys.sidebarWidth] as? Double { sidebarWidth = v }
        if let v = obj[Keys.noteListWidth] as? Double { noteListWidth = v }
        if let v = obj[Keys.previewLineWidth] as? Double { previewLineWidth = v }
        if let v = obj[Keys.autoSaveEnabled] as? Bool { autoSaveEnabled = v }
        if let v = obj[Keys.autoSaveDelay] as? Double { autoSaveDelay = v }
        if let v = obj[Keys.showProperties] as? Bool { showProperties = v }
        if let v = obj[Keys.confirmBeforeDelete] as? Bool { confirmBeforeDelete = v }
        if let v = obj[Keys.newNoteFolder] as? String { newNoteFolder = v }
        if let v = obj[Keys.showFoldersSection] as? Bool { showFoldersSection = v }
        if let v = obj[Keys.showTagsSection] as? Bool { showTagsSection = v }
        if let v = obj[Keys.showFolderInList] as? Bool { showFolderInList = v }
        if let v = obj[Keys.compactRows] as? Bool { compactRows = v }
        if let v = obj[Keys.vaultOverrides] as? [String: Any] {
            defaults.set(v, forKey: Keys.vaultOverrides)
            vaultOverridesVersion += 1
        }
    }

    // MARK: - Per-vault overrides

    private func vaultKey(for vault: URL?) -> String? { vault?.path }

    private func overridesDict() -> [String: [String: Any]] {
        defaults.dictionary(forKey: Keys.vaultOverrides) as? [String: [String: Any]] ?? [:]
    }

    private func setOverridesDict(_ dict: [String: [String: Any]]) {
        defaults.set(dict, forKey: Keys.vaultOverrides)
        vaultOverridesVersion += 1
    }

    func vaultOverride(for vault: URL?, key: String) -> Any? {
        guard let k = vaultKey(for: vault) else { return nil }
        return overridesDict()[k]?[key]
    }

    func setVaultOverride(for vault: URL?, key: String, value: Any?) {
        guard let k = vaultKey(for: vault) else { return }
        var all = overridesDict()
        var v = all[k] ?? [:]
        if let value { v[key] = value } else { v.removeValue(forKey: key) }
        if v.isEmpty { all.removeValue(forKey: k) } else { all[k] = v }
        setOverridesDict(all)
    }

    func clearVaultOverrides(for vault: URL?) {
        guard let k = vaultKey(for: vault) else { return }
        var all = overridesDict()
        all.removeValue(forKey: k)
        setOverridesDict(all)
    }

    func hasVaultOverrides(for vault: URL?) -> Bool {
        guard let k = vaultKey(for: vault) else { return false }
        return !(overridesDict()[k]?.isEmpty ?? true)
    }

    func effectiveNewNoteFolder(for vault: URL?) -> String {
        (vaultOverride(for: vault, key: Keys.newNoteFolder) as? String) ?? newNoteFolder
    }

    func effectiveShowProperties(for vault: URL?) -> Bool {
        (vaultOverride(for: vault, key: Keys.showProperties) as? Bool) ?? showProperties
    }

    func effectiveConfirmBeforeDelete(for vault: URL?) -> Bool {
        (vaultOverride(for: vault, key: Keys.confirmBeforeDelete) as? Bool) ?? confirmBeforeDelete
    }

    func effectiveRemindersFile(for vault: URL?) -> String {
        (vaultOverride(for: vault, key: Keys.remindersFile) as? String) ?? remindersFile
    }

    func effectiveRemindersNewFolder(for vault: URL?) -> String {
        (vaultOverride(for: vault, key: Keys.remindersNewFolder) as? String) ?? remindersNewFolder
    }
}
