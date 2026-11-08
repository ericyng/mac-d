//
//  MacDApp.swift
//  MacD
//

import AppKit
import SwiftUI

@main
struct MacDApp: App {
    var body: some Scene {
        WindowGroup("MacD") {
            ContentView()
        }
        .defaultSize(width: 1100, height: 700)
        .commands {
            CommandMenu("MacD") {
                Button("Command Palette") {
                    NotificationCenter.default.post(name: .toggleCommandPalette, object: nil)
                }
                .keyboardShortcut("k", modifiers: .command)
            }
        }

        MenuBarExtra("MacD", systemImage: "note.text") {
            Button("Show MacD") {
                NSApplication.shared.activate(ignoringOtherApps: true)
            }
            Button("New Quick Note") {
                quickAddNote()
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            Divider()
            Button("Quit MacD") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
    }

    private func quickAddNote() {
        let store = VaultStore.shared
        if store.vaultURL == nil {
            store.openVault()
        }
        store.createNote(inFolder: "")
        NSApplication.shared.activate(ignoringOtherApps: true)
    }
}
