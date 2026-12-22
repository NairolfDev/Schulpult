import SwiftUI

extension LookPaint {
    /// Die Uhr ist immer dunkel, der Grund schwarz.
    static func watch(_ look: String?) -> LookPaint {
        LookPaint(look: Look.of(look), amoled: true) { _, dark in Color(hex: dark) }
    }

    func color(for state: LessonState) -> Color {
        switch state {
        case .cancelled: return cancelled
        case .changed, .extra: return substitution
        case .exam: return exam
        case .normal: return text2
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: SessionStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            let paint = LookPaint.watch(store.payload?.look)
            Group {
                if let payload = store.payload {
                    TimetableView(payload: payload, now: context.date, paint: paint)
                } else {
                    EmptyStateView(strings: Strings(nil), paint: paint)
                }
            }
            .font(paint.text(15))
            .foregroundStyle(paint.text1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(paint.canvas.ignoresSafeArea())
        }
    }
}

struct EmptyStateView: View {
    let strings: Strings
    let paint: LookPaint

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.title2)
                    .foregroundStyle(paint.accent)
                Text("Schulpult").font(paint.title(20, relativeTo: .title3))
                Text(strings.emptyBody)
                    .font(paint.text(14, relativeTo: .footnote))
                    .foregroundStyle(paint.text2)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 8)
            .padding(.horizontal, 6)
        }
    }
}

struct TimetableView: View {
    let payload: WatchPayload
    let now: Date
    let paint: LookPaint

    var body: some View {
        let strings = Strings(payload.language)
        let state = payload.state(at: now)
        let today = Calendar.current.startOfDay(for: now)
        let listed = listedDays(state: state)
        let todayEntry = payload.days.first { Calendar.current.isDate($0.day, inSameDayAs: now) }
        let hadLessonsToday = todayEntry.map { !$0.lessons.isEmpty } ?? false
        let allCancelledToday = todayEntry.map { !$0.lessons.isEmpty && $0.allCancelled } ?? false

        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                NowCard(paint: paint, content: WatchNow.of(state, now: now, strings: strings, allCancelledToday: allCancelledToday, hadLessonsToday: hadLessonsToday))
                ForEach(listed) { day in
                    let lessons = Calendar.current.startOfDay(for: day.day) == today
                        ? day.lessons.filter { $0.end > now }
                        : day.lessons
                    if !lessons.isEmpty { section(day, lessons, strings) }
                }
                info(strings, today: today)
                footer(strings: strings)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
        }
    }

    private func section(_ day: WatchDay, _ lessons: [WatchLesson], _ strings: Strings) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(strings.dayLabel(day.day, now: now))
                .font(paint.section(17))
                .padding(.top, 6).padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(lessons.enumerated()), id: \.offset) { index, lesson in
                LessonRow(paint: paint, lesson: lesson, strings: strings, current: lesson.isCurrent(at: now) && !lesson.isCancelled,
                          last: index == lessons.count - 1)
            }
        }
    }

    @ViewBuilder
    private func info(_ strings: Strings, today: Date) -> some View {
        if let exam = payload.exam, Calendar.current.startOfDay(for: exam.day) >= today {
            InfoTile(paint: paint, icon: "star.fill", color: paint.exam, title: strings.nextExam,
                     value: "\(exam.sub) · \(strings.dayLabel(exam.day, now: now))")
        }
        if let due = payload.due, Calendar.current.startOfDay(for: due.day) >= today {
            InfoTile(paint: paint, icon: "checklist", color: paint.homework, title: strings.nextDeadline,
                     value: "\(due.sub) · \(strings.dayLabel(due.day, now: now))")
        }
        if let absence = payload.abs {
            InfoTile(paint: paint, icon: absence.level >= 3 ? "exclamationmark.triangle.fill" : "calendar.badge.exclamationmark",
                     color: [paint.success, paint.roomChange, paint.substitution, paint.cancelled][min(absence.level, 3)],
                     title: strings.absences, value: "\(absence.hours) / \(absence.limit) h")
        }
    }

    private func listedDays(state: WatchPayload.Now) -> [WatchDay] {
        var result: [WatchDay] = []
        if let first = state.day { result.append(first) }
        for day in payload.days(from: now) where state.day == nil || day.date > state.day!.date {
            result.append(day)
        }
        return Array(result.prefix(7))
    }

    private func footer(strings: Strings) -> some View {
        let stale = now.timeIntervalSince(payload.generatedAt) > 36 * 3600
        return VStack(spacing: 1) {
            if let profile = payload.profile, !profile.isEmpty {
                Text(profile).lineLimit(2)
            }
            Text(stale ? strings.staleHint : strings.fromPhone(updatedLabel(strings)))
                .foregroundStyle(stale ? paint.substitution : paint.text2)
        }
        .font(paint.text(13, relativeTo: .footnote))
        .foregroundStyle(paint.text2)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private func updatedLabel(_ strings: Strings) -> String {
        let at = payload.generatedAt
        return Calendar.current.isDate(at, inSameDayAs: now)
            ? strings.time(at)
            : "\(strings.shortDate(at)) \(strings.time(at))"
    }
}

