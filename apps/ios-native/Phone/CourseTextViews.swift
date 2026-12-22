import SwiftUI

/// Textseite, Buchkapitel, Glossar oder Wiki eines Kurses als ein Dokument ohne Netz und Skripte.
struct CourseTextsView: View {
    @Environment(SchoolData.self) private var data
    @Environment(\.colorScheme) private var scheme
    let title: String
    let resource: String
    let language: String
    let browser: URL
    /// Liefert bereits gesäubertes HTML mit eingesetzten Bildern.
    let fetch: @Sendable () async throws -> [CourseText]
    @State private var entry = Entry<[CourseText]>()
    @State private var query = ""
    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        VStack(spacing: 0) {
            notice
            if let texts = entry.failure == .forbidden ? nil : entry.value {
                if texts.count > 1 {
                    TextField(tr("Suchen", "Search"), text: $query).textFieldStyle(.roundedBorder).padding(.horizontal, 16).padding(.vertical, 8)
                }
                let shown = texts.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
                if shown.isEmpty {
                    Text(tr("Hier steht noch nichts.", "Nothing here yet.")).foregroundStyle(Theme.textSecondary).padding(20)
                    Spacer()
                } else { SafePageView(html: page(shown)) }
            } else { Spacer() }
        }
        .canvasBackground()
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink { EduvidualBrowserView(title: title, url: browser, language: language) } label: {
                    Label(tr("Auf Eduvidual ansehen", "View on Eduvidual"), systemImage: "safari")
                }
            }
        }
        .task {
            entry.snapshot = await data.eduvidual([CourseText].self, resource, .saved, fetch: fetch).snapshot
            await load(.normal)
        }
    }

    @ViewBuilder private var notice: some View {
        if entry.state == .firstLoad { PlaceholderRows(language: language).padding(16) }
        LoadNotice(state: entry.state, message: entry.error.map { eduvidualErrorText($0, language: language) } ?? "", savedAt: entry.savedAt, language: language) {
            Task { await load(.force) }
        }.padding(.horizontal, 16)
    }

    private func load(_ mode: LoadMode) async {
        entry.loading = true
        let next = await data.eduvidual([CourseText].self, resource, mode, fetch: fetch)
        guard !Task.isCancelled else { return }
        entry = next
    }

    private func page(_ texts: [CourseText]) -> String {
        let body = texts.map { text in
            texts.count == 1 ? text.html : "<section><h2>\(SafePage.escape(text.title))</h2>\(text.html)</section>"
        }.joined()
        return SafePage.document(body, css: SafePage.css(scheme), language: language)
    }
}

/// Kapitel eines Buchs in Lesereihenfolge.
struct CourseBookView: View {
    @Environment(SchoolData.self) private var data
    let activity: SchoolCourseActivity
    let language: String

    var body: some View {
        LookList {
            let chapters = activity.chapters ?? []
            if chapters.isEmpty {
                Text(language == "en" ? "This book has no chapters yet." : "Dieses Buch hat noch keine Kapitel.").foregroundStyle(Theme.textSecondary)
            }
            ForEach(Array(chapters.enumerated()), id: \.offset) { index, chapter in
                NavigationLink {
                    CourseTextsView(title: chapter.title, resource: "chapter-\(activity.id)-\(index)-\(chapter.file.modified ?? 0)", language: language,
                                    browser: activity.browserURL) { [client = data.client] in try await client.courseChapter(chapter) }
                } label: { Text(chapter.title) }
            }
        }
        .navigationTitle(activity.name).navigationBarTitleDisplayMode(.inline)
    }
}
