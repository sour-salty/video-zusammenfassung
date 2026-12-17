import SwiftUI

struct ContentView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        HSplitView {
            InputPane()
                .frame(minWidth: 400, idealWidth: 520)
            SummaryPane()
                .frame(minWidth: 440, idealWidth: 680)
        }
        .environmentObject(model)
        .frame(minWidth: 900, minHeight: 600)
        .alert("Fehler", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

// MARK: - Eingabe

struct InputPane: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(SettingsKey.language) private var language = SummaryLanguage.original.rawValue

    private var transcriptIsEmpty: Bool {
        model.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Quelle", selection: $model.mode) {
                    ForEach(AppModel.Mode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                SettingsLink {
                    Text("Einstellungen")
                }
            }

            HStack {
                TextField(model.mode == .link
                          ? "Link zu YouTube, Vimeo, SRF, TED …"
                          : "Video-Link (optional, für Zeitstempel-Links)",
                          text: $model.videoURL)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit {
                        if model.mode == .link { Task { await model.fetchTranscript() } }
                    }
                if model.mode == .link {
                    Button("Transkript holen") {
                        Task { await model.fetchTranscript() }
                    }
                    .disabled(model.isBusy || model.videoURL.isEmpty)
                }
            }

            if model.mode == .link, let info = model.videoInfo {
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title ?? "Ohne Titel").font(.headline)
                    HStack(spacing: 8) {
                        if let channel = info.channel { Text(channel) }
                        if let d = info.durationSeconds { Text(TimeFormat.string(d)) }
                        if let ex = info.extractor { Text(ex) }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            HStack {
                Text("Transkript").font(.headline)
                Spacer()
                Text("\(model.transcript.count) Zeichen")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Kopieren") { model.copyTranscript() }
                    .disabled(transcriptIsEmpty)
                Button("Leeren") { model.clear() }
                    .disabled(transcriptIsEmpty && model.summary == nil)
            }

            TextEditor(text: $model.transcript)
                .font(.system(.body, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(Color(nsColor: .textBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .overlay(alignment: .topLeading) {
                    if transcriptIsEmpty {
                        Text(model.mode == .link
                             ? "Das Transkript erscheint hier, nachdem es geholt wurde."
                             : "Transkript hier einfügen. Zeitmarken wie [12:34] oder 12:34 werden für Links genutzt.")
                            .foregroundStyle(.tertiary)
                            .padding(12)
                            .allowsHitTesting(false)
                    }
                }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Fokus oder Auftrag (optional)").font(.headline)
                    Spacer()
                    if !model.focusPrompt.isEmpty {
                        Button("Leeren") { model.focusPrompt = "" }
                    }
                }
                TextField("z. B. «Nur die genannten KI-Werkzeuge mit Installationsschritten» oder «Für eine Geschäftsleitung, Fokus auf Kosten und Risiken»",
                          text: $model.focusPrompt, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .lineLimit(2...5)
                    .help("Wird vor der Zusammenfassung an Claude übergeben. Leer lassen für eine allgemeine Zusammenfassung.")
            }

            HStack {
                if model.isBusy {
                    ProgressView().controlSize(.small)
                }
                if let status = model.status {
                    Text(status)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Picker("Sprache", selection: $language) {
                    ForEach(SummaryLanguage.allCases) { lang in
                        Text(lang.label).tag(lang.rawValue)
                    }
                }
                .fixedSize()
                .help("Sprache der Zusammenfassung. Automatisch: Deutsch oder Englisch wie im Video, bei anderen Sprachen Englisch.")
                Button(model.mode == .link && transcriptIsEmpty ? "Holen und zusammenfassen" : "Zusammenfassen") {
                    Task { await model.summarize() }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(model.isBusy || (transcriptIsEmpty && (model.mode == .paste || model.videoURL.isEmpty)))
            }
        }
        .padding()
    }
}

// MARK: - Zusammenfassung

struct SummaryPane: View {
    @EnvironmentObject private var model: AppModel
    @State private var showMarkdown = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Zusammenfassung").font(.headline)
                Picker("Ansicht", selection: $showMarkdown) {
                    Text("Formatiert").tag(false)
                    Text("Markdown").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                Button("Kopieren") { model.copySummaryMarkdown() }
                    .disabled(model.summary == nil)
                Button("Als .md speichern …") { model.saveSummaryMarkdown() }
                    .disabled(model.summary == nil)
            }
            .padding()

            Divider()

            if let summary = model.summary {
                ScrollView {
                    if showMarkdown {
                        Text(model.summaryMarkdown)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        SummaryView(summary: summary, linkBase: model.linkBase)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                VStack(spacing: 8) {
                    Spacer()
                    if model.isSummarizing {
                        ProgressView()
                        Text("Claude erstellt die Zusammenfassung …").foregroundStyle(.secondary)
                    } else {
                        Text("Noch keine Zusammenfassung").font(.title3).foregroundStyle(.secondary)
                        Text("Video-Link eingeben oder Transkript einfügen, dann «Zusammenfassen» wählen (Cmd+Enter).")
                            .font(.callout)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                    }
                    Spacer()
                }
                .frame(maxWidth: .infinity)
                .padding()
            }
        }
    }
}

struct SummaryView: View {
    let summary: Summary
    let linkBase: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(summary.title)
                .font(.title2.bold())

            Text(summary.tldr)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 8))

            if !summary.sections.isEmpty {
                SectionTitle("Inhalt")
                ForEach(Array(summary.sections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            TimestampLink(seconds: section.startSeconds, base: linkBase)
                            Text(section.heading).font(.headline)
                        }
                        ForEach(Array(section.points.enumerated()), id: \.offset) { _, point in
                            BulletText(point)
                        }
                    }
                }
            }

            if !summary.sources.isEmpty {
                SectionTitle("Quellen und Erwähnungen")
                ForEach(Array(summary.sources.enumerated()), id: \.offset) { _, source in
                    SourceRow(source: source, linkBase: linkBase)
                }
            }

            if !summary.takeaways.isEmpty {
                SectionTitle("Erkenntnisse")
                ForEach(Array(summary.takeaways.enumerated()), id: \.offset) { _, item in
                    BulletText(item)
                }
            }
        }
        .textSelection(.enabled)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.title3.weight(.semibold))
            .padding(.top, 4)
    }
}

struct BulletText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("•").foregroundStyle(.secondary)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct TimestampLink: View {
    let seconds: Int
    let base: String?

    var body: some View {
        if seconds >= 0 {
            if let url = VideoLinks.timestampURL(base: base, seconds: seconds) {
                Link(TimeFormat.string(seconds), destination: url)
                    .font(.callout.monospacedDigit())
                    .help("Video an dieser Stelle öffnen")
            } else {
                Text(TimeFormat.string(seconds))
                    .font(.callout.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct SourceRow: View {
    let source: Summary.Source
    let linkBase: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let url = URL(string: source.url), !source.url.isEmpty, url.scheme != nil {
                    Link(source.name, destination: url).font(.body.weight(.medium))
                } else {
                    Text(source.name).font(.body.weight(.medium))
                    if let search = VideoLinks.searchURL(for: source.name) {
                        Link("Suchen", destination: search)
                            .font(.caption)
                            .help("Kein Link im Video genannt. Websuche öffnen.")
                    }
                }
                TimestampLink(seconds: source.mentionedAtSeconds, base: linkBase)
            }
            if !source.note.isEmpty {
                Text(source.note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
