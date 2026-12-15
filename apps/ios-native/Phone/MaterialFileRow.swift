import QuickLook
import SwiftUI

/// Eine Materialdatei eines Kurses: laden, offline speichern und öffnen.
struct MaterialFileRow: View {
    let file: SchoolCourseFile
    let client: SchoolClient
    let scope: EduvidualCache.Scope?
    let language: String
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
                    Image(systemName: saved ? "arrow.down.circle.fill" : "doc").foregroundStyle(Color(red: 0.145, green: 0.388, blue: 0.922))
                    VStack(alignment: .leading) {
                        Text(file.name)
                        Text(file.size > 0 ? MaterialStore.format(file.size) : "").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if loading { ProgressView() }
                }
            }.disabled(loading)
            if let failure { Text(failure).font(.caption).foregroundStyle(.red) }
        }
        .onAppear { saved = location.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
        .quickLookPreview($preview)
    }

    private var location: URL? {
        scope?.identity.flatMap { store.location(profile: $0.profile, key: file.url, name: file.name) }
    }

    private func open() async {
        failure = nil
        if let location, FileManager.default.fileExists(atPath: location.path) { preview = location; return }
        guard let identity = scope?.identity else { failure = tr("Nicht angemeldet.", "Not signed in."); return }
        guard file.size <= MaterialStore.maxFileBytes else {
            failure = tr("Datei zu groß (höchstens \(MaterialStore.format(MaterialStore.maxFileBytes))).", "File too large (limit \(MaterialStore.format(MaterialStore.maxFileBytes))).")
            return
        }
        loading = true
        defer { loading = false }
        do {
            let data = try await client.downloadMaterial(file)
            let url = try store.save(data, profile: identity.profile, key: file.url, name: file.name)
            saved = true
            preview = url
        } catch MaterialStore.StoreError.quotaExceeded {
            failure = tr("Offline-Speicher voll. Unter Einstellungen > Speicher leeren.", "Offline storage full. Clear it under Settings > Storage.")
        } catch {
            failure = tr("Die Datei konnte nicht geladen werden.", "The file could not be downloaded.")
        }
    }
}
