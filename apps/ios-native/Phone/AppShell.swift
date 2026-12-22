import SwiftUI

/// Ziele der App. Handy: Start, Plan, Aufgaben, Noten, Mehr. Breit: Seitenleiste.
enum AppDest: Hashable {
    case home, plan, tasks, grades, more, absences, filter, planner, messages, courses, settings

    /// Alte Reiternummern (Startkarten, Suche): 0 Plan, 1 Kurse, 2/6 Aufgaben, 3 Planer, 4 Einstellungen, 5 Start, 7 Noten, 9 Fehlzeiten, 10 Suche & Räume, 11 Nachrichten.
    init(tag: Int) {
        switch tag {
        case 0: self = .plan
        case 1: self = .courses
        case 2, 6: self = .tasks
        case 3: self = .planner
        case 4: self = .settings
        case 7: self = .grades
        case 9: self = .absences
        case 10: self = .filter
        case 11: self = .messages
        default: self = .home
        }
    }

    init(startTab id: String) {
        switch id {
        case "/timetable": self = .plan
        case "/grades": self = .grades
        case "/absences": self = .absences
        case "/tasks": self = .tasks
        case "/messages": self = .messages
        case "/filter": self = .filter
        default: self = .home
        }
    }

    /// Reiter der Handy-Leiste, unter dem das Ziel liegt.
    var phoneTab: AppDest {
        switch self {
        case .home, .plan, .tasks, .grades: return self
        default: return .more
        }
    }

    var isMoreItem: Bool { phoneTab == .more && self != .more }

    func title(_ language: String) -> String {
        let en = language == "en"
        switch self {
        case .home: return en ? "Home" : "Start"
        case .plan: return en ? "Timetable" : "Plan"
        case .tasks: return en ? "Tasks" : "Aufgaben"
        case .grades: return en ? "Grades" : "Noten"
        case .more: return en ? "More" : "Mehr"
        case .absences: return en ? "Absences" : "Fehlzeiten"
        case .filter: return en ? "Search & rooms" : "Suche & Räume"
        case .planner: return en ? "Planner" : "Planer"
        case .messages: return en ? "Messages" : "Nachrichten"
        case .courses: return en ? "Courses" : "Kurse"
        case .settings: return en ? "Settings" : "Einstellungen"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "square.grid.2x2"
        case .plan: return "calendar.day.timeline.left"
        case .tasks: return "checklist"
        case .grades: return "graduationcap"
        case .more: return "line.3.horizontal"
        case .absences: return "calendar.badge.exclamationmark"
        case .filter: return "magnifyingglass.circle"
        case .planner: return "list.clipboard"
        case .messages: return "envelope"
        case .courses: return "books.vertical"
        case .settings: return "gearshape"
        }
    }

    /// Reihenfolge der Seitenleiste auf Tablet und Desktop.
    static let sidebar: [AppDest] = [.home, .plan, .tasks, .grades, .absences, .filter, .planner, .messages, .courses]
    /// Einträge unter „Mehr“ auf dem Handy.
    static let moreItems: [AppDest] = [.absences, .messages, .filter, .planner, .courses, .settings]
}

/// Mehr-Reiter: Karten mit Fehlzeiten, Nachrichten, Suche & Räume, Planer, Kurse, Einstellungen und Profil.
struct MoreTab<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    @Binding var target: AppDest
    let language: String
    let username: String
    let school: String
    let unread: Int
    @ViewBuilder let content: (AppDest) -> Content
    @State private var path: [AppDest] = []

    private var dark: Bool { colorScheme == .dark }
    private var surface: Color { Theme.surface(dark: dark, amoled: appearance.amoled) }
    private var border: Color { Theme.border(dark: dark, amoled: appearance.amoled) }
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: dark) }

    private func tileColor(_ item: AppDest) -> Color {
        switch item {
        case .absences: return Theme.roomChange
        case .messages: return accent
        case .filter: return Theme.teal
        case .planner: return Theme.homework
        case .courses: return Theme.success
        case .settings: return Theme.textSecondary
        default: return accent
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    ScreenHeader(title: AppDest.more.title(language), subtitle: nil)
                    NavigationLink(value: AppDest.settings) {
                        HStack(spacing: 14) {
                            AvatarCircle(name: username, size: 52)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(username).font(.headline).foregroundStyle(Theme.textPrimary)
                                Text(school).font(.subheadline).foregroundStyle(Theme.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                        }.frame(maxWidth: .infinity).schulpultCard().contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    VStack(spacing: 0) {
                        ForEach(Array(AppDest.moreItems.enumerated()), id: \.element) { index, item in
                            NavigationLink(value: item) {
                                HStack(spacing: 14) {
                                    IconTile(symbol: item.symbol, color: tileColor(item))
                                    Text(item.title(language)).font(.headline).foregroundStyle(Theme.textPrimary)
                                    Spacer()
                                    if item == .messages, unread > 0 {
                                        Text("\(unread)").font(.caption.weight(.bold)).foregroundStyle(.white)
                                            .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(Theme.cancelled))
                                    }
                                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                                }.padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            if index < AppDest.moreItems.count - 1 { Divider().overlay(border).padding(.leading, 66) }
                        }
                    }.background(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).fill(surface))
                        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).stroke(border, lineWidth: 1))
                }.padding(Theme.pagePadding)
            }
            .canvasBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppDest.self) { item in
                content(item)
            }
        }
        .onAppear { open(target) }
        .onChange(of: target) { _, value in open(value) }
    }

    private func open(_ value: AppDest) {
        if value.isMoreItem { if path != [value] { path = [value] } } else if value == .more { path = [] }
    }
}

