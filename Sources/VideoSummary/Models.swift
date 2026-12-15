import Foundation

struct VideoChapter {
    var title: String
    var startSeconds: Int
}

struct VideoInfo {
    var id: String?
    var title: String?
    var channel: String?
    var webpageURL: String?
    var extractor: String?
    var description: String?
    var durationSeconds: Int?
    var chapters: [VideoChapter] = []
    var subtitleLanguage: String?
    var subtitleIsAutomatic = false
}

struct TranscriptSegment {
    var start: Double
    var text: String
}

/// Struktur der Zusammenfassung. Sie entspricht dem JSON-Schema in ClaudeService.
struct Summary: Codable {
    var title: String
    var tldr: String
    var sections: [Section]
    var sources: [Source]
    var takeaways: [String]

    struct Section: Codable {
        var heading: String
        var startSeconds: Int
        var points: [String]
    }

    struct Source: Codable {
        var name: String
        var url: String
        var note: String
        var mentionedAtSeconds: Int
    }
}

enum SettingsKey {
    static let model = "model"
    static let effort = "effort"
    static let language = "summaryLanguage"
    static let autoCopy = "autoCopyTranscript"
    static let ytDlpPath = "ytDlpPath"
}

enum SummaryLanguage: String, CaseIterable, Identifiable {
    case german = "de"
    case english = "en"
    case original = "original"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .german: return "Deutsch"
        case .english: return "Englisch"
        case .original: return "Originalsprache (Deutsch oder Englisch, sonst Englisch)"
        }
    }

    var promptInstruction: String {
        switch self {
        case .german: return "Schreibe auf Deutsch in Schweizer Rechtschreibung (immer «ss» statt «ß»)."
        case .english: return "Write in English."
        case .original: return "Ist das Transkript überwiegend auf Deutsch, schreibe auf Deutsch in Schweizer Rechtschreibung (immer «ss» statt «ß»). Ist es auf Englisch, schreibe auf Englisch. Ist es in einer anderen Sprache, schreibe auf Englisch."
        }
    }
}

enum ClaudeModelOption: String, CaseIterable, Identifiable {
    case opus = "claude-opus-5-5"
    case sonnet = "claude-sonnet-5-5"
    case haiku = "claude-haiku-5-5"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .opus: return "Claude Opus 5.5 (beste Qualität)"
        case .sonnet: return "Claude Sonnet 5.5 (schneller, günstiger)"
        case .haiku: return "Claude Haiku 5.5 (am günstigsten)"
        }
    }

    /// Modelle, für welche die serverseitige Ausweichlösung bei Ablehnungen verfügbar ist.
    var supportsServerFallback: Bool {
        self == .opus || self == .sonnet
    }
}

enum TimeFormat {
    static func string(_ seconds: Int) -> String {
        let s = max(0, seconds)
        let h = s / 3600
        let m = (s % 3600) / 60
        let sec = s % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, sec)
        }
        return String(format: "%d:%02d", m, sec)
    }
}
