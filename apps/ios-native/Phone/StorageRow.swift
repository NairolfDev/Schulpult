import SwiftUI

/// Belegter Offline-Speicher eines Profils (Kursdaten und Materialdateien) mit Löschen der Dateien.
struct StorageRow: View {
    let profile: String
    let language: String
    let revision: Int
    @State private var dataBytes = 0
    @State private var fileBytes = 0
    @State private var failed = false

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        Group {
            LabeledContent(tr("Kursdaten offline", "Course data offline"), value: MaterialStore.format(dataBytes))
            LabeledContent(tr("Materialdateien offline", "Material files offline"), value: MaterialStore.format(fileBytes))
            if fileBytes > 0 {
                Button(tr("Materialdateien löschen", "Delete material files")) {
                    do { try MaterialStore().clear(profile: profile); failed = false } catch { failed = true }
                    refresh()
                }
            }
            if failed { Text(tr("Die Dateien konnten nicht gelöscht werden.", "The files could not be deleted.")).font(Theme.font(.caption)).foregroundStyle(Theme.cancelled) }
        }
        .onAppear(perform: refresh)
        .onChange(of: revision) { _, _ in refresh() }
    }

    private func refresh() {
        dataBytes = SchoolStore.shared.byteCount(scope: SchoolStore.eduvidualScope(profile))
        fileBytes = MaterialStore().totalBytes(profile: profile)
    }
}
