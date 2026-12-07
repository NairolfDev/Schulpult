import SwiftUI

enum Palette {
    static let surface = Color(red: 0.086, green: 0.102, blue: 0.149)
    static let surfaceHigh = Color(red: 0.133, green: 0.157, blue: 0.224)
    static let accent = Color(red: 0.647, green: 0.706, blue: 0.988)
    static let secondary = Color(red: 0.635, green: 0.659, blue: 0.729)
    static let tertiary = Color(red: 0.431, green: 0.455, blue: 0.533)
    static let cancelled = Color(red: 0.973, green: 0.443, blue: 0.443)
    static let changed = Color(red: 0.984, green: 0.749, blue: 0.141)
    static let exam = Color(red: 0.957, green: 0.447, blue: 0.714)
    static let ok = Color(red: 0.290, green: 0.871, blue: 0.502)
    static let warning = Color(red: 0.984, green: 0.573, blue: 0.235)

    static func argb(_ value: Int64?) -> Color {
        guard let value else { return accent }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    static func color(for lesson: WatchLesson) -> Color {
        switch lesson.state {
        case .cancelled: return cancelled
        case .exam: return exam
        case .changed: return changed
        default: return argb(lesson.c)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: SessionStore

    var body: some View {
        TimelineView(.periodic(from: .now, by: 20)) { context in
            if let payload = store.payload {
                TimetableView(payload: payload, now: context.date)
            } else {
                EmptyStateView(strings: Strings(nil))
            }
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
        }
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

        ScrollView {
            VStack(spacing: 4) {
                HeroCard(state: state, strings: strings, now: now)
                ForEach(listed) { day in
                    let lessons = Calendar.current.startOfDay(for: day.day) == today
                        ? day.lessons.filter { $0.end > now }
                        : day.lessons
                    if !lessons.isEmpty {
                        Text(strings.dayLabel(day.day, now: now))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Palette.accent)
                            .padding(.top, 8)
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
                        icon: "checklist", color: Palette.changed, title: strings.nextDeadline,
                        value: "\(due.sub) · \(strings.dayLabel(due.day, now: now))"
                    )
                }
                if let absence = payload.abs {
                    InfoTile(
                        icon: absence.level >= 3 ? "exclamationmark.triangle.fill" : "calendar.badge.exclamationmark",
                        color: [Palette.ok, Palette.changed, Palette.warning, Palette.cancelled][min(absence.level, 3)],
                        title: strings.absences,
                        value: "\(absence.hours) / \(absence.limit) h"
                    )
                }
                footer(strings: strings)
            }
        }
    }

    private func listedDays(state: WatchPayload.Now) -> [WatchDay] {
        var result: [WatchDay] = []
        if let first = state.day { result.append(first) }
        for day in payload.days(from: now) where state.day == nil || day.date > state.day!.date {
            result.append(day)
        }
        return Array(result.prefix(4))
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

    var body: some View {
        let content = describe()
        VStack(spacing: 2) {
            Text(content.label)
                .font(.system(size: 11, weight: .bold))
                .tracking(1)
                .foregroundStyle(content.color)
            Text(content.title)
                .font(.system(size: 22, weight: .heavy))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if !content.detail.isEmpty {
                Text(content.detail)
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(1)
            }
            if let progress = content.progress {
                ProgressView(value: progress)
                    .tint(content.color)
                    .padding(.top, 4)
            }
            if !content.timing.isEmpty {
                Text(content.timing)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Palette.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(RoundedRectangle(cornerRadius: 18).fill(Palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(content.color.opacity(0.35)))
    }

    private struct Content {
        var label: String
        var title: String
        var detail = ""
        var timing = ""
        var progress: Double?
        var color = Palette.accent
    }

    private func describe() -> Content {
        if let current = state.current {
            let left = Int((current.end.timeIntervalSince(now) / 60).rounded(.up))
            return Content(
                label: strings.now, title: current.sub, detail: current.place,
                timing: strings.minutesLeft(left), progress: current.progress(at: now),
                color: Palette.color(for: current)
            )
        }
        if let next = state.next {
            let sameDay = Calendar.current.isDate(next.start, inSameDayAs: now)
            let minutes = Int((next.start.timeIntervalSince(now) / 60).rounded(.up))
            return Content(
                label: sameDay ? strings.next : strings.dayLabel(next.start, now: now).uppercased(),
                title: next.sub, detail: next.place,
                timing: sameDay ? strings.inMinutes(minutes) : strings.startsAt(strings.time(next.start)),
                color: Palette.color(for: next)
            )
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

        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text(strings.time(lesson.start)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
                Text(strings.time(lesson.end)).font(.system(size: 10)).foregroundStyle(Palette.tertiary).monospacedDigit()
            }
            .frame(width: 38, alignment: .leading)
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3, height: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(lesson.sub)
                    .font(.system(size: 14, weight: .bold))
                    .strikethrough(lesson.isCancelled, color: Palette.cancelled)
                    .foregroundStyle(lesson.isCancelled ? Palette.tertiary : .white)
                    .lineLimit(1)
                if !second.isEmpty || !lesson.place.isEmpty {
                    Text(second.isEmpty ? lesson.place : second)
                        .font(.system(size: 11))
                        .foregroundStyle(!status.isEmpty || lesson.state == .changed ? color : Palette.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 12).fill(current ? Palette.surfaceHigh : Palette.surface))
    }
}

struct InfoTile: View {
    let icon: String
    let color: Color
    let title: String
    let value: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 10)).foregroundStyle(Palette.tertiary)
                Text(value).font(.system(size: 13, weight: .bold)).foregroundStyle(color).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.surface))
    }
}
