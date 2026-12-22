import Foundation

/// Verteilt gleichzeitige Stunden eines Tages auf Spuren nebeneinander.
enum WeekLanes {
    static func layout(_ dayLessons: [SchoolLesson]) -> [(lesson: SchoolLesson, lane: Int, lanes: Int)] {
        let sorted = dayLessons.sorted { ($0.startTime, $0.endTime, $0.subject) < ($1.startTime, $1.endTime, $1.subject) }
        var clusters: [[SchoolLesson]] = []
        var clusterEnd = -1
        for lesson in sorted {
            let s = DisplayOptions.minutes(lesson.startTime)
            let e = DisplayOptions.minutes(lesson.endTime)
            if clusters.isEmpty || s >= clusterEnd {
                clusters.append([lesson])
                clusterEnd = e
            } else {
                clusters[clusters.count - 1].append(lesson)
                clusterEnd = max(clusterEnd, e)
            }
        }
        var result: [(lesson: SchoolLesson, lane: Int, lanes: Int)] = []
        for cluster in clusters {
            var laneEnds: [Int] = []
            var assigned: [(SchoolLesson, Int)] = []
            for lesson in cluster {
                let s = DisplayOptions.minutes(lesson.startTime)
                let e = DisplayOptions.minutes(lesson.endTime)
                if let reuse = laneEnds.firstIndex(where: { $0 <= s }) {
                    laneEnds[reuse] = e
                    assigned.append((lesson, reuse))
                } else {
                    laneEnds.append(e)
                    assigned.append((lesson, laneEnds.count - 1))
                }
            }
            let total = max(laneEnds.count, 1)
            for (lesson, lane) in assigned { result.append((lesson, lane, total)) }
        }
        return result
    }

    /// So viele Stunden stehen in dieser Woche höchstens nebeneinander.
    static func most(_ lessons: [SchoolLesson]) -> Int {
        Dictionary(grouping: lessons, by: \.date).values.flatMap { layout($0).map { $0.lanes } }.max() ?? 1
    }
}
