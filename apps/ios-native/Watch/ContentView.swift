import SwiftUI

enum Palette {
    // Dunkle Flächen wie in der Wear-OS-App und in Flutter (surface/nested im Dunkelmodus, kein Lila).
    static let surface = Color(red: 0x16 / 255, green: 0x1A / 255, blue: 0x26 / 255)
    static let surfaceHigh = Color(red: 0x22 / 255, green: 0x28 / 255, blue: 0x39 / 255)
    static let card = Color(red: 0x16 / 255, green: 0x1A / 255, blue: 0x26 / 255)
    static let accent = Color(red: 0x60 / 255, green: 0xA5 / 255, blue: 0xFA / 255)
    static let teal = Color(red: 0x2D / 255, green: 0xD4 / 255, blue: 0xBF / 255)
    static let deepBlue = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)
    static let secondary = Color(red: 0xA2 / 255, green: 0xA8 / 255, blue: 0xBA / 255)
    static let tertiary = Color(red: 0x6E / 255, green: 0x74 / 255, blue: 0x88 / 255)
    static let danger = Color(red: 0xF8 / 255, green: 0x71 / 255, blue: 0x71 / 255)
    static let orange = Color(red: 0xFB / 255, green: 0x92 / 255, blue: 0x3C / 255)
    static let pink = Color(red: 0xF4 / 255, green: 0x72 / 255, blue: 0xB6 / 255)
    static let yellow = Color(red: 0xFA / 255, green: 0xCC / 255, blue: 0x15 / 255)
    static let cancelled = danger
    static let changed = orange
    static let exam = pink
    static let ok = Color(red: 0x4A / 255, green: 0xDE / 255, blue: 0x80 / 255)
    static let warning = orange

    static func subjectColor(_ subject: String) -> Color {
        let hex = SubjectPalette.hues[SubjectPalette.index(for: subject)].2
        return Color(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    static func color(for lesson: WatchLesson) -> Color {
        switch lesson.state {
        case .cancelled: return danger
        case .changed: return orange
        case .extra: return yellow
        case .exam: return pink
        default: return subjectColor(lesson.sub)
        }
    }

    static func heroColor(for lesson: WatchLesson) -> Color {
        switch lesson.state {
        case .cancelled: return danger
        case .changed: return orange
        case .extra: return yellow
        case .exam: return pink
        default: return accent
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: SessionStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            Group {
                if let payload = store.payload {
                    TimetableView(payload: payload, now: context.date)
                } else {
                    EmptyStateView(strings: Strings(nil))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
        }
    }
}

struct EmptyStateView: View {
    let strings: Strings

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.title2)
                    .foregroundStyle(Palette.accent)
                Text("Schulpult").font(.headline)
                Text(strings.emptyBody)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 8)
            .padding(.horizontal, 6)
        }
    }
}

struct WatchProgressBar: View {
    let value: Double
    let color: Color

    var body: some View {
        let clamped = min(max(value, 0), 1)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.18))
                Capsule().fill(color).frame(width: max(clamped > 0 ? 6 : 0, geo.size.width * clamped))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

struct TimetableView: View {
    let payload: WatchPayload
    let now: Date

