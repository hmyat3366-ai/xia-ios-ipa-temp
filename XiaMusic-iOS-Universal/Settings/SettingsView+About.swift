import SwiftUI
import BitChordShared

// Genres and backup, advanced options, About, and the search rows of the
// pages that are screens of their own.
extension SettingsView {
    func buildYourDataRows(_ rows: inout SettingsRows) {
        rows.group(footer: "Genres are looked up by sending artist names to Last.fm.")
        rows.row("Show Genres", "work out genres", "last.fm", "chart") {
            Toggle("Show Genres", isOn: $replayGenres)
        }

        rows.group()
        rows.row("Backup & Restore", "export", "import", "json", "history", "snapshot", "icloud", "google drive") {
            SettingsLink("Backup & Restore") { BackupSettingsView() }
        }
    }

    func buildAdvancedRows(_ rows: inout SettingsRows) {
        rows.group()
        rows.row("Keep Place When Switching Versions", "smart version alignment", "waveform", "sync", "source") {
            SettingsToggle(
                "Keep Place When Switching Versions",
                detail: "Lines up the two recordings, even if one has an intro",
                isOn: $smartAlign
            )
        }

        rows.group()
        rows.row("Diagnostic Reports", "debug", "log", "problem", "bug") {
            SettingsLink("Diagnostic Reports") { DiagnosticReportsView() }
        }
    }

    /// A row that leaves the app, marked the way the system marks one.
    private func webRow(_ title: LocalizedStringKey, _ address: String) -> some View {
        Link(destination: URL(string: address)!) {
            CompatLabeledContent {
                Image(systemName: "arrow.up.right")
                    .imageScale(.small)
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            } label: {
                Text(title).foregroundStyle(Color.primary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    func buildAboutRows(_ rows: inout SettingsRows) {
        rows.group()
        rows.row("Software Update", "version", "newer", "release", "build", "ipa", "dmg", "sparkle", "nightly") {
            SettingsLink("Software Update", value: update.currentIdentity.version) { UpdatesSettingsPage() }
        }

        rows.group()
        rows.row("GitHub", "source code", "website") {
            webRow("GitHub", "https://github.com/hmyat3366-ai/Xia-Music-Releases")
        }
        rows.row("Developer", "contact", "author") {
            webRow("Developer", "https://github.com/hmyat3366-ai")
        }
        rows.row("Website", "home", "site") {
            webRow("Website", "https://xiamusic.cv/")
        }

        rows.group()
        rows.row("Acknowledgements", "open source", "licenses", "third party") {
            SettingsLink("Acknowledgements") { LicenseAcknowledgementsView() }
        }
    }

    // MARK: - Search rows for pages that are screens of their own

    func buildAccountRows(_ rows: inout SettingsRows) {
        rows.row("Accounts", "sign in", "sign out", "login", "google", "youtube music", "profile", "channel",
                 "discord", "rich presence", "scrobbling", "last.fm", "lastfm", "listenbrainz", "resonance",
                 "integrations", "primary artist") {
            SettingsLink("Accounts") {
                AccountIntegrationsView(loginPresented: $loginPresented, discordPresented: $discordPresented)
            }
        }
    }

    func buildListenTogetherRows(_ rows: inout SettingsRows) {
        rows.row("Listen Together", "party", "jam", "invite", "party code", "in sync", "friends") {
            SettingsLink("Listen Together") { ListenTogetherView() }
        }
    }

    func buildSourcesRows(_ rows: inout SettingsRows) {
        rows.row("Sources", "addon", "server", "priority", "webdav", "smb", "nas", "proxy", "jiosaavn",
                 "track length") {
            SettingsLink("Sources") { SourcesView() }
        }
    }

    var loginSheet: some View {
        CompatNavigationStack {
            YtMusicLoginView(
                onCaptured: { session, done in
                    auth.accept(session) { accepted in
                        if accepted { loginPresented = false }
                        done(accepted)
                    }
                },
                onDismiss: { loginPresented = false }
            )
        }
        #if os(macOS)
        .frame(minWidth: 720, minHeight: 640)
        #endif
    }
}
