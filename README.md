# Vid2MD (Version 0.2)

Native macOS-App (SwiftUI). Sie holt das Transkript eines Videos über einen Link oder übernimmt ein eingefügtes Transkript. Danach erstellt sie mit der Claude API eine kompakte Zusammenfassung mit Zeitstempel-Links und genannten Quellen.

## Funktionen

- Video-Link eingeben (YouTube, Vimeo, Dailymotion, TED, SRF und weitere von yt-dlp unterstützte Plattformen)
- Transkript automatisch holen, im Editor anzeigen und in die Zwischenablage kopieren (abschaltbar)
- Alternativ: Transkript als Text einfügen, optional mit Video-Link für Zeitstempel-Links
- Zusammenfassung mit Kurzfassung, Abschnitten, Quellen und Erkenntnissen
- Zeitstempel öffnen das Video an der passenden Stelle (YouTube, Vimeo, Dailymotion)
- Quellen-Links nur, wenn die URL im Transkript oder in der Videobeschreibung steht; sonst ein Link zur Websuche
- Optionales Feld «Fokus oder Auftrag»: gibt der Zusammenfassung ein Thema, eine Zielgruppe oder eine Fragestellung vor
- Sprache der Zusammenfassung im Hauptfenster wählbar: Automatisch (Deutsch oder Englisch wie im Video, sonst Englisch), Deutsch oder Englisch
- Export als Markdown: «Kopieren» legt Markdown und formatierten Text (HTML, RTF) in die Zwischenablage, «Als .md speichern» schreibt eine Datei. Die Ansicht «Markdown» zeigt den exportierten Text
- API-Schlüssel im macOS-Schlüsselbund

## Voraussetzungen

1. macOS 14 (Sonoma) oder neuer
2. Xcode oder Command Line Tools: `xcode-select --install`
3. yt-dlp und deno (JavaScript-Laufzeit, die yt-dlp für YouTube braucht). Die App sucht beide in `/opt/homebrew/bin`, `/usr/local/bin` und `~/.local/bin`
   - Mit Homebrew: `brew install yt-dlp deno`
   - Ohne Homebrew: `yt-dlp_macos` aus den [yt-dlp-Releases](https://github.com/yt-dlp/yt-dlp/releases) als `~/.local/bin/yt-dlp` und `deno-aarch64-apple-darwin.zip` aus den [deno-Releases](https://github.com/denoland/deno/releases) nach `~/.local/bin` entpacken. Updates: `~/.local/bin/yt-dlp -U`
4. Ein API-Schlüssel der Claude Console (https://platform.claude.com/settings/keys). Die API wird nach Verbrauch abgerechnet und ist getrennt von einem Claude-Abo.

## App-Icon

Das Icon liegt als `Resources/Vid2MD.png` (quadratisch, idealerweise 1024 x 1024 Pixel). `build-app.sh` erzeugt daraus `AppIcon.icns`.

## Erstellen und starten

```bash
cd video-zusammenfassung
./build-app.sh
open build/Vid2MD.app
```

Optional installieren: `cp -R build/Vid2MD.app /Applications/`

Beim ersten Start: Einstellungen öffnen (Cmd+Komma) und den API-Schlüssel speichern.

## Aufbau

| Datei | Aufgabe |
|---|---|
| `Vid2MDApp.swift` | App-Einstieg, Fenster und Einstellungen |
| `ContentView.swift` | Oberfläche: Eingabe links, Zusammenfassung rechts |
| `AppModel.swift` | Ablauf: Transkript holen, zusammenfassen, kopieren, speichern |
| `TranscriptService.swift` | Aufruf von yt-dlp, Wahl der Untertitelspur |
| `SubtitleParser.swift` | VTT/SRT lesen, Duplikate entfernen, Absätze mit Zeitmarken |
| `ClaudeService.swift` | Claude Messages API mit strukturierter JSON-Ausgabe |
| `VideoLinks.swift` | Zeitstempel-Links pro Plattform |
| `MarkdownExport.swift` | Markdown-Export |
| `KeychainStore.swift` | API-Schlüssel im Schlüsselbund |

## Technische Details

- Sprache der Zusammenfassung: standardmässig Originalsprache, wenn Deutsch oder Englisch, sonst Englisch
- Modell: Claude Opus 5.5 (`claude-opus-5-5`), alternativ Sonnet 5.5 oder Haiku 5.5 in den Einstellungen
- Adaptive Thinking, Gründlichkeit (effort) einstellbar, Standard «Mittel»
- Strukturierte Ausgabe über `output_config.format` (JSON-Schema), dadurch zuverlässig auswertbar
- Serverseitige Ausweichlösung bei Ablehnungen durch Sicherheitsfilter (`fallbacks: "default"`, Beta) für Opus und Sonnet
- Kein offizielles Swift-SDK: direkter HTTPS-Aufruf mit URLSession

## Bekannte Grenzen

- Ohne Untertitel kein Transkript. Videos ohne Untertitel (bei YouTube selten, bei anderen Plattformen häufig) brauchen eine Spracherkennung. Möglicher Ausbau: lokale Transkription mit Whisper.
- yt-dlp hängt von den Plattformen ab. YouTube ändert seine Schnittstellen oft; dann hilft ein Update von yt-dlp.
- Automatische Untertitel enthalten Fehler bei Namen und Fachbegriffen. Die Zusammenfassung markiert unsichere Namen mit «(unsicher)».
- Die App ist nur ad hoc signiert. Nach jedem Neubau fragt macOS eventuell erneut nach dem Zugriff auf den Schlüsselbund.
- Die App ist nicht in einer Sandbox, weil sie yt-dlp als externes Programm startet. Für den Mac App Store wäre ein anderer Ansatz nötig.
- Mit nur den Command Line Tools (ohne Xcode) fehlt in neueren macOS-SDKs das SwiftUI-Makro-Plugin. `build-app.sh` weicht dann auf ein älteres installiertes SDK aus. Fehlt ein solches, ist Xcode nötig.