    var body: some View {
        let strings = Strings(payload.language)
        let state = payload.state(at: now)
        let today = Calendar.current.startOfDay(for: now)
        let listed = listedDays(state: state)
        let todayEntry = payload.days.first { Calendar.current.isDate($0.day, inSameDayAs: now) }
        let hadLessonsToday = todayEntry.map { !$0.lessons.isEmpty } ?? false
        let allCancelledToday = todayEntry.map { !$0.lessons.isEmpty && $0.allCancelled } ?? false

        ScrollView {
            VStack(spacing: 5) {
                HeroCard(state: state, strings: strings, now: now, allCancelledToday: allCancelledToday, hadLessonsToday: hadLessonsToday)
                ForEach(listed) { day in
                    let lessons = Calendar.current.startOfDay(for: day.day) == today
                        ? day.lessons.filter { $0.end > now }
                        : day.lessons
                    if !lessons.isEmpty {
                        Text(strings.dayLabel(day.day, now: now))
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(Palette.accent)
                            .padding(.top, 10)
                        ForEach(lessons) { lesson in
                            LessonRow(lesson: lesson, strings: strings, now: now)
                        }
                    }
                }
                if let exam = payload.exam, Calendar.current.startOfDay(for: exam.day) >= today {
                    InfoTile(
                        icon: "star.fill", color: Palette.exam, title: strings.nextExam,
                        value: "\(exam.sub) · \(strings.dayLabel(exam.day, now: now))"
                    )
                    .padding(.top, 6)
                }
                if let due = payload.due, Calendar.current.startOfDay(for: due.day) >= today {
                    InfoTile(
                        icon: "checklist", color: Palette.yellow, title: strings.nextDeadline,
                        value: "\(due.sub) · \(strings.dayLabel(due.day, now: now))"
                    )
                }
                if let absence = payload.abs {
                    InfoTile(
                        icon: absence.level >= 3 ? "exclamationmark.triangle.fill" : "calendar.badge.exclamationmark",
                        color: [Palette.ok, Palette.yellow, Palette.warning, Palette.cancelled][min(absence.level, 3)],
                        title: strings.absences,
                        value: "\(absence.hours) / \(absence.limit) h"
                    )
                }
                footer(strings: strings)
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 8)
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

    @ViewBuilder
    private func footer(strings: Strings) -> some View {
        let stale = now.timeIntervalSince(payload.generatedAt) > 36 * 3600
        VStack(spacing: 1) {
            if let profile = payload.profile, !profile.isEmpty {
                Text(profile).lineLimit(2)
            }
            Text(stale ? strings.staleHint : strings.fromPhone(updatedLabel(strings)))
                .foregroundStyle(stale ? Palette.changed : Palette.tertiary)
        }
        .font(.system(size: 11))
        .foregroundStyle(Palette.tertiary)
        .multilineTextAlignment(.center)
        .padding(.top, 8)
    }

    private func updatedLabel(_ strings: Strings) -> String {
        let at = payload.generatedAt
        return Calendar.current.isDate(at, inSameDayAs: now)
            ? strings.time(at)
            : "\(strings.shortDate(at)) \(strings.time(at))"
    }
}

struct HeroCard: View {
    let state: WatchPayload.Now
    let strings: Strings
    let now: Date
    var allCancelledToday = false
    var hadLessonsToday = false

    var body: some View {
        let content = describe()
        VStack(spacing: 3) {
            Text(content.label)
                .font(.system(size: 11, weight: .bold))
                .tracking(1.1)
                .foregroundStyle(content.color)
            Text(content.title)
                .font(.system(size: 36, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !content.detail.isEmpty {
                Text(content.detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(1)
            }
            if let progress = content.progress {
                WatchProgressBar(value: progress, color: content.color)
                    .padding(.top, 6)
            }
            if !content.timing.isEmpty {
                Text(content.timing)
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.86))
                    .padding(.top, 2)
            }
            if !content.thenText.isEmpty {
                Text(content.thenText)
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.tertiary)
                    .lineLimit(1)
                    .padding(.top, 1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 11)
        .padding(.horizontal, 12)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(content.color.opacity(0.42), lineWidth: 1.5))
    }

    private struct Content {
        var label: String
        var title: String
        var detail = ""
        var timing = ""
        var thenText = ""
        var progress: Double?
        var color = Palette.accent
    }

    private func describe() -> Content {
        if let current = state.current {
            let left = max(0, Int((current.end.timeIntervalSince(now) / 60).rounded(.up)))
            var thenText = ""
            if let next = state.next {
                let whenText = Calendar.current.isDate(next.start, inSameDayAs: now)
                    ? strings.time(next.start)
                    : strings.dayLabel(next.start, now: now)
                let parts = [next.sub, next.room ?? "", whenText].filter { !$0.isEmpty }.joined(separator: " · ")
                thenText = strings.thenLine(parts)
            }
            return Content(
                label: strings.now, title: current.sub, detail: current.place,
                timing: strings.minutesLeft(left), thenText: thenText, progress: current.progress(at: now),
                color: Palette.heroColor(for: current)
            )
        }
        if let next = state.next {
            let sameDay = Calendar.current.isDate(next.start, inSameDayAs: now)
            let minutes = max(0, Int((next.start.timeIntervalSince(now) / 60).rounded(.up)))
            return Content(
                label: sameDay ? strings.next : strings.dayLabel(next.start, now: now).uppercased(),
                title: next.sub, detail: next.place,
                timing: sameDay ? strings.inMinutes(minutes) : strings.startsAt(strings.time(next.start)),
                color: Palette.heroColor(for: next)
            )
        }
        if allCancelledToday {
            return Content(label: strings.today.uppercased(), title: strings.allCancelled, color: Palette.cancelled)
        }
        if hadLessonsToday {
            return Content(label: strings.today.uppercased(), title: strings.doneToday, color: Palette.ok)
        }
        return Content(label: strings.today.uppercased(), title: strings.noLessons)
    }
}

struct LessonRow: View {
    let lesson: WatchLesson
    let strings: Strings
    let now: Date

    var body: some View {
        let color = Palette.color(for: lesson)
        let current = lesson.isCurrent(at: now) && !lesson.isCancelled
        let status: String = {
            switch lesson.state {
            case .cancelled: return strings.cancelled
            case .exam: return strings.exam
            default: return ""
            }
        }()
        let second = [status, lesson.isCancelled ? "" : (lesson.room ?? "")]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")

        HStack(spacing: 7) {
            VStack(alignment: .leading, spacing: 0) {
                Text(strings.time(lesson.start)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                Text(strings.time(lesson.end)).font(.system(size: 10)).foregroundStyle(Palette.tertiary).monospacedDigit()
            }
            .frame(width: 38, alignment: .leading)
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3.5, height: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(lesson.sub)
                    .font(.system(size: 14, weight: .bold))
                    .strikethrough(lesson.isCancelled, color: Palette.cancelled)
                    .foregroundStyle(lesson.isCancelled ? Palette.tertiary : .white)
                    .lineLimit(1)
                if !second.isEmpty || !lesson.place.isEmpty {
                    Text(second.isEmpty ? lesson.place : second)
                        .font(.system(size: 11))
                        .foregroundStyle(lesson.isCancelled ? Palette.cancelled : color)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            if lesson.isCancelled {
                Image(systemName: "nosign")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Palette.cancelled)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(current ? Palette.surfaceHigh : Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(current ? color.opacity(0.6) : (lesson.isCancelled ? Palette.cancelled.opacity(0.45) : Color.clear), lineWidth: 1))
    }
}

struct InfoTile: View {
    let icon: String
    let color: Color
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 10)).foregroundStyle(Palette.tertiary)
                Text(value).font(.system(size: 13, weight: .bold)).foregroundStyle(color).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.surface))
    }
}
