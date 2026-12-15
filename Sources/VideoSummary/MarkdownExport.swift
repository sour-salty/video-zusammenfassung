import Foundation
import NaturalLanguage

enum MarkdownExport {
    static func markdown(for s: Summary, videoURL: String?) -> String {
        // Die Überschriften folgen der Sprache der Zusammenfassung (Deutsch oder Englisch).
        let en = isEnglish(s)
        var out: [String] = []
        out.append("# \(s.title)")
        if let videoURL, !videoURL.isEmpty {
            out.append("Video: <\(videoURL)>")
        }
        out.append(en ? "**Summary:** \(s.tldr)" : "**Kurzfassung:** \(s.tldr)")

        if !s.sections.isEmpty {
            out.append(en ? "## Contents" : "## Inhalt")
            for section in s.sections {
                var heading = "### \(section.heading)"
                if let stamp = stamp(section.startSeconds, videoURL) { heading += " (\(stamp))" }
                out.append(heading)
                out.append(section.points.map { "- \($0)" }.joined(separator: "\n"))
            }
        }

        if !s.sources.isEmpty {
            out.append(en ? "## Sources and mentions" : "## Quellen und Erwähnungen")
            let lines = s.sources.map { src -> String in
                let name = src.url.isEmpty ? "**\(src.name)**" : "[\(src.name)](\(src.url))"
                var line = "- \(name)"
                if !src.note.isEmpty { line += ": \(src.note)" }
                if let stamp = stamp(src.mentionedAtSeconds, videoURL) { line += en ? " (at \(stamp))" : " (bei \(stamp))" }
                return line
            }
            out.append(lines.joined(separator: "\n"))
        }

        if !s.takeaways.isEmpty {
            out.append(en ? "## Key takeaways" : "## Erkenntnisse")
            out.append(s.takeaways.map { "- \($0)" }.joined(separator: "\n"))
        }
        return out.joined(separator: "\n\n") + "\n"
    }

    static func isEnglish(_ s: Summary) -> Bool {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(([s.tldr] + s.takeaways).joined(separator: "\n"))
        return recognizer.dominantLanguage == .english
    }

    static func fileName(for s: Summary) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let base = s.title.components(separatedBy: invalid).joined(separator: "-")
        return String(base.prefix(80)) + ".md"
    }

    private static func stamp(_ seconds: Int, _ videoURL: String?) -> String? {
        guard seconds >= 0 else { return nil }
        let label = TimeFormat.string(seconds)
        if let url = VideoLinks.timestampURL(base: videoURL, seconds: seconds) {
            return "[\(label)](\(url.absoluteString))"
        }
        return label
    }
}
