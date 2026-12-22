import Foundation

/// Fristen je Datenart; muss `spec/fixtures/cache_policy.json` entsprechen.
enum CachePolicy: String, CaseIterable, Sendable {
    case timetable, school, eduvidual, master, foreign

    static let maxParallel = 4
    static let weeksBefore = 1
    static let weeksAfter = 4
    static let keepWeeks = 12

    /// So lange gilt ein Stand als frisch und wird beim Öffnen nicht neu geladen.
    var freshMinutes: Int {
        switch self {
        case .timetable, .school: return 5
        case .eduvidual, .foreign: return 15
        case .master: return 7 * 24 * 60
        }
    }

    /// Frist beim Vorausladen im Hintergrund; `nil`: wird nie vorausgeladen.
    var prefetchMinutes: Int? {
        switch self {
        case .timetable, .eduvidual: return 360
        case .school: return 5
        case .master: return 7 * 24 * 60
        case .foreign: return nil
        }
    }

    /// Ein Eintrag aus der Zukunft (verstellte Geräteuhr) ist nie frisch.
    func isFresh(savedAt: Date, now: Date, prefetch: Bool = false) -> Bool {
        let age = now.timeIntervalSince(savedAt)
        let minutes = prefetch ? prefetchMinutes ?? freshMinutes : freshMinutes
        return age >= 0 && age < Double(minutes * 60)
    }
}

/// Warum ein Abruf scheiterte. Beides ändert nie den gespeicherten Stand.
enum LoadFailure: String, Error, Equatable, Sendable {
    case network, forbidden
}

/// Was eine Ansicht zeigt.
enum LoadState: Equatable, Sendable {
    case firstLoad, failed, forbidden, content, contentStale

    static func of(saved: Bool, loading: Bool, failure: LoadFailure?) -> LoadState {
        if failure == .forbidden { return .forbidden }
        if saved { return failure == nil ? .content : .contentStale }
        return loading || failure == nil ? .firstLoad : .failed
    }
}

/// Dateien vorausladen; Einstellung je Gerät, nie im Sync.
enum FilePrefetch: String, CaseIterable, Sendable {
    case wifi, always, off

    static let settingKey = "filePrefetch"
    static let limitKey = "filePrefetchLimitMb"
    static let standard = FilePrefetch.wifi
    static let standardLimitMb = 500

    /// `metered`: mobiles Netz oder persönlicher Hotspot.
    func allows(metered: Bool) -> Bool { self == .always || (self == .wifi && !metered) }
}
