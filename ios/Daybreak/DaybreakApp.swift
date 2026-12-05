import SwiftUI

@main
struct DaybreakApp: App {
    var body: some Scene {
        WindowGroup {
            Dashboard()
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
}

struct InboxPayload: Decodable {
    let upNext: [DaybreakItem]
    let agenda: [DaybreakItem]
    let needsYou: [DaybreakItem]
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

    func inbox() async throws -> InboxPayload {
        if baseURL != nil { return try await fetch("v1/inbox") }
        return InboxPayload(upNext: [Self.task], agenda: [Self.event], needsYou: [Self.mail])
    }

    func feed() async throws -> FeedPayload {
        if baseURL != nil { return try await fetch("v1/feed") }
        return FeedPayload(items: [Self.mail, Self.chat, Self.article], newCount: 2)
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
        return DaybreakDetail(item: item, coverage: item.id == "meetup" ? "partial" : "complete", messages: messages)
    }

    private static let mail = DaybreakItem(id: "proposal", title: "Review the garden proposal", summary: "Comments would be helpful before Tuesday.", service: "Mail", accountLabel: "Personal")
    private static let chat = DaybreakItem(id: "meetup", title: "The meetup moved to 2 pm", summary: "Two updates in the neighbourhood group.", service: "Chat", accountLabel: "Community")
    private static let article = DaybreakItem(id: "library", title: "Library extends weekend hours", summary: "The central branch will stay open later on Sundays.", service: "RSS", accountLabel: "Weekend Journal")
    private static let task = DaybreakItem(id: "review", title: "Read the revised proposal", summary: "Due by noon", service: "Tasks", accountLabel: "Projects")
    private static let event = DaybreakItem(id: "check-in", title: "Project check-in", summary: "10:00 AM · 30 minutes", service: "Calendar", accountLabel: "Personal")
}

struct Dashboard: View {
    private let client = DemoClient()
    @State private var inbox: InboxPayload?
    @State private var feed: FeedPayload?
    @State private var failure: String?

    var body: some View {
        TabView {
            NavigationStack {
                List {
                    if let inbox {
                        Section("Up next") { rows(inbox.upNext) }
                        Section("Agenda") { rows(inbox.agenda) }
                        Section("Needs you") { rows(inbox.needsYou) }
                    } else { status }
                }
                .navigationTitle("Inbox")
                .refreshable { await reload() }
            }
            .tabItem { Label("Inbox", systemImage: "tray") }

            NavigationStack {
                List {
                    if let feed {
                        ForEach(Array(feed.items.enumerated()), id: \.element.id) { index, item in
                            if index == feed.newCount {
                                Text("Read up to here")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            link(item)
                        }
                    } else { status }
                }
                .navigationTitle("Feed")
                .refreshable { await reload() }
            }
            .tabItem { Label("Feed", systemImage: "square.stack") }
            .badge(feed?.newCount ?? 0)
        }
        .task { await reload() }
    }

    @ViewBuilder private var status: some View {
        if let failure {
            Text(failure)
            Button("Retry") { Task { await reload() } }
        } else {
            ProgressView("Loading")
        }
    }

    private func rows(_ items: [DaybreakItem]) -> some View {
        ForEach(items) { link($0) }
    }

    private func link(_ item: DaybreakItem) -> some View {
        NavigationLink {
            DetailView(item: item, client: client)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.service + " · " + item.accountLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(item.title).font(.headline)
                Text(item.summary).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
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

struct DetailView: View {
    let item: DaybreakItem
    let client: DemoClient
    @State private var detail: DaybreakDetail?
    @State private var failed = false

    var body: some View {
        List {
            Section(item.service + " · " + item.accountLabel) { Text(item.summary) }
            if let detail {
                if detail.coverage == "partial" {
                    Text("Partial capture").foregroundStyle(.secondary)
                }
                ForEach(detail.messages) { message in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(message.author).font(.headline)
                        Text(message.bodyText)
                    }
                }
            } else if failed {
                Text("Details could not load.")
            } else {
                ProgressView()
            }
        }
        .navigationTitle(item.title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { detail = try await client.detail(item) }
            catch { failed = true }
        }
    }
}
