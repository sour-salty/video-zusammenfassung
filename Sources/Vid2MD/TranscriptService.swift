import Foundation
import NaturalLanguage

enum TranscriptError: LocalizedError {
    case ytDlpNotFound
    case processFailed(String)
    case metadataUnreadable
    case noSubtitles
    case subtitleFileMissing
    case emptyTranscript

    var errorDescription: String? {
        switch self {
        case .ytDlpNotFound:
            return "yt-dlp wurde nicht gefunden. Installation im Terminal: brew install yt-dlp. Ein abweichender Pfad lässt sich in den Einstellungen angeben."
        case .processFailed(let message):
            return "yt-dlp meldet einen Fehler:\n\(message)"
        case .metadataUnreadable:
            return "Die Video-Informationen konnten nicht gelesen werden."
        case .noSubtitles:
            return "Für dieses Video sind keine Untertitel verfügbar. Ohne Untertitel kann diese Version kein Transkript erstellen. Fügen Sie ein Transkript manuell ein."
        case .subtitleFileMissing:
            return "yt-dlp hat keine lesbare Untertiteldatei (VTT oder SRT) geliefert."
        case .emptyTranscript:
            return "Die Untertiteldatei enthält keinen Text."
        }
    }
}

struct FetchedTranscript {
    var info: VideoInfo
    var text: String
}

/// Holt Metadaten und Untertitel über das Kommandozeilenwerkzeug yt-dlp.
/// yt-dlp unterstützt YouTube, Vimeo, Dailymotion, TED, SRF und viele weitere Plattformen.
struct TranscriptService {
    var customPath: String