/// Seitenleiste für breite Bildschirme (iPad, Mac): Logo, Suchfeld, Ziele, unten Zahnrad und Avatar.
struct SidebarView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    @Binding var selection: AppDest
    let language: String
    let username: String
    let unread: Int
    let onSearch: () -> Void

    private var dark: Bool { colorScheme == .dark }
    private var surface: Color { Theme.surface(dark: dark, amoled: appearance.amoled) }
    private var nested: Color { Theme.nested(dark: dark, amoled: appearance.amoled) }
    private var border: Color { Theme.border(dark: dark, amoled: appearance.amoled) }
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: dark) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "graduationcap.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.nowGradient))
                Text("Schulpult").font(.title3.weight(.bold)).foregroundStyle(Theme.textPrimary)
                Spacer()
            }.padding(.horizontal, 16).padding(.top, 16)
            Button(action: onSearch) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
                    Text(language == "en" ? "Search" : "Suche").fontWeight(.medium).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("⌘ K").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(nested))
                }
                .padding(.horizontal, 14).padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(surface))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("k", modifiers: .command)
            .padding(.horizontal, 12).padding(.vertical, 14)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(AppDest.sidebar, id: \.self) { item in row(item) }
                }.padding(.horizontal, 12)
            }
            Divider().overlay(border)
            HStack {
                Button { Haptics.tap(); selection = .settings } label: {
                    Image(systemName: "gearshape").font(.system(size: 20))
                        .foregroundStyle(selection == .settings ? accent : Theme.textSecondary).frame(width: 44, height: 44)
                }.buttonStyle(.plain).accessibilityLabel(AppDest.settings.title(language))
                Spacer()
                Button { Haptics.tap(); selection = .settings } label: {
                    AvatarCircle(name: username, size: 40)
                }.buttonStyle(.plain).accessibilityLabel(language == "en" ? "Profile and settings" : "Profil und Einstellungen")
            }.padding(.horizontal, 16).padding(.vertical, 10)
        }
        .background(surface)
    }

    private func row(_ item: AppDest) -> some View {
        let selected = selection == item
        return Button { Haptics.tap(); selection = item } label: {
            HStack(spacing: 14) {
                Image(systemName: item.symbol).font(.system(size: 18)).frame(width: 26)
                Text(item.title(language)).font(.body.weight(selected ? .semibold : .regular))
                Spacer()
                if item == .messages, unread > 0 {
                    Text("\(unread)").font(.caption.weight(.bold)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(Theme.cancelled))
                }
            }
            .foregroundStyle(selected ? accent : Theme.textPrimary)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Capsule().fill(selected ? accent.opacity(0.14) : Color.clear))
            .contentShape(Capsule())
        }.buttonStyle(.plain)
    }
}

/// Aufgaben: Hausübungen, Prüfungen und Planer mit Pillen-Reitern und Zählern.
struct TasksScreen<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.schulpultAppearance) private var appearance
    let language: String
    let counts: [Int]
    /// Erst wenn Hausübungen und Prüfungen geladen sind, darf „Alles erledigt“ stehen.
    let loaded: Bool
    @Binding var segment: Int
    @ViewBuilder let content: (Int) -> Content

    private var dark: Bool { colorScheme == .dark }
    private var accent: Color { Theme.accent(key: appearance.accentKey, dark: dark) }
    private var onAccent: Color { Theme.onAccent(dark: dark, amoled: appearance.amoled) }
    private var surface: Color { Theme.surface(dark: dark, amoled: appearance.amoled) }
    private var nested: Color { Theme.nested(dark: dark, amoled: appearance.amoled) }
    private var border: Color { Theme.border(dark: dark, amoled: appearance.amoled) }

    private var names: [String] {
        language == "en" ? ["Homework", "Exams", "Planner"] : ["Hausübungen", "Prüfungen", "Planer"]
    }

    private var totalOpen: Int { counts.reduce(0, +) }

    var body: some View {
        VStack(spacing: 12) {
            ScreenHeader(
                title: AppDest.tasks.title(language),
                subtitle: totalOpen > 0
                    ? (language == "en" ? "\(totalOpen) open" : "\(totalOpen) offen")
                    : loaded ? (language == "en" ? "All caught up" : "Alles erledigt") : nil
            )
            .padding(.horizontal, Theme.pagePadding).padding(.top, 8)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                        let selected = segment == index
                        let count = counts.indices.contains(index) ? counts[index] : 0
                        Button { Haptics.tap(); segment = index } label: {
                            HStack(spacing: 6) {
                                Text(name).font(.subheadline.weight(.semibold))
                                if count > 0 {
                                    Text("\(count)").font(.caption2.weight(.bold).monospacedDigit())
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .foregroundStyle(selected ? accent : Theme.textSecondary)
                                        .background(Capsule().fill(selected ? onAccent.opacity(0.92) : nested))
                                }
                            }
                            .foregroundStyle(selected ? onAccent : Theme.textPrimary)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(Capsule().fill(selected ? accent : surface))
                            .overlay(Capsule().stroke(selected ? Color.clear : border, lineWidth: 1))
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, Theme.pagePadding)
            }
            content(segment)
        }.canvasBackground().toolbar(.hidden, for: .navigationBar)
    }
}
