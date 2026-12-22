import SwiftUI

/// Look wählen: drei Vorschauen aus den echten Bausteinen mit Beispieldaten, darunter ein Knopf.
/// Beim ersten Start vor der Schulsuche, einmal nach dem Update als Blatt und in den Einstellungen.
struct LookPicker: View {
    let language: String
    /// Zurück oder Schließen; ohne Angabe gibt es keinen Knopf dafür.
    var close: (symbol: String, label: String, action: () -> Void)? = nil
    let onTake: (Look) -> Void
    @State private var picked = Theme.paint.look

    private func tr(_ de: String, _ en: String) -> String { language == "en" ? en : de }

    var body: some View {
        // Die Seite selbst zeigt schon den ausgewählten Look.
        let paint = Theme.makePaint(picked, amoled: Theme.paint.amoled)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                heading(paint)
                ForEach(Look.allCases, id: \.self) { look in option(look, on: paint) }
            }
            .padding(20)
            .frame(maxWidth: 520).frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { take(paint) }
        .background { CanvasView(paint: paint).ignoresSafeArea() }
    }

    private func heading(_ paint: LookPaint) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let close {
                Button(action: close.action) {
                    Image(systemName: close.symbol).font(.system(size: 17, weight: .bold)).foregroundStyle(paint.text1)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(close.label).padding(.leading, -12)
            }
            Text(tr("Wie soll Schulpult aussehen?", "How should Schulpult look?"))
                .font(paint.title(30, relativeTo: .largeTitle)).foregroundStyle(paint.text1).accessibilityAddTraits(.isHeader)
            Text(tr("Du kannst den Look jederzeit in den Einstellungen wechseln.", "You can change the look in the settings at any time."))
                .font(paint.text(17)).foregroundStyle(paint.text2)
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func option(_ look: Look, on page: LookPaint) -> some View {
        let selected = picked == look
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return Button { Haptics.tap(); picked = look } label: {
            VStack(alignment: .leading, spacing: 0) {
                LookPreview(look: look, language: language)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(look.title(language)).font(page.text(19, 800, relativeTo: .title3)).foregroundStyle(page.text1)
                        Text(look.claim(language)).font(page.text(15, relativeTo: .subheadline)).foregroundStyle(page.text2)
                    }.multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 24))
                        .foregroundStyle(selected ? page.accent : page.text2)
                }
                .padding(16)
                .background(page.surface)
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(selected ? page.accent : page.border, lineWidth: selected ? 4 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(look.title(language) + ", " + look.claim(language))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func take(_ paint: LookPaint) -> some View {
        Button { Haptics.tap(); onTake(picked) } label: {
            Text(tr("Diesen nehmen", "Take this one")).font(paint.text(17, 700, relativeTo: .headline)).foregroundStyle(paint.onAccent)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(RoundedRectangle(cornerRadius: paint.control, style: .continuous).fill(paint.accent))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 480)
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(paint.surface, ignoresSafeAreaEdges: .bottom)
        .overlay(alignment: .top) { Rectangle().fill(paint.border).frame(height: 1) }
    }
}

/// Auswahl als Seite der Einstellungen; nach dem Nehmen geht es zurück.
struct LookSetting: View {
    let language: String
    let onTake: (Look) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        LookPicker(language: language) { onTake($0); dismiss() }
            .navigationTitle("Look").navigationBarTitleDisplayMode(.inline)
    }
}

/// Start in klein: Gruß, Jetzt und drei Stunden eines erfundenen Montags.
private struct LookPreview: View {
    let look: Look
    let language: String

    private static let day = 20261214
    private static let time = 1020
    private static let lessons = [
        SchoolLesson(id: 1, date: day, startTime: 800, endTime: 945, subject: "D", room: "204", teacher: "Huber", code: nil),
        SchoolLesson(id: 2, date: day, startTime: 955, endTime: 1045, subject: "AM", room: "112", teacher: "Bauer", code: nil),
        SchoolLesson(id: 3, date: day, startTime: 1055, endTime: 1145, subject: "E", room: "118", teacher: "Mayr", code: "irregular"),
    ]

    private var context: TimetableContext {
        let names = language == "en" ? ["D": "German", "AM": "Maths", "E": "English"] : ["D": "Deutsch", "AM": "Mathematik", "E": "Englisch"]
        return TimetableContext(language: language, longTeacher: false, dimPast: true, periods: false, grid: [], names: names,
                                badge: { LessonBadge.badge(for: $0, exam: false, homework: false) })
    }

    var body: some View {
        let paint = Theme.makePaint(look, amoled: Theme.paint.amoled)
        let input = NowInput(state: NowState.of(Self.lessons, today: Self.day, time: Self.time), context: context, today: Self.day)
        VStack(alignment: .leading, spacing: 16) {
            NowBlock(paint: paint, input: input, header: true, small: true) { ink, _ in
                Text(language == "en" ? "Good morning, Mia" : "Guten Morgen, Mia")
                    .font(look == .heft ? paint.title(24, relativeTo: .title) : paint.text(16, 600)).foregroundStyle(ink)
            }
            DayLessons(paint: paint, lessons: Self.lessons, context: context, today: Self.day, time: Self.time,
                       insets: EdgeInsets(top: 0, leading: look == .heft ? 42 : 20, bottom: 16, trailing: look == .heft ? 16 : 20)) { _ in }
        }
        .background(CanvasView(paint: paint, margin: true))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Lizenztexte der mitgelieferten Schriften (SIL Open Font License).
struct FontLicensesView: View {
    let language: String

    private static let fonts = [("Overpass", "OFL-overpass"), ("Playpen Sans", "OFL-playpensans"),
                                ("Atkinson Hyperlegible", "OFL-atkinsonhyperlegible"), ("Archivo", "OFL-archivo")]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                ForEach(Self.fonts, id: \.1) { name, file in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(name).font(Theme.font(.title3, .bold)).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
                        Text(Self.text(file)).font(Theme.font(.footnote)).foregroundStyle(Theme.textPrimary).textSelection(.enabled)
                    }.frame(maxWidth: .infinity, alignment: .leading).schulpultCard()
                }
            }
            .padding(Theme.pageInsets).frame(maxWidth: 900).frame(maxWidth: .infinity)
        }
        .canvasBackground(margin: true)
        .navigationTitle(language == "en" ? "Font licences" : "Lizenzen der Schriften")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static func text(_ file: String) -> String {
        Bundle.main.url(forResource: file, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "SIL Open Font License 1.1"
    }
}
