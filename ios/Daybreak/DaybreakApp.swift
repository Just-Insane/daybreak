import AVFoundation
import SwiftUI

@main
struct DaybreakApp: App {
    var body: some Scene {
        WindowGroup {
            Dashboard()
                .preferredColorScheme(.dark)
        }
    }
}

struct DaybreakItem: Identifiable, Decodable {
    let id: String
    let title: String
    let summary: String
    let service: String
    let accountLabel: String
}

struct DaybreakMessage: Identifiable, Decodable {
    let id: String
    let author: String
    let bodyText: String
}

struct DaybreakDetail: Decodable {
    let item: DaybreakItem
    let coverage: String
    let messages: [DaybreakMessage]
    let bodyText: String?
    let related: [DaybreakItem]?
}

struct WeatherPayload: Decodable {
    let location: String
    let summary: String
    let temperatureC: Double
}

struct InboxPayload: Decodable {
    let upNext: [DaybreakItem]
    let agenda: [DaybreakItem]
    let needsYou: [DaybreakItem]
    let weather: WeatherPayload?
    let sources: [DaybreakSource]?
}

struct DaybreakSource: Identifiable, Decodable {
    let id: String
    let service: String
    let accountLabel: String
    let status: String
}

struct FeedPayload: Decodable {
    let items: [DaybreakItem]
    let newCount: Int
}

struct DemoClient {
    private let baseURL = ProcessInfo.processInfo.environment["DAYBREAK_API_BASE_URL"]
        .flatMap { URL(string: $0) }

    private func fetch<T: Decodable>(_ path: String) async throws -> T {
        guard let baseURL else { throw URLError(.badURL) }
        let url = path.split(separator: "/").reduce(baseURL) {
            $0.appendingPathComponent(String($1))
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(T.self, from: data)
    }

    func draft(for item: DaybreakItem, goal: String) async throws -> String {
        guard let baseURL else {
            if goal == "summarize" { return item.summary }
            if goal == "suggest_folder" { return "Projects" }
            return "Thanks for the update. I’ll take a look and follow up soon."
        }
        struct Suggestion: Decodable { let text: String }
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/demo/suggestions"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["item_id": item.id, "goal": goal])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Suggestion.self, from: data).text
    }

    func inbox() async throws -> InboxPayload {
        if baseURL != nil { return try await fetch("v1/inbox") }
        return InboxPayload(upNext: [Self.task], agenda: [Self.event], needsYou: [Self.mail],
                            weather: WeatherPayload(location: "Sample city", summary: "Light snow", temperatureC: -2),
                            sources: [
                                DaybreakSource(id: "mail", service: "Mail", accountLabel: "Personal", status: "current"),
                                DaybreakSource(id: "chat", service: "Chat", accountLabel: "Community", status: "partial"),
                                DaybreakSource(id: "rss", service: "RSS", accountLabel: "Weekend Journal", status: "current")
                            ])
    }

    func feed() async throws -> FeedPayload {
        if baseURL != nil { return try await fetch("v1/feed") }
        return FeedPayload(items: [Self.mail, Self.chat, Self.article, Self.market, Self.notes, Self.reading], newCount: 2)
    }

    func detail(_ item: DaybreakItem) async throws -> DaybreakDetail {
        if baseURL != nil { return try await fetch("v1/items/" + item.id) }
        let messages: [DaybreakMessage]
        switch item.id {
        case "proposal":
            messages = [
                DaybreakMessage(id: "request", author: "Sample sender", bodyText: "The garden proposal is ready."),
                DaybreakMessage(id: "follow-up", author: "Sample sender", bodyText: "Could you send comments by Tuesday?")
            ]
        case "meetup":
            messages = [
                DaybreakMessage(id: "time", author: "Group member", bodyText: "Let’s move the meetup to 2 pm."),
                DaybreakMessage(id: "reply", author: "Group member", bodyText: "2 pm works for me.")
            ]
        default:
            messages = []
        }
        return DaybreakDetail(
            item: item, coverage: item.id == "meetup" ? "partial" : "complete", messages: messages,
            bodyText: item.id == "library" ? "The library is continuing its weekend pilot at the central branch. The extended Sunday hours are part of a fictional community bulletin included with this demo." : nil,
            related: item.id == "library" ? [Self.market] : nil
        )
    }

    private static let mail = DaybreakItem(id: "proposal", title: "Review the garden proposal", summary: "Comments would be helpful before Tuesday.", service: "Mail", accountLabel: "Personal")
    private static let chat = DaybreakItem(id: "meetup", title: "The meetup moved to 2 pm", summary: "Two updates in the neighbourhood group.", service: "Chat", accountLabel: "Community")
    private static let article = DaybreakItem(id: "library", title: "Library extends weekend hours", summary: "The central branch will stay open later on Sundays.", service: "RSS", accountLabel: "Weekend Journal")
    private static let market = DaybreakItem(id: "market", title: "Winter market opens Friday", summary: "Local makers return to the riverside market this weekend.", service: "RSS", accountLabel: "Weekend Journal")
    private static let notes = DaybreakItem(id: "notes", title: "Weekend build notes", summary: "A quick look at what shipped and what comes next.", service: "Chat", accountLabel: "Community")
    private static let reading = DaybreakItem(id: "reading", title: "A quieter downtown", summary: "How small changes are making daily life easier.", service: "Podcast", accountLabel: "City Signals")
    private static let task = DaybreakItem(id: "review", title: "Read the revised proposal", summary: "Due by noon", service: "Tasks", accountLabel: "Projects")
    private static let event = DaybreakItem(id: "check-in", title: "Project check-in", summary: "10:00 AM · 30 minutes", service: "Calendar", accountLabel: "Personal")
}

enum Palette {
    static let background = Color(red: 0.067, green: 0.067, blue: 0.075)
    static let surface = Color(red: 0.125, green: 0.125, blue: 0.138)
    static let amber = Color(red: 1, green: 0.74, blue: 0.40)
}

private extension DaybreakItem {
    var sourceAppearance: (symbol: String, color: Color) {
        switch service {
        case "Mail": return ("envelope", .purple)
        case "Chat": return ("bubble.left.and.bubble.right", .indigo)
        case "Podcast": return ("waveform", Palette.amber)
        case "Calendar": return ("calendar", .blue)
        case "Tasks": return ("square", Palette.amber)
        default: return ("newspaper", .blue)
        }
    }
}

struct Dashboard: View {
    private let client = DemoClient()
    @State private var inbox: InboxPayload?
    @State private var feed: FeedPayload?
    @State private var failure: String?
    @State private var query = ""
    @State private var service: String?
    @State private var playback = Playback()
    @State private var workspace = DemoWorkspace()
    @State private var showPlayer = false
    @State private var showAgenda = false
    @State private var showSaved = false
    @State private var showBriefing = false
    @State private var showSources = false

