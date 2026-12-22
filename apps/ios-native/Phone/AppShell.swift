import SwiftUI

/// Ziele der App. Handy: Start, Plan, Aufgaben, Noten, Mehr. Breit: Seitenleiste.
enum AppDest: Hashable {
    case home, plan, tasks, grades, more, absences, filter, planner, messages, courses, officeHours, services, settings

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
        case .officeHours: return en ? "Office hours" : "Sprechstunden"
        case .services: return en ? "Services" : "Dienste"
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
        case .officeHours: return "person.crop.circle.badge.clock"
        case .services: return "person.2.badge.gearshape"
        case .settings: return "gearshape"
        }
    }

    /// Reihenfolge der Seitenleiste auf Tablet und Desktop.
    static let sidebar: [AppDest] = [.home, .plan, .tasks, .grades, .absences, .filter, .planner, .messages, .courses, .officeHours, .services]
    /// Einträge unter „Mehr“ auf dem Handy.
    static let moreItems: [AppDest] = [.absences, .messages, .filter, .planner, .courses, .officeHours, .services, .settings]

    /// Was nicht jede Schule freigibt, erscheint erst nach einer erfolgreichen Antwort.
    @MainActor func isOffered(_ data: SchoolData) -> Bool {
        switch self {
        case .officeHours: return data.hasOfficeHours
        case .services: return data.hasServices
        default: return true
        }
    }
}

/// Mehr-Reiter: Fehlzeiten, Nachrichten, Suche & Räume, Planer, Kurse, Sprechstunden, Dienste, Einstellungen und Profil.
struct MoreTab<Content: View>: View {
    @Binding var target: AppDest
    let language: String
    let username: String
    let school: String
    let unread: Int
    @ViewBuilder let content: (AppDest) -> Content
    @Environment(SchoolData.self) private var data
    @State private var path: [AppDest] = []

    private func tileColor(_ item: AppDest) -> Color {
        switch item {
        case .absences: return Theme.roomChange
        case .messages: return Theme.accent
        case .filter: return Theme.homework
        case .planner: return Theme.homework
        case .courses: return Theme.success
        case .officeHours: return Theme.roomChange
        case .services: return Theme.success
        case .settings: return Theme.textSecondary
        default: return Theme.accent
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                ScreenHeader(title: AppDest.more.title(language))
                list
            }
            .canvasBackground(margin: true)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: AppDest.self) { item in
                content(item)
            }
        }
        .onAppear { open(target) }
        .onChange(of: target) { _, value in open(value) }
    }

    private var list: some View {
        let items = AppDest.moreItems.filter { $0.isOffered(data) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                NavigationLink(value: AppDest.settings) {
                    HStack(spacing: 14) {
                        AvatarCircle(name: username, size: 52)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(username).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                            Text(school).font(Theme.font(.subheadline)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(Theme.font(.footnote, .semibold)).foregroundStyle(Theme.textSecondary)
                    }.frame(maxWidth: .infinity).schulpultCard().contentShape(Rectangle())
                }.buttonStyle(.plain)
                VStack(spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.element) { index, item in
                        NavigationLink(value: item) {
                            HStack(spacing: 14) {
                                IconTile(symbol: item.symbol, color: tileColor(item))
                                Text(item.title(language)).font(Theme.font(.headline, .semibold)).foregroundStyle(Theme.textPrimary)
                                Spacer()
                                if item == .messages, unread > 0 { CountBadge(count: unread) }
                                Image(systemName: "chevron.right").font(Theme.font(.footnote, .semibold)).foregroundStyle(Theme.textSecondary)
                            }.padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        if index < items.count - 1 { Divider().overlay(Theme.border).padding(.leading, 66) }
                    }
                }.background(Theme.card.fill(Theme.surface))
                    .overlay(Theme.card.strokeBorder(Theme.border, lineWidth: 1))
            }.padding(Theme.pageInsets)
        }
    }

    private func open(_ value: AppDest) {
        if value.isMoreItem { if path != [value] { path = [value] } } else if value == .more { path = [] }
    }
}