    func locateYtDlp() -> String? {
        var candidates: [String] = []
        let custom = customPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty {
            candidates.append((custom as NSString).expandingTildeInPath)
        }
        candidates += [
            "/opt/homebrew/bin/yt-dlp",
            "/usr/local/bin/yt-dlp",
            NSHomeDirectory() + "/.local/bin/yt-dlp",
            "/opt/local/bin/yt-dlp",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func fetch(url: String) async throws -> FetchedTranscript {
        guard let tool = locateYtDlp() else { throw TranscriptError.ytDlpNotFound }

        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("Vid2MD-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        // Schritt 1: Metadaten inklusive Liste der verfügbaren Untertitel.
        try await run(tool, [
            "--skip-download", "--no-playlist", "--no-warnings",
            "--write-info-json",
            "-o", dir.path + "/video.%(ext)s",
            url,
        ], in: dir)

        let infoURL = dir.appendingPathComponent("video.info.json")
        guard let data = try? Data(contentsOf: infoURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TranscriptError.metadataUnreadable
        }
        var info = Self.parseInfo(json)

        guard let choice = Self.chooseSubtitle(json) else { throw TranscriptError.noSubtitles }
        info.subtitleLanguage = choice.language
        info.subtitleIsAutomatic = choice.automatic

        // Schritt 2: nur die gewählte Untertitelspur laden. --load-info-json vermeidet eine zweite Analyse.
        try await run(tool, [
            "--load-info-json", infoURL.path,
            "--skip-download", "--no-warnings",
            choice.automatic ? "--write-auto-subs" : "--write-subs",
            "--sub-langs", choice.language,
            "--sub-format", "vtt/srt/best",
            "-o", dir.path + "/sub.%(ext)s",
        ], in: dir)

        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        guard let subFile = files.first(where: {
            $0.lastPathComponent.hasPrefix("sub.") && ["vtt", "srt"].contains($0.pathExtension.lowercased())
        }) else {
            throw TranscriptError.subtitleFileMissing
        }

        let raw = (try? String(contentsOf: subFile, encoding: .utf8)) ?? ""
        let segments = SubtitleParser.parse(raw)
        guard !segments.isEmpty else { throw TranscriptError.emptyTranscript }
        return FetchedTranscript(info: info, text: SubtitleParser.format(segments))
    }

    // MARK: - Hilfsfunktionen

    static func parseInfo(_ json: [String: Any]) -> VideoInfo {
        var info = VideoInfo()
        info.id = json["id"] as? String
        info.title = json["title"] as? String
        info.channel = (json["channel"] as? String) ?? (json["uploader"] as? String)
        info.webpageURL = json["webpage_url"] as? String
        info.extractor = json["extractor_key"] as? String
        info.description = json["description"] as? String
        if let d = json["duration"] as? Double {
            info.durationSeconds = Int(d)
        } else if let d = json["duration"] as? Int {
            info.durationSeconds = d
        }
        if let chapters = json["chapters"] as? [[String: Any]] {
            info.chapters = chapters.compactMap { ch in
                guard let title = ch["title"] as? String else { return nil }
                let start = (ch["start_time"] as? Double).map { Int($0) } ?? (ch["start_time"] as? Int) ?? 0
                return VideoChapter(title: title, startSeconds: start)
            }
        }
        return info
    }

    static func guessLanguage(_ json: [String: Any]) -> String? {
        let text = [json["title"] as? String, json["description"] as? String]
            .compactMap { $0 }
            .joined(separator: "\n")
        guard !text.isEmpty else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        guard let (lang, confidence) = recognizer.languageHypotheses(withMaximum: 1).first,
              confidence >= 0.5 else { return nil }
        return lang.rawValue
    }

    /// Sprache der Original-Audiospur (YouTube: format_note enthält "original").
    static func originalAudioLanguage(_ json: [String: Any]) -> String? {
        let formats = json["formats"] as? [[String: Any]] ?? []
        let original = formats.first { f in
            guard let lang = f["language"] as? String, !lang.isEmpty,
                  let note = f["format_note"] as? String else { return false }
            return (f["acodec"] as? String) != "none" && note.localizedCaseInsensitiveContains("original")
        }
        return original?["language"] as? String
    }

    /// Wählt die Untertitelspur. Regel: Ist das Video auf Deutsch oder Englisch, gilt die
    /// Originalsprache. Sonst wird eine englische Spur bevorzugt (bei YouTube eine automatische
    /// Übersetzung), danach eine deutsche. Erst wenn beides fehlt, gilt die Originalsprache.
    /// Manuelle Untertitel gehen automatischen vor. Spuren von synchronisierten Tonspuren
    /// (z. B. "ar-orig" bei einer arabischen Synchronfassung) gelten nicht als Original.
    static func chooseSubtitle(_ json: [String: Any]) -> (language: String, automatic: Bool)? {
        let manual = ((json["subtitles"] as? [String: Any])?.keys.map { $0 } ?? [])
            .filter { $0 != "live_chat" }
            .sorted()
        let auto = ((json["automatic_captions"] as? [String: Any])?.keys.map { $0 } ?? []).sorted()
        // Bei Videos mit Synchronfassungen übernimmt yt-dlp "language" vom gewählten Format,
        // das oft eine Synchronspur ist. Zuverlässig ist die Audiospur mit "original" in
        // format_note. Fehlt sie, gilt "language", sonst schätzt NaturalLanguage die Sprache
        // aus Titel und Beschreibung.
        let videoLang = (originalAudioLanguage(json) ?? (json["language"] as? String) ?? guessLanguage(json))
            .map { String($0.lowercased().prefix(2)) }

        func base(_ code: String) -> String {
            String(code.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first ?? "")
        }
        func manualTrack(_ lang: String) -> String? {
            manual.first { $0.lowercased() == lang } ?? manual.first { base($0) == lang }
        }
        func pick(_ lang: String) -> (language: String, automatic: Bool)? {
            if let m = manualTrack(lang) { return (m, false) }
            if auto.contains("\(lang)-orig") { return ("\(lang)-orig", true) }
            if auto.contains(lang) { return (lang, true) }
            return nil
        }

        var order: [String] = []
        if let lang = videoLang, ["de", "en"].contains(lang) { order.append(lang) }
        order += ["en", "de"]
        for lang in order {
            if let choice = pick(lang) { return choice }
        }
        if let lang = videoLang, let choice = pick(lang) { return choice }
        if let m = manual.first { return (m, false) }
        if let orig = auto.first(where: { $0.hasSuffix("-orig") }) { return (orig, true) }
        if let a = auto.first { return (a, true) }
        return nil
    }

    private func run(_ tool: String, _ arguments: [String], in dir: URL) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: tool)
            process.arguments = arguments
            process.currentDirectoryURL = dir

            // Apps vom Finder erhalten einen minimalen PATH. yt-dlp braucht aber Python und
            // für YouTube eine JavaScript-Laufzeit (deno), die meist über Homebrew installiert sind.
            var env = ProcessInfo.processInfo.environment
            let extra = "/opt/homebrew/bin:/usr/local/bin:\(NSHomeDirectory())/.local/bin:\(NSHomeDirectory())/.deno/bin:/usr/bin:/bin"
            env["PATH"] = extra + ":" + (env["PATH"] ?? "")
            process.environment = env

            let errURL = dir.appendingPathComponent("stderr-\(UUID().uuidString).log")
            FileManager.default.createFile(atPath: errURL.path, contents: nil)
            let errHandle = try? FileHandle(forWritingTo: errURL)
            process.standardError = errHandle ?? FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice

            process.terminationHandler = { proc in
                try? errHandle?.close()
                if proc.terminationStatus == 0 {
                    cont.resume()
                } else {
                    let log = (try? String(contentsOf: errURL, encoding: .utf8)) ?? ""
                    let tail = log.split(separator: "\n").suffix(4).joined(separator: "\n")
                    cont.resume(throwing: TranscriptError.processFailed(tail.isEmpty ? "Exit-Code \(proc.terminationStatus)" : tail))
                }
            }

            do {
                try process.run()
            } catch {
                try? errHandle?.close()
                cont.resume(throwing: error)
            }
        }
    }
}