    private var visibleFeed: [DaybreakItem] {
        (feed?.items ?? []).filter { !workspace.filed($0.id) }
    }

    private var unread: [DaybreakItem] {
        workspace.caughtUp ? [] : Array((feed?.items ?? []).prefix(feed?.newCount ?? 0))
            .filter { !workspace.filed($0.id) }
    }

    var body: some View {
        playerTabs
            .environment(workspace)
            .environment(playback)
            .sheet(isPresented: $showPlayer) { NowPlaying(playback: playback) }
            .sheet(isPresented: $showAgenda) { AgendaView(items: inbox?.agenda ?? [], client: client) }
            .sheet(isPresented: $showSaved) { SavedView(title: "Saved", items: visibleFeed.filter { workspace.saved($0.id) }, client: client) }
            .sheet(isPresented: $showBriefing) { SavedView(title: "Daily briefing", items: visibleFeed.filter { $0.service == "RSS" }, client: client) }
            .sheet(isPresented: $showSources) { SourcesView(sources: inbox?.sources ?? []) }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { playback.handleInterruption($0) }
            .tint(Palette.amber)
            .task { await reload() }
    }

    @ViewBuilder private var playerTabs: some View {
        #if compiler(>=6.2.1)
        if #available(iOS 26.1, *) {
            tabs.tabViewBottomAccessory(isEnabled: playback.episode != nil) {
                MiniPlayer(playback: playback) { showPlayer = true }
            }
        } else {
            legacyPlayerTabs
        }
        #elseif compiler(>=6.2)
        if #available(iOS 26, *) {
            tabs.tabViewBottomAccessory {
                if playback.episode != nil { MiniPlayer(playback: playback) { showPlayer = true } }
            }
        } else {
            legacyPlayerTabs
        }
        #else
        legacyPlayerTabs
        #endif
    }

    private var legacyPlayerTabs: some View {
        tabs.safeAreaInset(edge: .bottom, spacing: 0) {
            if playback.episode != nil {
                MiniPlayer(playback: playback) { showPlayer = true }.background(.regularMaterial)
            }
        }
    }

    private var tabs: some View {
        TabView {
            NavigationStack {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Saturday, December 5").font(.subheadline.weight(.semibold))
                        if let inbox {
                            if let weather = inbox.weather { WeatherStrip(weather: weather) }
                            panel("Up next", items: inbox.upNext.filter { workspace.taskIsVisible($0.id) } + inbox.agenda)
                            Button { showAgenda = true } label: { WeekStrip() }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Open calendar")
                            panel("Needs you", items: inbox.needsYou.filter { !workspace.filed($0.id) })
                        } else { status }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
                .background(Palette.background)
                .navigationTitle("Inbox")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Sources") { showSources = true }
                            Button("Reset sample workspace", role: .destructive) { workspace.reset() }
                        } label: { Label("Demo settings", systemImage: "ellipsis.circle") }
                    }
                }
                .refreshable { await reload() }
            }
            .tabItem { Label("Inbox", systemImage: "tray") }

            NavigationStack {
                List {
                    if feed != nil {
                        let items = visibleFeed.filter(matches)
                        let unreadIDs = Set(unread.map(\.id))
                        let fresh = items.filter { unreadIDs.contains($0.id) }
                        let earlier = items.filter { !unreadIDs.contains($0.id) }
                        ForEach(fresh) { item in
                            feedLink(item)
                        }
                        if !earlier.isEmpty && !workspace.caughtUp {
                            ReadMarker(count: fresh.count)
                                .modifier(FeedRowStyle())
                                .listRowSeparator(.hidden)
                        }
                        ForEach(earlier) { item in
                            feedLink(item)
                        }
                        if items.isEmpty {
                            Text("No items match this view.").foregroundStyle(.secondary)
                                .modifier(FeedRowStyle())
                        } else if !unread.isEmpty {
                            Button("Mark caught up") { workspace.markCaughtUp() }
                                .frame(maxWidth: .infinity)
                                .modifier(FeedRowStyle())
                        }
                    } else {
                        status.modifier(FeedRowStyle())
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(Palette.background)
                .navigationTitle(service ?? "Feed")
                .navigationBarTitleDisplayMode(.inline)
                .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search Feed")
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("All sources") { service = nil }
                            Button("Saved items") { showSaved = true }
                            Button("Daily briefing") { showBriefing = true }
                            Button("Sources") { showSources = true }
                            Button("Mark caught up") { workspace.markCaughtUp() }
                                .disabled(unread.isEmpty)
                            if workspace.caughtUp {
                                Button("Reset sample read marker") { workspace.resetMarker() }
                            }
                            Divider()
                            ForEach(Array(Set(feed?.items.map(\.service) ?? [])).sorted(), id: \.self) { name in
                                Button(name) { service = name }
                            }
                        } label: {
                            Label("Filter Feed", systemImage: "line.3.horizontal.decrease")
                        }
                    }
                }
                .refreshable { await reload() }
            }
            .tabItem { Label("Feed", systemImage: "square.stack") }
            .badge(unread.count)
        }
    }

    @ViewBuilder private var status: some View {
        if let failure {
            Text(failure)
            Button("Retry") { Task { await reload() } }
        } else {
            ProgressView("Loading")
        }
    }

    private func matches(_ item: DaybreakItem) -> Bool {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return (service == nil || item.service == service) &&
            (text.isEmpty || [item.title, item.summary, item.service, item.accountLabel]
                .contains { $0.localizedCaseInsensitiveContains(text) })
    }

    private func panel(_ title: String, items: [DaybreakItem]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.title3.bold()).padding(.bottom, 3)
            ForEach(items) { item in
                if item.id != items.first?.id { Divider() }
                NavigationLink {
                    DetailView(item: item, client: client)
                } label: {
                    HStack {
                        ItemRow(item: item, showSource: false, summary: workspace.scheduleText(for: item.id))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 15))
    }

    private func feedLink(_ item: DaybreakItem) -> some View {
        HStack(spacing: 0) {
            NavigationLink {
                DetailView(item: item, client: client)
            } label: {
                ItemRow(item: item, showSource: true)
            }
            if item.service == "Podcast" {
                Button {
                    playback.play(item)
                } label: {
                    Image(systemName: playback.episode?.id == item.id && playback.isPlaying ? "pause.circle" : "play.circle")
                        .font(.title2)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(playback.episode?.id == item.id && playback.isPlaying ? "Pause" : "Play episode")
            }
        }
        .modifier(FeedRowStyle())
        .swipeActions(allowsFullSwipe: false) {
            if item.service == "Mail" {
                Button { workspace.file(item.id, in: "Archive") } label: { Label("Archive sample", systemImage: "archivebox") }
                    .tint(.orange)
            } else if item.service == "RSS" {
                Button { workspace.toggleSaved(item.id) } label: {
                    Label(workspace.saved(item.id) ? "Remove saved" : "Save", systemImage: "bookmark")
                }
                .tint(.blue)
            }
        }
    }

    private func reload() async {
        do {
            async let newInbox = client.inbox()
            async let newFeed = client.feed()
            (inbox, feed) = try await (newInbox, newFeed)
            failure = nil
        } catch {
            failure = "The dashboard could not refresh."
        }
    }
}

