import SwiftUI

struct WelcomeView: View {
    @ObservedObject var store: VaultStore

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "note.text")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
            Text("MacD")
                .font(.largeTitle.bold())
            Text("A native markdown notes app for your Obsidian vaults.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            Button("Open Vault…") { store.openVault() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            Text("Choose the folder containing your .md files.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
    }
}
