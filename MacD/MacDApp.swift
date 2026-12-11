//
//  MacDApp.swift
//  MacD
//

import AppKit
import Carbon.HIToolbox
import SwiftUI

@main
struct MacDApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var updaterController = UpdaterController()

    var body: some Scene {
        WindowGroup("MacD", id: "main") {
            ContentView()
        }
        .defaultSize(width: 1100, height: 700)

        WindowGroup("Reminders", id: "reminders") {
            RemindersWindowView()
        }
        .defaultSize(width: 360, height: 520)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates...") {
                    updaterController.checkForUpdates()
                }
                .disabled(!updaterController.canCheckForUpdates)
            }
            CommandMenu("MacD") {
                Button("Command Palette") {
                    NotificationCenter.default.post(name: .toggleCommandPalette, object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)
                Button("Show Reminders") {
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    // open via environment not available here; post notification
                    NotificationCenter.default.post(name: .showReminders, object: nil)
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
                Button("New Quick Note") {
                    Task { @MainActor in quickAddNote() }
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }
        }

        Settings {
            SettingsView()
        }

        MenuBarExtra {
            MenuBarMenu()
        } label: {
            MenuBarLabel()
        }
    }
}

private struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Show MacD") {
            showMainWindow(openWindow: openWindow)
        }
        Button("Show Reminders") {
            NSApplication.shared.activate(ignoringOtherApps: true)
            openWindow(id: "reminders")
        }
        Button("New Quick Note") {
            Task { @MainActor in quickAddNote() }
            showMainWindow(openWindow: openWindow)
        }
        .keyboardShortcut("n", modifiers: [.command, .shift])
        Divider()
        Button("Quit MacD") {
            NSApplication.shared.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}

@MainActor
private func showMainWindow(openWindow: OpenWindowAction) {
    NSApplication.shared.activate(ignoringOtherApps: true)
    let hasVisibleMain = NSApp.windows.contains { window in
        window.isVisible && !window.isMiniaturized && !(window is NSPanel)
    }
    if !hasVisibleMain {
        openWindow(id: "main")
    }
    // Unminiaturize any existing main windows.
    for window in NSApp.windows where !(window is NSPanel) {
        if window.isMiniaturized { window.deminiaturize(nil) }
        window.makeKeyAndOrderFront(nil)
    }
}

struct MenuBarLabel: View {
    @StateObject private var store = VaultStore.shared
    @State private var dueCount: Int = 0
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: "note.text")
            if dueCount > 0 {
                Text("\(min(dueCount, 9))")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(2)
                    .background(.red, in: Circle())
                    .offset(x: 6, y: -6)
            }
        }
        .onAppear { refresh() }
        .onChange(of: store.notes) { _, _ in refresh() }
    }
    private func refresh() {
        let reminders = store.loadReminders()
        dueCount = reminders.filter { $0.isDue }.count
    }
}

@MainActor
private func quickAddNote() {
    let store = VaultStore.shared
    if store.vaultURL == nil {
        store.openVault()
    }
    let folder = store.selectedFolder ?? AppSettings.shared.effectiveNewNoteFolder(for: store.vaultURL)
    store.createNote(inFolder: folder)
    NSApplication.shared.activate(ignoringOtherApps: true)
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var globalMonitor: Any?
    private var localMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installQuickNoteHotkey()
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
    }

    private func installQuickNoteHotkey() {
        // Global quick-capture: Ctrl+Option+Cmd+N (requires accessibility/input monitoring when app not focused).
        let handler: (NSEvent) -> Void = { event in
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if mods.contains([.command, .option, .control]),
               event.keyCode == UInt16(kVK_ANSI_N) {
                Task { @MainActor in
                    quickAddNote()
                }
            }
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: handler)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if mods.contains([.command, .option, .control]),
               event.keyCode == UInt16(kVK_ANSI_N) {
                Task { @MainActor in quickAddNote() }
                return nil
            }
            return event
        }
    }
}