/// Was der Jetzt-Baustein der Uhr zeigt: eine Zahl, das Fach dazu und was danach kommt.
struct WatchNow {
    /// „noch 25 min“, „in 12 min“, „ab 08:00“ oder ein Wort wie „Unterricht aus“.
    var headline: String
    var lesson: WatchLesson?
    var label = ""
    var after = ""
    /// Laufende Stunde: vergangene Minuten und Länge.
    var elapsed: Int?
    var total = 0

    static func of(_ state: WatchPayload.Now, now: Date, strings: Strings, allCancelledToday: Bool, hadLessonsToday: Bool) -> WatchNow {
        if let current = state.current {
            let left = max(0, Int((current.end.timeIntervalSince(now) / 60).rounded(.up)))
            let total = max(1, Int(current.end.timeIntervalSince(current.start) / 60))
            var after = ""
            if let next = state.next {
                let start = Calendar.current.isDate(next.start, inSameDayAs: now) ? strings.time(next.start) : strings.dayLabel(next.start, now: now)
                after = strings.thenLine([next.sub, next.room ?? "", start].filter { !$0.isEmpty }.joined(separator: " · "))
            }
            return WatchNow(headline: strings.minutesLeft(left), lesson: current, label: strings.now, after: after,
                            elapsed: min(max(total - left, 0), total), total: total)
        }
        if let next = state.next {
            let sameDay = Calendar.current.isDate(next.start, inSameDayAs: now)
            let minutes = max(0, Int((next.start.timeIntervalSince(now) / 60).rounded(.up)))
            return WatchNow(headline: sameDay ? strings.inMinutes(minutes) : strings.startsAt(strings.time(next.start)), lesson: next,
                            label: sameDay ? strings.next : strings.dayLabel(next.start, now: now))
        }
        if allCancelledToday { return WatchNow(headline: strings.allCancelled, label: strings.today) }
        if hadLessonsToday { return WatchNow(headline: strings.doneToday, label: strings.today) }
        return WatchNow(headline: strings.noLessons, label: strings.today)
    }
}

/// „Jetzt“ in den drei Bauarten, passend zum iPhone.
struct NowCard: View {
    let paint: LookPaint
    let content: WatchNow

    /// Fachfarbe nur für die laufende Stunde, sonst die Rolle `now`.
    private var color: SubjectPaint {
        guard content.elapsed != nil, let lesson = content.lesson else { return paint.now }
        return paint.subject(lesson.sub, custom: lesson.c)
    }

    var body: some View {
        Group {
            switch paint.look {
            case .linie: line
            case .heft: notebook
            case .block: block
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Große Zahl auf gelbem Kopf.
    private var line: some View {
        VStack(alignment: .leading, spacing: 1) {
            small(content.label)
            Text(content.headline).font(paint.title(32, relativeTo: .largeTitle)).lineLimit(2).minimumScaleFactor(0.5)
            if let lesson = content.lesson {
                Text(lesson.sub).font(paint.text(19, 800, relativeTo: .title3)).lineLimit(1).minimumScaleFactor(0.6)
                small(lesson.place)
            }
            small(content.after)
        }
        .foregroundStyle(paint.onHeader)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: paint.card).fill(paint.header))
    }

    /// Heft in Fachfarbe mit Etikett und Lineal.
    private var notebook: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(content.lesson?.sub ?? content.label).font(paint.title(20, relativeTo: .title3)).lineLimit(1).minimumScaleFactor(0.6)
                small(content.lesson?.place ?? "")
            }
            .foregroundStyle(paint.onNavActive)
            .padding(.horizontal, 8).padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 4).fill(paint.navActive))
            VStack(alignment: .leading, spacing: 4) {
                if content.lesson != nil, content.elapsed == nil { small(content.label) }
                Text(content.headline).font(paint.title(21, relativeTo: .title2)).lineLimit(2).minimumScaleFactor(0.6)
            }.foregroundStyle(color.on)
            if let elapsed = content.elapsed { RulerView(total: content.total, elapsed: elapsed, paint: paint, height: 34) }
            small(content.after).foregroundStyle(color.on)
        }
        .padding(.leading, 20).padding(.trailing, 10).padding(.vertical, 12)
        .background(NotebookCover(color: color, spine: 11, edge: 3))
        .padding(.trailing, 3).padding(.bottom, 3)
    }

    /// Fläche in Fachfarbe, der vergangene Anteil dunkler.
    private var block: some View {
        VStack(alignment: .leading, spacing: 1) {
            if content.elapsed == nil { small(content.label) }
            Text(content.lesson?.sub ?? content.headline).font(paint.title(content.lesson == nil ? 26 : 44, relativeTo: .largeTitle))
                .lineLimit(content.lesson == nil ? 2 : 1).minimumScaleFactor(0.4)
            if let lesson = content.lesson {
                small(lesson.place)
                Text(content.headline).font(paint.text(20, 800, relativeTo: .title3)).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 8)
            }
            small(content.after)
        }
        .foregroundStyle(color.on)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .leading) {
            GeometryReader { geo in color.elapsed.frame(width: geo.size.width * CGFloat(content.elapsed ?? 0) / CGFloat(max(content.total, 1))) }
        }
        .background(color.fill)
        .clipShape(RoundedRectangle(cornerRadius: paint.card))
    }

    @ViewBuilder private func small(_ text: String) -> some View {
        if !text.isEmpty { Text(text).font(paint.text(14, 600, relativeTo: .footnote)).lineLimit(2) }
    }
}

