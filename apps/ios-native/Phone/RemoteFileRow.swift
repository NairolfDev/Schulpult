import QuickLook
import SwiftUI

/// Anhang aus WebUntis: lädt beim Antippen und zeigt die Datei. Bleibt nur im temporären Ordner.
struct RemoteFileRow: View {
    let name: String
    let language: String
    let fetch: () async throws -> Data
    @State private var loading = false
    @State private var failed = false
    @State private var preview: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button { Task { await open() } } label: {
                HStack {
                    Label(name, systemImage: "paperclip").foregroundStyle(Theme.accent)
                    Spacer(minLength: 0)
                    if loading { Text(language == "en" ? "Loading…" : "Lädt …").font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(loading)
            if failed {
                Text(language == "en" ? "The file could not be downloaded." : "Die Datei konnte nicht geladen werden.").font(Theme.font(.caption)).foregroundStyle(Theme.cancelled)
            }
        }
        .quickLookPreview($preview)
    }

    private func open() async {
        guard !loading else { return }
        loading = true
        failed = false
        defer { loading = false }
        do {
            let bytes = try await fetch()
            // Immer nur die zuletzt geöffnete Datei.
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("SchulpultAnhang", isDirectory: true)
            try? FileManager.default.removeItem(at: folder)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(EduvidualFileStatus.validName(name) ? name : "Anhang")
            try bytes.write(to: url, options: [.atomic, .completeFileProtection])
            preview = url
        } catch { failed = true }
    }
}
