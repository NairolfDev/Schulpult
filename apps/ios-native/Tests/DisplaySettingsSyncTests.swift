import Foundation
import XCTest
@testable import SchulpultContract

final class DisplaySettingsSyncTests: XCTestCase {
    /// Alle Felder von `UserSettings.toJson()` in Flutter (SPEC.md, Tabelle der Felder).
    private let flutterFields = ["themeMode", "languageCode", "accentColor", "subjectColorSource", "compactDensity", "defaultTimetableView", "mergeDoubleLessons",
                                 "dimPastLessons", "timeAxisMode", "showLegend", "preferLongTeacherNames", "startTab", "absenceThresholdHours", "excuseDeadlineDays",
                                 "backgroundSyncEnabled", "syncIntervalMinutes", "notifyCancellations", "notifySubstitutions", "notifyRoomChanges", "notifyNewExams",
                                 "gradePromptsEnabled", "corsProxyUrl", "checkForUpdates", "syncToWatch", "calendarSync", "homeCardOrder", "homeHiddenCards",
                                 "remindBriefing", "remindBriefingMinutes", "remindNextLesson", "remindNextLessonLead", "remindExams", "remindExamDays",
                                 "remindHomework", "remindTodos", "remindExcuse", "remindEveningMinutes", "liveLesson", "amoledDark", "accentHue", "appLock",
                                 "appLockMinutes", "reduceMotion", "haptics"]
    private let deviceOnly: Set<String> = ["appLock", "appLockMinutes", "corsProxyUrl", "syncToWatch", "calendarSync", "checkForUpdates", "backgroundSyncEnabled", "syncIntervalMinutes"]
    /// Laufen über den Sprach- und Fehlzeiten-Abgleich.
    private let elsewhere: Set<String> = ["languageCode", "absenceThresholdHours", "excuseDeadlineDays", "remindExcuse"]

    func testEveryFlutterFieldIsSyncedExceptDeviceSpecificOnes() {
        // `look` gibt es erst in den nativen Apps.
        let expected = Set(flutterFields).subtracting(deviceOnly).subtracting(elsewhere).union(["look"])
        XCTAssertEqual(Set(GeneralSettingsSync.keys), expected)
        XCTAssertEqual(GeneralSettingsSync.keys.count, Set(GeneralSettingsSync.keys).count, "keine Doppelten")
        XCTAssertTrue(deviceOnly.isDisjoint(with: GeneralSettingsSync.keys))
    }

    func testDefaultsMatchFlutter() {
        let wire = GeneralSettingsSync.wire([:])
        XCTAssertEqual(wire["themeMode"], "\"system\"")
        XCTAssertEqual(wire["accentColor"], "\"blue\"")
        XCTAssertEqual(wire["look"], "\"linie\"")
        XCTAssertEqual(wire["subjectColorSource"], "\"units\"")
        XCTAssertEqual(wire["defaultTimetableView"], "\"week\"")
        XCTAssertEqual(wire["timeAxisMode"], "\"time\"")
        XCTAssertEqual(wire["startTab"], "\"/home\"")
        XCTAssertEqual(wire["mergeDoubleLessons"], "true")
        XCTAssertEqual(wire["compactDensity"], "false")
        XCTAssertEqual(wire["haptics"], "true")
        XCTAssertEqual(wire["accentHue"], "221")
        XCTAssertEqual(wire["notifyNewExams"], "true")
    }

    func testRemoteChoicesAreValidated() {
        let entries: [String: LanguageSync.Entry] = [
            "themeMode": .init(timestamp: 5, value: "\"dark\""),
            "accentColor": .init(timestamp: 5, value: "\"purple\""),
            "startTab": .init(timestamp: 5, value: "\"/grades\""),
            "defaultTimetableView": .init(timestamp: 5, value: "day"),
            "timeAxisMode": .init(timestamp: 5, value: "\"periods\""),
            "accentHue": .init(timestamp: 5, value: "999"),
            "haptics": .init(timestamp: 5, value: "false"),
        ]
        var local = GeneralSettingsSync.wire([:])
        local["accentColor"] = "\"teal\""
        local["defaultTimetableView"] = "\"day\""
        let result = GeneralSettingsSync.settings(from: entries, fallback: local)
        XCTAssertEqual(result["themeMode"], "\"dark\"")
        XCTAssertEqual(result["accentColor"], "\"teal\"", "unbekannter Wert: lokal bleibt")
        XCTAssertEqual(result["startTab"], "\"/grades\"")
        XCTAssertEqual(result["defaultTimetableView"], "\"day\"", "kein JSON-Text: lokal bleibt")
        XCTAssertEqual(result["timeAxisMode"], "\"periods\"")
        XCTAssertEqual(result["accentHue"], "359")
        XCTAssertEqual(result["haptics"], "false")
    }

    func testLookIsSyncedLikeThemeModeAndUnknownKeepsLocal() throws {
        func applied(_ value: String?, local: String) -> String? {
            var values = GeneralSettingsSync.wire([:])
            values["look"] = local
            let entry = LanguageSync.Entry(timestamp: 5, value: value)
            return GeneralSettingsSync.settings(from: ["look": entry], fallback: values)["look"]
        }
        XCTAssertEqual(applied("\"block\"", local: "\"heft\""), "\"block\"")
        XCTAssertEqual(applied("\"purple\"", local: "\"heft\""), "\"heft\"")
        XCTAssertEqual(applied("block", local: "\"heft\""), "\"heft\"", "kein JSON-Text")
        XCTAssertEqual(applied(nil, local: "\"heft\""), "\"heft\"")
        XCTAssertEqual(applied("\"purple\"", local: "\"units\""), "\"linie\"")

        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        GeneralSettingsStore.apply(["look": "\"heft\""], to: defaults)
        XCTAssertEqual(defaults.string(forKey: "look"), "heft")
        GeneralSettingsStore.apply(["look": "\"purple\""], to: defaults)
        XCTAssertEqual(defaults.string(forKey: "look"), "heft")
        XCTAssertNil(defaults.object(forKey: "lookChosen"), "ob die Auswahl schon kam, bleibt auf dem Gerät")
        XCTAssertFalse(GeneralSettingsSync.keys.contains("lookChosen"))
    }

