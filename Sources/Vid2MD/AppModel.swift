import Foundation
import AppKit
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    enum Mode: String, CaseIterable, Identifiable {
        case link = "Video-Link"
        case paste = "Transkript einfügen"
        var id: String { rawValue }
    }

    @Published var mode: Mode = .link
    @Published var videoURL = ""
    @Published var transcript = ""
    /// Optionaler Fokus oder Auftrag für die Zusammenfassung.
    @Published var focusPrompt = ""
    @Published var videoInfo: VideoInfo?
    @Published var summary: Summary?
    @Published var isFetching = false
    @Published var isSummarizing = false
    @Published var status: String?
    @Published var errorMessage: String?

    var isBusy: Bool { isFetching || isSummarizing }

    /// Basis-URL für Zeitstempel-Links.
    var linkBase: String? {
        if mode == .link, let url = videoInfo?.webpageURL { return url }
        let trimmed = videoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private var defaults: UserDefaults { .standard }

    func fetchTranscript() async {
        let url = videoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard VideoLinks.isLikelyVideoURL(url) else {
            errorMessage = "Bitte einen gültigen Video-Link (http oder https) eingeben."
            return
        }
        isFetching = true
        status = "Transkript wird geholt …"
        summary = nil
        defer { isFetching = false }

        do {
            let service = TranscriptService(customPath: defaults.string(forKey: SettingsKey.ytDlpPath) ?? "")
            let result = try await service.fetch(url: url)
            videoInfo = result.info
            transcript = result.text
            var info = "Transkript geladen"
            if let lang = result.info.subtitleLanguage {
                info += " (\(lang), \(result.info.subtitleIsAutomatic ? "automatische Untertitel" : "Untertitel des Anbieters"))"
            }
            if defaults.object(forKey: SettingsKey.autoCopy) as? Bool ?? true {
                copyToPasteboard(result.text)
                info += ", in die Zwischenablage kopiert"
            }
            status = info + "."
        } catch {
            status = nil
            errorMessage = error.localizedDescription
        }
    }

    func summarize() async {
        if mode == .link && transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            await fetchTranscript()
        }
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            if errorMessage == nil { errorMessage = "Es ist kein Transkript vorhanden." }
            return
        }
        guard let key = KeychainStore.apiKey() else {
            errorMessage = ClaudeError.missingAPIKey.errorDescription
            return
        }

        let model = ClaudeModelOption(rawValue: defaults.string(forKey: SettingsKey.model) ?? "") ?? .opus
        let effort = defaults.string(forKey: SettingsKey.effort) ?? "medium"
        let language = SummaryLanguage(rawValue: defaults.string(forKey: SettingsKey.language) ?? "") ?? .original

        isSummarizing = true
        status = "Zusammenfassung wird erstellt …"
        defer { isSummarizing = false }

        do {
            let service = ClaudeService(apiKey: key, model: model, effort: effort, language: language)
            let info = mode == .link ? videoInfo : nil
            summary = try await service.summarize(transcript: text, info: info, videoURL: linkBase,
                                                    focus: focusPrompt.trimmingCharacters(in: .whitespacesAndNewlines))
            status = "Zusammenfassung erstellt."
        } catch {
            status = nil
            errorMessage = error.localizedDescription
        }
    }

    func clear() {
        transcript = ""
        videoInfo = nil
        summary = nil
        status = nil
    }

    func copyTranscript() {
        copyToPasteboard(transcript)
        status = "Transkript kopiert."
    }

    var summaryMarkdown: String {
        guard let summary else { return "" }
        return MarkdownExport.markdown(for: summary, videoURL: linkBase)
    }

    func copySummaryMarkdown() {
        guard let summary else { return }
        let markdown = MarkdownExport.markdown(for: summary, videoURL: linkBase)
        let html = MarkdownExport.html(for: summary, videoURL: linkBase)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(markdown, forType: .string)
        if let htmlData = html.data(using: .utf8) {
            pb.setData(htmlData, forType: .html)
            if let attributed = NSAttributedString(html: htmlData, documentAttributes: nil),
               let rtf = attributed.rtf(from: NSRange(location: 0, length: attributed.length),
                                        documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]) {
                pb.setData(rtf, forType: .rtf)
            }
        }
        status = "Zusammenfassung kopiert (Markdown und formatierter Text)."
    }

    func saveSummaryMarkdown() {
        guard let summary else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = MarkdownExport.fileName(for: summary)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try MarkdownExport.markdown(for: summary, videoURL: linkBase).write(to: url, atomically: true, encoding: .utf8)
            status = "Gespeichert: \(url.lastPathComponent)"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func copyToPasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }
}