/// Seitenleiste für breite Bildschirme (iPad, Mac): Logo, Suchfeld, Ziele, unten Zahnrad und Avatar.
struct SidebarView: View {
    @Binding var selection: AppDest
    let language: String
    let username: String
    let unread: Int
    let onSearch: () -> Void
    @Environment(SchoolData.self) private var data

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "graduationcap.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(Theme.onAccent)
                    .frame(width: 36, height: 36).background(Theme.control.fill(Theme.accent))
                Text("Schulpult").font(Theme.font(.title3, .bold)).foregroundStyle(Theme.paint.onNav)
                Spacer()
            }.padding(.horizontal, 16).padding(.top, 16)
            Button(action: onSearch) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
                    Text(language == "en" ? "Search" : "Suche").foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("⌘ K").font(Theme.font(.caption2, .semibold)).foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 4).fill(Theme.nested))
                }
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(Theme.control.fill(Theme.surface))
                .overlay(Theme.control.strokeBorder(Theme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("k", modifiers: .command)
            .padding(.horizontal, 12).padding(.vertical, 14)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(AppDest.sidebar.filter { $0.isOffered(data) }, id: \.self) { item in row(item) }
                }.padding(.horizontal, 12)
            }
            Divider().overlay(Theme.border)
            HStack {
                Button { Haptics.tap(); selection = .settings } label: {
                    Image(systemName: "gearshape").font(.system(size: 20))
                        .foregroundStyle(selection == .settings ? Theme.paint.onNavActive : Theme.paint.onNav).frame(width: 44, height: 44)
                        .background(Theme.control.fill(selection == .settings ? Theme.paint.navActive : Color.clear))
                }.buttonStyle(.plain).accessibilityLabel(AppDest.settings.title(language))
                Spacer()
                Button { Haptics.tap(); selection = .settings } label: {
                    AvatarCircle(name: username, size: 44)
                }.buttonStyle(.plain).accessibilityLabel(language == "en" ? "Profile and settings" : "Profil und Einstellungen")
            }.padding(.horizontal, 16).padding(.vertical, 10)
        }
        .background(Theme.paint.nav)
    }

    private func row(_ item: AppDest) -> some View {
        let selected = selection == item
        return Button { Haptics.tap(); selection = item } label: {
            HStack(spacing: 14) {
                Image(systemName: item.symbol).font(.system(size: 18)).frame(width: 26)
                Text(item.title(language)).font(Theme.font(.body, selected ? .semibold : .regular))
                Spacer()
                if item == .messages, unread > 0 { CountBadge(count: unread) }
            }
            .foregroundStyle(selected ? Theme.paint.onNavActive : Theme.paint.onNav)
            .padding(.horizontal, 14).padding(.vertical, 10).frame(minHeight: 44)
            .background(Theme.control.fill(selected ? Theme.paint.navActive : Color.clear))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Aufgaben: Hausübungen, Prüfungen und Planer mit Pillen-Reitern und Zählern.
struct TasksScreen<Content: View>: View {
    let language: String
    let counts: [Int]
    /// Erst wenn Hausübungen und Prüfungen geladen sind, darf „Alles erledigt“ stehen.
    let loaded: Bool
    @Binding var segment: Int
    @ViewBuilder let content: (Int) -> Content

    private var names: [String] {
        language == "en" ? ["Homework", "Exams", "Planner"] : ["Hausübungen", "Prüfungen", "Planer"]
    }

    private var totalOpen: Int { counts.reduce(0, +) }

    var body: some View {
        VStack(spacing: 0) {
            ScreenHeader(
                title: AppDest.tasks.title(language),
                subtitle: totalOpen > 0
                    ? (language == "en" ? "\(totalOpen) open" : "\(totalOpen) offen")
                    : loaded ? (language == "en" ? "All caught up" : "Alles erledigt") : nil
            )
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                        let selected = segment == index
                        let count = counts.indices.contains(index) ? counts[index] : 0
                        Button { Haptics.tap(); segment = index } label: {
                            HStack(spacing: 6) {
                                Text(name)
                                if count > 0 {
                                    Text("\(count)").font(Theme.font(.caption, .bold).monospacedDigit())
                                        .padding(.horizontal, 6).padding(.vertical, 1)
                                        .foregroundStyle(selected ? Theme.accent : Theme.textPrimary)
                                        .background(RoundedRectangle(cornerRadius: 4).fill(selected ? Theme.onAccent : Theme.nested))
                                }
                            }.choice(selected)
                        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }.padding(Theme.insets(vertical: 12))
            }
            content(segment)
        }.canvasBackground(margin: true).toolbar(.hidden, for: .navigationBar)
    }
}