    func testFlutterDocumentIsReadAndOnlyChangedValuesAreWritten() throws {
        let document: [String: Any] = ["updateTime": "2026-12-01T10:00:00Z", "fields": [
            "themeMode": ["mapValue": ["fields": ["t": ["integerValue": "100"], "v": ["stringValue": "\"dark\""]]]],
            "startTab": ["mapValue": ["fields": ["t": ["integerValue": "100"], "v": ["stringValue": "\"/tasks\""]]]],
            "appLock": ["mapValue": ["fields": ["t": ["integerValue": "100"], "v": ["stringValue": "true"]]]],
        ]]
        let remote = GeneralSettingsSync.read(document: document)
        XCTAssertEqual(Set(remote.keys), ["themeMode", "startTab"])
        var state = GeneralSettingsSync.State()
        _ = state.prepare(GeneralSettingsSync.wire([:]), now: 1)
        let applied = state.finish(remote, fallback: GeneralSettingsSync.wire([:]))
        XCTAssertEqual(applied["themeMode"], "\"dark\"")
        var edited = applied
        edited["startTab"] = "\"/timetable\""
        let mine = state.prepare(edited, now: 500)
        let changes = GeneralSettingsSync.changes(merged: GeneralSettingsSync.merge(local: mine, remote: remote), remote: remote)
        XCTAssertEqual(changes["startTab"], .init(timestamp: 500, value: "\"/timetable\""))
        XCTAssertNil(changes["themeMode"])
        let request = try XCTUnwrap(SettingsWire.commit(name: "settings", document: document, changes: changes))
        let write = try XCTUnwrap((request["writes"] as? [[String: Any]])?.first)
        let fields = try XCTUnwrap((write["update"] as? [String: Any])?["fields"] as? [String: Any])
        let startTab = try XCTUnwrap(fields["startTab"] as? [String: Any])
        let value = (((startTab["mapValue"] as? [String: Any])?["fields"] as? [String: Any])?["v"] as? [String: Any])?["stringValue"] as? String
        XCTAssertEqual(value, "\"/timetable\"", "Schrägstrich unmaskiert wie bei Dart")
    }

    func testStoreKeepsPlainTextLocallyAndQuotesOnTheWire() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("dark", forKey: "themeMode")
        defaults.set("/grades", forKey: "startTab")
        defaults.set("bogus", forKey: "timeAxisMode")
        let read = GeneralSettingsStore.read(defaults)
        XCTAssertEqual(read["themeMode"], "\"dark\"")
        XCTAssertEqual(read["startTab"], "\"/grades\"")
        XCTAssertEqual(read["timeAxisMode"], "\"time\"")
        GeneralSettingsStore.apply(["themeMode": "\"light\"", "startTab": "\"/nope\"", "compactDensity": "true", "accentHue": "12"], to: defaults)
        XCTAssertEqual(defaults.string(forKey: "themeMode"), "light")
        XCTAssertEqual(defaults.string(forKey: "startTab"), "/grades", "ungültig: unverändert")
        XCTAssertEqual(defaults.object(forKey: "compactDensity") as? Bool, true)
        XCTAssertEqual(defaults.object(forKey: "accentHue") as? Int, 12)
    }
}

final class StartTabTests: XCTestCase {
    func testEveryFlutterStartTabHasANativeTabAndTitle() {
        XCTAssertEqual(StartTab.ids, ["/home", "/timetable", "/grades", "/absences", "/tasks", "/messages", "/filter"])
        XCTAssertEqual(StartTab.ids.map { StartTab.tag(for: $0) }, [5, 0, 3, 2, 3, 2, 0])
        XCTAssertEqual(StartTab.tag(for: nil), 5)
        XCTAssertEqual(StartTab.tag(for: "/unbekannt"), 5)
        for id in StartTab.ids {
            XCTAssertFalse(StartTab.title(id, "de").isEmpty)
            XCTAssertFalse(StartTab.title(id, "en").isEmpty)
        }
        XCTAssertEqual(StartTab.title("/tasks", "de"), "Planer")
        XCTAssertEqual(StartTab.title("/absences", "en"), "Absences")
    }

    func testStartTabComesFirstSoItIsNotHiddenUnderMore() {
        XCTAssertEqual(StartTab.order(first: 5), [5, 0, 1, 2, 3, 4])
        XCTAssertEqual(StartTab.order(first: 3), [3, 5, 0, 1, 2, 4])
        XCTAssertEqual(StartTab.order(first: 99), StartTab.defaultOrder)
        for tab in StartTab.defaultOrder { XCTAssertEqual(Set(StartTab.order(first: tab)), Set(StartTab.defaultOrder)); XCTAssertEqual(StartTab.order(first: tab).first, tab) }
        for id in StartTab.ids { XCTAssertLessThan(StartTab.order(first: StartTab.tag(for: id)).firstIndex(of: StartTab.tag(for: id)) ?? 99, 4) }
    }
}
