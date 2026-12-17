import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.model) private var model = ClaudeModelOption.opus.rawValue
    @AppStorage(SettingsKey.effort) private var effort = "medium"
    @AppStorage(SettingsKey.language) private var language = SummaryLanguage.original.rawValue
    @AppStorage(SettingsKey.autoCopy) private var autoCopy = true
    @AppStorage(SettingsKey.ytDlpPath) private var ytDlpPath = ""

    @State private var apiKeyInput = ""
    @State private var keyStatus = ""

    var body: some View {
        Form {
            Section("Claude API") {
                SecureField("API-Schlüssel", text: $apiKeyInput, prompt: Text("sk-ant-…"))
                HStack {
                    Button("Im Schlüsselbund speichern") {
                        let key = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !key.isEmpty else { return }
                        keyStatus = KeychainStore.save(key) ? "Gespeichert." : "Speichern fehlgeschlagen."
                        apiKeyInput = ""
                    }
                    Button("Entfernen") {
                        KeychainStore.delete()
                        keyStatus = "Entfernt."
                    }
                    Spacer()
                    Text(keyStatus).foregroundStyle(.secondary)
                }
                Link("API-Schlüssel in der Claude Console erstellen",
                     destination: URL(string: "https://platform.claude.com/settings/keys")!)
                    .font(.callout)

                Picker("Modell", selection: $model) {
                    ForEach(ClaudeModelOption.allCases) { option in
                        Text(option.label).tag(option.rawValue)
                    }
                }
                Picker("Gründlichkeit", selection: $effort) {
                    Text("Niedrig (schnell)").tag("low")
                    Text("Mittel").tag("medium")
                    Text("Hoch (gründlich)").tag("high")
                }
            }

            Section("Zusammenfassung") {
                Picker("Sprache", selection: $language) {
                    ForEach(SummaryLanguage.allCases) { lang in
                        Text(lang.label).tag(lang.rawValue)
                    }
                }
            }

            Section("Transkript") {
                Toggle("Geholtes Transkript automatisch in die Zwischenablage kopieren", isOn: $autoCopy)
                TextField("Pfad zu yt-dlp (optional)", text: $ytDlpPath, prompt: Text("/opt/homebrew/bin/yt-dlp"))
                if let found = TranscriptService(customPath: ytDlpPath).locateYtDlp() {
                    Text("yt-dlp gefunden: \(found)").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("yt-dlp nicht gefunden. Installation: brew install yt-dlp")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560)
        .onAppear {
            keyStatus = KeychainStore.load() == nil ? "Kein Schlüssel gespeichert." : "Schlüssel ist gespeichert."
        }
    }
}
