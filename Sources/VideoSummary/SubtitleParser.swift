import Foundation

/// Liest WebVTT- und SRT-Untertitel und erzeugt ein lesbares Transkript mit Zeitmarken.
enum SubtitleParser {
    static func parse(_ raw: String) -> [TranscriptSegment] {
        let text = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var segments: [TranscriptSegment] = []
        var recent: [String] = []   // letzte Zeilen, gegen die "rollenden" Wiederholungen von YouTube

        for block in text.components(separatedBy: "\n\n") {
            let lines = block.components(separatedBy: "\n")
            guard let timingIndex = lines.firstIndex(where: { $0.contains("-->") }) else { continue }
            let startText = lines[timingIndex].components(separatedBy: "-->")[0]
                .trimmingCharacters(in: .whitespaces)
            guard let start = parseTime(startText) else { continue }

            for rawLine in lines[(timingIndex + 1)...] {
                let line = clean(rawLine)
                if line.isEmpty || recent.contains(line) { continue }
                segments.append(TranscriptSegment(start: start, text: line))
                recent.append(line)
                if recent.count > 3 { recent.removeFirst() }
            }
        }
        return segments
    }

    /// Fasst Segmente zu Absätzen von etwa `interval` Sekunden zusammen, je mit Zeitmarke.
    static func format(_ segments: [TranscriptSegment], interval: Double = 30) -> String {
        var paragraphs: [String] = []
        var currentStart: Double?
        var currentText: [String] = []

        func flush() {
            if let start = currentStart, !currentText.isEmpty {
                paragraphs.append("[\(TimeFormat.string(Int(start)))] " + currentText.joined(separator: " "))
            }
            currentText = []
            currentStart = nil
        }

        for seg in segments {
            if let start = currentStart, seg.start - start >= interval {
                flush()
            }
            if currentStart == nil { currentStart = seg.start }
            currentText.append(seg.text)
        }
        flush()
        return paragraphs.joined(separator: "\n\n")
    }

    static func parseTime(_ value: String) -> Double? {
        let normalized = value.replacingOccurrences(of: ",", with: ".")
        let parts = normalized.split(separator: ":").map(String.init)
        guard parts.count == 2 || parts.count == 3 else { return nil }
        var total = 0.0
        for part in parts {
            guard let number = Double(part) else { return nil }
            total = total * 60 + number
        }
        return total
    }

    private static let tagRegex = try! NSRegularExpression(pattern: "<[^>]*>")

    private static func clean(_ line: String) -> String {
        let range = NSRange(line.startIndex..., in: line)
        var s = tagRegex.stringByReplacingMatches(in: line, range: range, withTemplate: "")
        let entities = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&nbsp;": " ", "&quot;": "\"", "&#39;": "'", "&apos;": "'"]
        for (key, value) in entities {
            s = s.replacingOccurrences(of: key, with: value)
        }
        s = s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        // Reine Geräuschmarken wie [Musik] oder [Applaus] weglassen.
        if s.hasPrefix("["), s.hasSuffix("]"), !s.dropFirst().contains("[") {
            return ""
        }
        return s
    }
}
