import EventKit
import Flutter
import QuickLook
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Reminders also show (and can be tapped) while Schulpult is in the foreground.
    UNUserNotificationCenter.current().delegate = self as? UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SchulpultCalendar") as FlutterPluginRegistrar? {
      CalendarBridge.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "SchulpultFiles") as FlutterPluginRegistrar? {
      FilesBridge.register(with: registrar)
    }
  }
}

/// Channel `schulpult/files`: shows downloaded course files with Quick Look
/// (share and "open in" included). `no_app` if Quick Look cannot show it.
final class FilesBridge: NSObject, FlutterPlugin, QLPreviewControllerDataSource {
  private var file: NSURL?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "schulpult/files", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(FilesBridge(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "open", let path = (call.arguments as? [String: Any])?["path"] as? String else {
      return result(FlutterMethodNotImplemented)
    }
    let item = NSURL(fileURLWithPath: path)
    guard QLPreviewController.canPreview(item) else {
      return result(FlutterError(code: "no_app", message: "Quick Look cannot show this file", details: nil))
    }
    guard let top = FilesBridge.topController() else {
      return result(FlutterError(code: "denied", message: "No window to show the file in", details: nil))
    }
    file = item
    let preview = QLPreviewController()
    preview.dataSource = self
    top.present(preview, animated: true)
    result(nil)
  }

  func numberOfPreviewItems(in controller: QLPreviewController) -> Int { file == nil ? 0 : 1 }

  func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { file! }

  private static func topController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .first { $0.activationState == .foregroundActive }
    var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
  }
}

// ponytail: lives here because this file is already in the Runner target
// (a new file would need an Xcode project edit).
/// Channel `schulpult/calendar`: Schulpult's own calendar via EventKit. Only
/// events in that calendar are ever written; nothing else is read.
final class CalendarBridge: NSObject, FlutterPlugin {
  private let store = EKEventStore()

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "schulpult/calendar", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(CalendarBridge(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "hasAccess": result(hasAccess())
    case "requestAccess": requestAccess(result)
    case "ensureCalendar": run(result) { try self.ensureCalendar(name: args["name"] as? String ?? "Schulpult", id: args["id"] as? String) }
    case "upsert": run(result) { try self.upsert(args) }
    case "deleteCalendar": run(result) { try self.deleteCalendar(id: args["id"] as? String ?? "") }
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func run(_ result: FlutterResult, _ body: () throws -> Any?) {
    do {
      result(try body())
    } catch {
      result(FlutterError(code: "calendar", message: error.localizedDescription, details: nil))
    }
  }

  private func failure(_ message: String) -> NSError {
    NSError(domain: "calendar", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
  }

  private func hasAccess() -> Bool {
    let status = EKEventStore.authorizationStatus(for: .event)
    if #available(iOS 17.0, *) { return status == .fullAccess }
    return status == .authorized
  }

  private func requestAccess(_ result: @escaping FlutterResult) {
    let done: (Bool, Error?) -> Void = { granted, _ in DispatchQueue.main.async { result(granted) } }
    if #available(iOS 17.0, *) {
      store.requestFullAccessToEvents(completion: done)
    } else {
      store.requestAccess(to: .event, completion: done)
    }
  }

  private func ensureCalendar(name: String, id: String?) throws -> String {
    if let id = id, let existing = store.calendar(withIdentifier: id) { return existing.calendarIdentifier }
    // The default account first (usually iCloud, so it shows on all devices), else on this device only.
    var sources: [EKSource] = []
    if let preferred = store.defaultCalendarForNewEvents?.source { sources.append(preferred) }
    sources += store.sources.filter { $0.sourceType == .local }
    for source in sources {
      let calendar = EKCalendar(for: .event, eventStore: store)
      calendar.title = name
      calendar.cgColor = UIColor.systemBlue.cgColor
      calendar.source = source
      if (try? store.saveCalendar(calendar, commit: true)) != nil { return calendar.calendarIdentifier }
    }
    throw failure("Kalender konnte nicht angelegt werden")
  }

  /// Returns the event id, or nil if the event to update is gone (deleted by the user).
  private func upsert(_ a: [String: Any]) throws -> Any? {
    guard let calendar = store.calendar(withIdentifier: a["calendarId"] as? String ?? "") else {
      throw failure("Kalender fehlt")
    }
    let event: EKEvent
    if let id = a["id"] as? String {
      guard let existing = store.event(withIdentifier: id), existing.calendar.calendarIdentifier == calendar.calendarIdentifier else {
        return nil
      }
      event = existing
    } else {
      event = EKEvent(eventStore: store)
      event.calendar = calendar
    }
    let allDay = a["allDay"] as? Bool ?? false
    event.title = a["title"] as? String
    event.notes = a["description"] as? String
    event.location = a["location"] as? String
    event.isAllDay = allDay
    event.startDate = Date(timeIntervalSince1970: ((a["start"] as? NSNumber)?.doubleValue ?? 0) / 1000)
    // EventKit's all-day end is the last day itself, not the day after.
    event.endDate = allDay ? event.startDate : Date(timeIntervalSince1970: ((a["end"] as? NSNumber)?.doubleValue ?? 0) / 1000)
    if let minutes = a["alarmMinutes"] as? Int {
      event.alarms = [EKAlarm(relativeOffset: TimeInterval(-60 * minutes))]
    } else {
      event.alarms = nil
    }
    try store.save(event, span: .thisEvent, commit: true)
    return event.eventIdentifier
  }

  private func deleteCalendar(id: String) throws -> Any? {
    if let calendar = store.calendar(withIdentifier: id) {
      try store.removeCalendar(calendar, commit: true)
    }
    return nil
  }
}
