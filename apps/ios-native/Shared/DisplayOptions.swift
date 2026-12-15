import Foundation

/// Wirkung der gesyncten Anzeige-Einstellungen (Flutter `UserSettings`): Doppelstunden, Zeitachse, vergangene Stunden, Akzentfarbe.
enum DisplayOptions {
    /// Akzentfarben wie Flutter `AccentPalette` (hell, dunkel) als RGB-Hexwerte. `system` und Unbekanntes ergeben `nil` (Systemfarbe).
    private static let accents: [String: (light: UInt32, dark: UInt32)] = [
        "blue": (0x2563EB, 0x60A5FA), "teal": (0x0D9488, 0x2DD4BF), "green": (0x16A34A, 0x4ADE80),
        "orange": (0xEA580C, 0xFB923C), "pink": (0xDB2777, 0xF472B6),
    ]

    static func accent(_ key: String, dark: Bool) -> UInt32? {
        accents[key].map { dark ? $0.dark : $0.light }
    }

    private static func minutes(_ time: Int) -> Int { time / 100 * 60 + time % 100 }

    /// Fasst aufeinanderfolgende Stunden mit gleichem Fach, Raum, Lehrer und Status zusammen (Lücke 0 bis `maxGap` Minuten, wie Flutter
    /// `mergeConsecutiveLessons`). Aus. sortiert nur nach Tag und Beginn.
    static func merge(_ lessons: [SchoolLesson], enabled: Bool, maxGap: Int = 15) -> [SchoolLesson] {
        let sorted = lessons.sorted { ($0.date, $0.startTime, $0.endTime, $0.id) < ($1.date, $1.startTime, $1.endTime, $1.id) }
        guard enabled else { return sorted }
        var result: [SchoolLesson] = []
        for lesson in sorted {
            var merged = false
            for index in result.indices.reversed() {
                let block = result[index]
                if block.date != lesson.date { break }
                let gap = minutes(lesson.startTime) - minutes(block.endTime)
                guard (0...maxGap).contains(gap), block.subject == lesson.subject, block.room == lesson.room,
                      block.teacher == lesson.teacher, block.code == lesson.code else { continue }
                result[index] = SchoolLesson(id: block.id, date: block.date, startTime: block.startTime, endTime: lesson.endTime,
                                             subject: block.subject, room: block.room, teacher: block.teacher, code: block.code,
                                             teacherLong: block.teacherLong)
                merged = true
                break
            }
            if !merged { result.append(lesson) }
        }
        return result
    }

    /// Stundenbezeichnung der Zeitachse „Stunden“: `3` oder `3–4` bei Doppelstunden; `nil` ohne passendes Zeitraster.
    static func periodLabel(_ lesson: SchoolLesson, grid: [TimegridSlot]) -> String? {
        let start = minutes(lesson.startTime), end = minutes(lesson.endTime)
        guard let first = grid.firstIndex(where: { $0.start <= start && start < $0.end }) else { return nil }
        let last = grid.lastIndex(where: { $0.start < end && end <= $0.end }) ?? first
        return last > first ? "\(first + 1)–\(last + 1)" : "\(first + 1)"
    }

    /// Ob die Stunde schon vorbei ist („Vergangene Stunden abdunkeln“). `today` ist yyyymmdd, `time` HHMM.
    static func isPast(_ lesson: SchoolLesson, today: Int, time: Int) -> Bool {
        lesson.date < today || (lesson.date == today && lesson.endTime <= time)
    }
}

extension DisplayOptions {
    /// Lehrkraft der Stunde; mit `long` der Langname, falls vorhanden (Flutter `formatEntities`).
    static func teacher(_ lesson: SchoolLesson, long: Bool) -> String {
        long ? (lesson.teacherLong.flatMap { $0.isEmpty ? nil : $0 } ?? lesson.teacher) : lesson.teacher
    }

    /// Animationsfrei, wenn der App-Schalter `reduceMotion` oder die Systemeinstellung aktiv ist.
    static func motionReduced(setting: Bool, system: Bool) -> Bool { setting || system }

    /// Reines Schwarz nur im dunklen Modus mit `amoledDark`.
    static func usesAmoled(setting: Bool, dark: Bool) -> Bool { setting && dark }
}