/// Stunde der Liste: Station an der Linie, Zeile mit Heftrücken oder volles Farbband.
struct LessonRow: View {
    let paint: LookPaint
    let lesson: WatchLesson
    let strings: Strings
    let current: Bool
    let last: Bool

    private var color: SubjectPaint { paint.subject(lesson.sub, custom: lesson.c) }
    private var word: String { strings.word(for: lesson.state) }

    var body: some View {
        Group {
            switch paint.look {
            case .linie: line
            case .heft: notebook
            case .block: block
            }
        }.accessibilityElement(children: .combine)
    }

    private var time: some View {
        Text(strings.time(lesson.start)).font(paint.text(14, current ? 800 : 600, relativeTo: .footnote).monospacedDigit())
            .lineLimit(1).minimumScaleFactor(0.6).frame(width: 42, alignment: .leading)
    }

    private func texts(ink: Color, status: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(lesson.sub).font(paint.text(16, 700)).strikethrough(lesson.isCancelled).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
            if !word.isEmpty { Text(word).font(paint.text(13, 700, relativeTo: .footnote)).foregroundStyle(status).lineLimit(1) }
            if !lesson.isCancelled, !lesson.place.isEmpty {
                Text(lesson.place).font(paint.text(13, relativeTo: .footnote)).foregroundStyle(ink).lineLimit(1)
            }
        }
    }

    private var line: some View {
        HStack(alignment: .top, spacing: 6) {
            Station(fill: lesson.isCancelled ? paint.mark : (current ? paint.header : paint.canvas), ring: paint.text1, size: 16, line: 3)
            time
            texts(ink: paint.text1, status: paint.color(for: lesson.state))
            Spacer(minLength: 0)
        }
        .padding(.bottom, 12)
        .background(alignment: .topLeading) {
            if !last {
                Track(x: 8, top: 8, beyond: 8)
                    .stroke(lesson.isCancelled ? paint.cancelled : color.fill, style: Track.style(8, dashed: lesson.isCancelled))
            }
        }
    }

    private var notebook: some View {
        let ink = current ? paint.onNote : paint.text1
        return HStack(spacing: 6) {
            time.foregroundStyle(ink)
            RoundedRectangle(cornerRadius: 2).fill(lesson.isCancelled ? Color.clear : color.fill)
                .overlay {
                    if lesson.isCancelled { RoundedRectangle(cornerRadius: 2).strokeBorder(paint.cancelled, style: StrokeStyle(lineWidth: 2, dash: [3, 2])) }
                }
                .frame(width: 10, height: 20)
            texts(ink: ink, status: current ? paint.onNote : paint.color(for: lesson.state))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 3).fill(current ? paint.note : Color.clear))
    }

    private var block: some View {
        let ink = lesson.isCancelled ? paint.cancelled : color.on
        return HStack(spacing: 6) {
            time
            texts(ink: ink, status: ink)
            Spacer(minLength: 0)
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 8).padding(.vertical, 8)
        .background(lesson.isCancelled ? paint.canvas : color.fill)
        .overlay {
            if lesson.isCancelled { Rectangle().strokeBorder(paint.cancelled, lineWidth: 2) } else if current { Rectangle().strokeBorder(ink, lineWidth: 3) }
        }
    }
}

struct InfoTile: View {
    let paint: LookPaint
    let icon: String
    let color: Color
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(paint.text(13, relativeTo: .footnote)).foregroundStyle(paint.text2)
                Text(value).font(paint.text(15, 700, relativeTo: .subheadline)).foregroundStyle(paint.text1).lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: paint.card, style: .continuous).fill(paint.surface))
        .accessibilityElement(children: .combine)
    }
}
