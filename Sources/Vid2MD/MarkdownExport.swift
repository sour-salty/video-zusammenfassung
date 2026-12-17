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

    /// HTML-Fassung für die Zwischenablage. Programme mit formatiertem Text (Notizen, Mail,
    /// Word, Pages) übernehmen so Überschriften, Listen und Links. Programme für reinen Text
    /// erhalten weiterhin das Markdown.
    static func html(for s: Summary, videoURL: String?) -> String {
        let en = isEnglish(s)
        func esc(_ t: String) -> String {
            t.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
        }
        func link(_ label: String, _ url: String) -> String {
            "<a href=\"\(esc(url))\">\(esc(label))</a>"
        }
        func stampHTML(_ seconds: Int) -> String? {
            guard seconds >= 0 else { return nil }
            let label = TimeFormat.string(seconds)
            if let url = VideoLinks.timestampURL(base: videoURL, seconds: seconds) {
                return link(label, url.absoluteString)
            }
            return esc(label)
        }

        var h: [String] = ["<html><head><meta charset=\"utf-8\"></head><body>"]
        h.append("<h1>\(esc(s.title))</h1>")
        if let videoURL, !videoURL.isEmpty {
            h.append("<p>Video: \(link(videoURL, videoURL))</p>")
        }
        h.append("<p><b>\(en ? "Summary" : "Kurzfassung"):</b> \(esc(s.tldr))</p>")

        if !s.sections.isEmpty {
            h.append("<h2>\(en ? "Contents" : "Inhalt")</h2>")
            for section in s.sections {
                var heading = esc(section.heading)
                if let stamp = stampHTML(section.startSeconds) { heading += " (\(stamp))" }
                h.append("<h3>\(heading)</h3>")
                h.append("<ul>" + section.points.map { "<li>\(esc($0))</li>" }.joined() + "</ul>")
            }
        }
        if !s.sources.isEmpty {
            h.append("<h2>\(en ? "Sources and mentions" : "Quellen und Erwähnungen")</h2>")
            let items = s.sources.map { src -> String in
                var line = src.url.isEmpty ? "<b>\(esc(src.name))</b>" : link(src.name, src.url)
                if !src.note.isEmpty { line += ": \(esc(src.note))" }
                if let stamp = stampHTML(src.mentionedAtSeconds) { line += en ? " (at \(stamp))" : " (bei \(stamp))" }
                return "<li>\(line)</li>"
            }
            h.append("<ul>" + items.joined() + "</ul>")
        }
        if !s.takeaways.isEmpty {
            h.append("<h2>\(en ? "Key takeaways" : "Erkenntnisse")</h2>")
            h.append("<ul>" + s.takeaways.map { "<li>\(esc($0))</li>" }.joined() + "</ul>")
        }
        h.append("</body></html>")
        return h.joined(separator: "\n")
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
