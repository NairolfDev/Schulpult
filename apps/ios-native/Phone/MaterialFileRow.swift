import QuickLook
import SwiftUI

/// Eine Materialdatei eines Kurses: laden, offline speichern und öffnen.
struct MaterialFileRow: View {
    let file: SchoolCourseFile
    let scope: EduvidualCache.Scope?
    let language: String
    @Environment(SchoolData.self) private var data
    private let store = MaterialStore()
    @State private var saved = false
    @State private var loading = false
    @State private var failure: String?
    @State private var preview: URL?

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Button { Task { await open() } } label: {
                HStack {
                    Image(systemName: saved ? "arrow.down.circle.fill" : "doc").foregroundStyle(Theme.accent)
                    VStack(alignment: .leading) {
                        Text(file.name)
                        Text(file.size > 0 ? MaterialStore.format(file.size) : "").font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    if loading { Text(tr("Lädt …", "Loading…")).font(Theme.font(.caption)).foregroundStyle(Theme.textSecondary) }
                }
            }.disabled(loading)
            if let failure { Text(failure).font(Theme.font(.caption)).foregroundStyle(Theme.cancelled) }
        }
        .onAppear { saved = isCurrent }
        .quickLookPreview($preview)
    }

    private var location: URL? {
        scope?.identity.flatMap { store.location(profile: $0.profile, key: file.url, name: file.name) }
    }

    /// Gespeichert und seither von der Lehrkraft nicht geändert.
    private var isCurrent: Bool {
        scope?.identity.map { store.isCurrent(profile: $0.profile, key: file.url, name: file.name, modified: file.modified) } ?? false
    }

    private func open() async {
        failure = nil
        if isCurrent { preview = location; return }
        guard let identity = scope?.identity else { failure = tr("Nicht angemeldet.", "Not signed in."); return }
        guard file.size <= MaterialStore.maxFileBytes else {
            failure = tr("Datei zu groß (höchstens \(MaterialStore.format(MaterialStore.maxFileBytes))).", "File too large (limit \(MaterialStore.format(MaterialStore.maxFileBytes))).")
            return
        }
        loading = true
        defer { loading = false }
        do {
            let bytes = try await data.client.downloadMaterial(file)
            let url = try store.save(bytes, profile: identity.profile, key: file.url, name: file.name, modified: file.modified, limitMb: SchoolData.fileLimitMb)
            saved = true
            preview = url
        } catch MaterialStore.StoreError.quotaExceeded {
            failure = tr("Offline-Speicher voll. Unter Einstellungen > Speicher leeren.", "Offline storage full. Clear it under Settings > Storage.")
        } catch {
            // Ohne Netz lieber die ältere Fassung als gar keine, aber mit Hinweis.
            if let location, FileManager.default.fileExists(atPath: location.path) {
                preview = location
                failure = tr("Ältere Fassung: Die neue konnte nicht geladen werden.", "Older version: the new one could not be downloaded.")
            } else {
                failure = tr("Die Datei konnte nicht geladen werden.", "The file could not be downloaded.")
            }
        }
    }
}