private struct FeedRowStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            .listRowBackground(Palette.background)
    }
}

private struct ItemRow: View {
    let item: DaybreakItem
    let showSource: Bool
    var summary: String? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: item.sourceAppearance.symbol)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(item.sourceAppearance.color)
                .frame(width: 30, height: 30)
                .background(item.sourceAppearance.color.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                if showSource {
                    Text(item.service + " · " + item.accountLabel)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(item.title).font(.subheadline.weight(.semibold))
                Text(summary ?? item.summary).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct ReadMarker: View {
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            Rectangle().fill(.secondary.opacity(0.4)).frame(height: 1)
            if count > 0 {
                Text("\(count) new").foregroundStyle(Palette.amber)
            }
            Text("Read up to here").foregroundStyle(.secondary)
            Rectangle().fill(.secondary.opacity(0.4)).frame(height: 1)
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct WeatherStrip: View {
    let weather: WeatherPayload

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 12) {
                Text(weather.location + " · Sample conditions").foregroundStyle(.secondary)
                HStack {
                    forecast("10 AM", "snowflake", "−2°")
                    Spacer()
                    forecast("Noon", "cloud", "0°")
                    Spacer()
                    forecast("2 PM", "cloud.sun", "1°")
                }
                Divider()
                Text("NEXT THREE DAYS").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                LabeledContent("Sunday", value: "−4° / 2°")
                LabeledContent("Monday", value: "−2° / 3°")
                LabeledContent("Tuesday", value: "−5° / 1°")
            }
            .font(.subheadline)
            .padding(.top, 10)
        } label: {
            Label(weather.temperatureC.formatted(.number.precision(.fractionLength(0))) + "° · " + weather.summary,
                  systemImage: "snowflake")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.blue.opacity(0.85))
        }
        .tint(.blue)
        .padding(12)
        .background(Color.blue.opacity(0.13), in: RoundedRectangle(cornerRadius: 13))
    }

    private func forecast(_ time: String, _ symbol: String, _ temperature: String) -> some View {
        VStack(spacing: 5) {
            Text(time).font(.caption).foregroundStyle(.secondary)
            Image(systemName: symbol).accessibilityHidden(true)
            Text(temperature).font(.subheadline.weight(.semibold))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct WeekStrip: View {
    private let labels = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    private let dates = [29, 30, 1, 2, 3, 4, 5]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(dates.indices, id: \.self) { index in
                VStack(spacing: 4) {
                    Text(labels[index]).font(.caption2).foregroundStyle(.secondary)
                    Text(dates[index].formatted()).font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(index == 6 ? Palette.amber.opacity(0.24) : .clear,
                            in: RoundedRectangle(cornerRadius: 8))
                .accessibilityAddTraits(index == 6 ? .isSelected : [])
            }
        }
        .padding(6)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 15))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Week of November 29")
    }
}
