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
    }

    private let defaults: UserDefaults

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
    }
}
