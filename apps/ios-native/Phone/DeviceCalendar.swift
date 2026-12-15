import EventKit
import Foundation
import UIKit

/// Schulpults eigener Kalender auf dem Gerät (EventKit). Schreibt nur nach Erlaubnis des Nutzers und nur in den eigenen Kalender.
@MainActor
final class DeviceCalendar {
    static let shared = DeviceCalendar()
    private let store = EKEventStore()
    private let defaults = UserDefaults.standard
    private let calendarKey = "calendar_sync_id"
    private var running = false

    private func stateKey(_ profile: String) -> String { "calendar_sync_state_\(profile)" }

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func requestAccess() async -> Bool {
        if hasAccess { return true }
        return (try? await store.requestFullAccessToEvents()) ?? false
    }

    /// Schreibt den Stand des Profils in den Kalender. Wirft nie: der Kalender darf den Abgleich nicht stören.
    func sync(profile: String, desired: [CalendarEntry], now: Date, german: Bool, lessonDays: Set<Int>) async {
        guard hasAccess, !running else { return }
        running = true
        defer { running = false }
        guard let calendarID = ensureCalendar() else { return }
        let tracked = (defaults.data(forKey: stateKey(profile)).flatMap { try? JSONDecoder().decode([String: TrackedCalendarEntry].self, from: $0) }) ?? [:]
        let next = await CalendarSync.sync(desired: desired, tracked: tracked, now: now, german: german, lessonDays: lessonDays) { [self] entry, id in
            try await upsert(entry, calendarID: calendarID, id: id)
        }
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: stateKey(profile)) }
    }

    /// Beim Ausschalten verschwindet der Kalender samt Einträgen.
    func remove() {
        if let id = defaults.string(forKey: calendarKey), hasAccess, let calendar = store.calendar(withIdentifier: id) {
            try? store.removeCalendar(calendar, commit: true)
        }
        defaults.removeObject(forKey: calendarKey)
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("calendar_sync_state_") { defaults.removeObject(forKey: key) }
    }

    private func ensureCalendar() -> String? {
        let stored = defaults.string(forKey: calendarKey)
        if let stored, store.calendar(withIdentifier: stored) != nil { return stored }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = "Schulpult"
        calendar.cgColor = UIColor(red: 37 / 255, green: 99 / 255, blue: 235 / 255, alpha: 1).cgColor
        guard let source = store.sources.first(where: { $0.sourceType == .local }) ?? store.defaultCalendarForNewEvents?.source else { return nil }
        calendar.source = source
        do { try store.saveCalendar(calendar, commit: true) } catch { return nil }
        // Ein neuer Kalender: Was verfolgt wurde, lag im alten.
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("calendar_sync_state_") { defaults.removeObject(forKey: key) }
        defaults.set(calendar.calendarIdentifier, forKey: calendarKey)
        return calendar.calendarIdentifier
    }

    /// Legt an (`id == nil`) oder aktualisiert; `nil`, wenn der Eintrag nicht mehr im Schulpult-Kalender liegt (Nutzer hat ihn gelöscht).
    private func upsert(_ entry: CalendarEntry, calendarID: String, id: String?) throws -> String? {
        let event: EKEvent
        if let id {
            guard let existing = store.event(withIdentifier: id), existing.calendar?.calendarIdentifier == calendarID else { return nil }
            event = existing
        } else {
            guard let calendar = store.calendar(withIdentifier: calendarID) else { return nil }
            event = EKEvent(eventStore: store)
            event.calendar = calendar
        }
        event.title = entry.title
        event.notes = entry.details
        event.location = entry.location.isEmpty ? nil : entry.location
        event.isAllDay = entry.allDay
        event.startDate = entry.start
        // Ganztägig ist das Ende bei EventKit der letzte Tag, nicht der Folgetag.
        event.endDate = entry.allDay ? max(entry.start, entry.end.addingTimeInterval(-1)) : entry.end
        for alarm in event.alarms ?? [] { event.removeAlarm(alarm) }
        if let minutes = entry.alarmMinutes { event.addAlarm(EKAlarm(relativeOffset: -TimeInterval(minutes * 60))) }
        try store.save(event, span: .thisEvent, commit: true)
        return event.eventIdentifier
    }
}
