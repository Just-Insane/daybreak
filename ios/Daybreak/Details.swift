import SwiftUI

@MainActor
@Observable
final class DemoWorkspace {
    private let defaults = UserDefaults.standard
    private var savedIDs: Set<String>
    private var completedIDs: Set<String>
    private var folders: [String: String]
    private var replies: [String: [String]]
    private var dueDates: [String: Date]
    private var snoozedUntil: [String: Date]
    private(set) var caughtUp: Bool

    init() {
        let defaults = UserDefaults.standard
        savedIDs = Set(defaults.stringArray(forKey: "demo.saved") ?? [])
        completedIDs = Set(defaults.stringArray(forKey: "demo.completed") ?? [])
        folders = defaults.dictionary(forKey: "demo.folders") as? [String: String] ?? [:]
        replies = defaults.dictionary(forKey: "demo.replies") as? [String: [String]] ?? [:]
        dueDates = defaults.dictionary(forKey: "demo.dueDates") as? [String: Date] ?? [:]
        snoozedUntil = defaults.dictionary(forKey: "demo.snoozedUntil") as? [String: Date] ?? [:]
        caughtUp = defaults.bool(forKey: "demo.caughtUp")
    }

    func saved(_ id: String) -> Bool { savedIDs.contains(id) }
    func completed(_ id: String) -> Bool { completedIDs.contains(id) }
    func taskIsVisible(_ id: String) -> Bool {
        !completed(id) && (snoozedUntil[id] ?? .distantPast) <= .now
    }

    func scheduleText(for id: String) -> String? {
        dueDates[id].map { "Due " + $0.formatted(date: .abbreviated, time: .shortened) }
    }

    func reschedule(_ id: String, to date: Date) {
        dueDates[id] = date
        defaults.set(dueDates, forKey: "demo.dueDates")
    }

    func snooze(_ id: String, until date: Date) {
        snoozedUntil[id] = date
        defaults.set(snoozedUntil, forKey: "demo.snoozedUntil")
    }

    func filed(_ id: String) -> Bool { folders[id] != nil }
    func sentReplies(_ id: String) -> [String] { replies[id] ?? [] }

    func toggleSaved(_ id: String) {
        if !savedIDs.insert(id).inserted { savedIDs.remove(id) }
        defaults.set(Array(savedIDs), forKey: "demo.saved")
    }

    func toggleCompleted(_ id: String) {
        if !completedIDs.insert(id).inserted { completedIDs.remove(id) }
        defaults.set(Array(completedIDs), forKey: "demo.completed")
    }

    func file(_ id: String, in folder: String) {
        folders[id] = folder
        defaults.set(folders, forKey: "demo.folders")
    }

    func appendReply(_ text: String, to id: String) {
        replies[id, default: []].append(text)
        defaults.set(replies, forKey: "demo.replies")
    }

    func reset() {
        savedIDs = []
        completedIDs = []
        folders = [:]
        replies = [:]
        dueDates = [:]
        snoozedUntil = [:]
        caughtUp = false
        for key in ["saved", "completed", "folders", "replies", "dueDates", "snoozedUntil", "caughtUp"] {
            defaults.removeObject(forKey: "demo." + key)
        }
    }

    func markCaughtUp() {
        caughtUp = true
        defaults.set(true, forKey: "demo.caughtUp")
    }

    func resetMarker() {
        caughtUp = false
        defaults.set(false, forKey: "demo.caughtUp")
    }
}

struct AgendaView: View {
    let items: [DaybreakItem]
    let client: DemoClient
    @Environment(\.dismiss) private var dismiss
    @State private var date = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 5)) ?? .now

    private var calendar: Calendar {
        var selected = Calendar.current
        selected.firstWeekday = 1
        return selected
    }

    private var isSampleDay: Bool {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return parts.year == 2026 && parts.month == 12 && parts.day == 5
    }

    var body: some View {
        NavigationStack {
            List {
                DatePicker("Agenda date", selection: $date, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.calendar, calendar)
                Section(date.formatted(date: .complete, time: .omitted)) {
                    if isSampleDay {
                        ForEach(items) { item in
                            NavigationLink {
                                DetailView(item: item, client: client)
                            } label: {
                                Label {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title)
                                        Text(item.summary).font(.caption).foregroundStyle(.secondary)
                                    }
                                } icon: { Image(systemName: "calendar") }
                            }
                        }
                    } else {
                        Text("No sample events").foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Calendar")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}

struct SavedView: View {
    let title: String
    let items: [DaybreakItem]
    let client: DemoClient
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if items.isEmpty {
                    ContentUnavailableView("No saved stories", systemImage: "bookmark", description: Text("Save a story from the Feed to find it here."))
                }
                ForEach(items) { item in
                    NavigationLink(item.title) { DetailView(item: item, client: client) }
                }
            }
            .navigationTitle(title)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private enum DetailSheet: String, Identifiable {
    case reply, move, assistant, reschedule
    var id: String { rawValue }
}

struct DetailView: View {
    let item: DaybreakItem
    let client: DemoClient
    @Environment(DemoWorkspace.self) private var workspace
    @Environment(Playback.self) private var playback
    @Environment(\.dismiss) private var dismiss
    @State private var detail: DaybreakDetail?
    @State private var failed = false
    @State private var sheet: DetailSheet?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                podcastControls
                messageHistory
                articleContent
                taskControls
            }
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .background(Palette.background)
        .navigationTitle("Details")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom, spacing: 0) { detailActions }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { saveArticle }
        }
        .sheet(item: $sheet) { current in sheetContent(current) }
        .task {
            do { detail = try await client.detail(item) }
            catch { failed = true }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.title).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            Text(item.service + " · " + item.accountLabel).font(.subheadline).foregroundStyle(.secondary)
            Text(workspace.scheduleText(for: item.id) ?? item.summary).foregroundStyle(.secondary)
        }
    }

    @ViewBuilder private var podcastControls: some View {
        if item.service == "Podcast" {
            EpisodeArtwork().frame(maxWidth: 220).frame(maxWidth: .infinity)
            Button { playback.play(item) } label: {
                Label(playback.episode?.id == item.id && playback.isPlaying ? "Pause" : "Play episode",
                      systemImage: playback.episode?.id == item.id && playback.isPlaying ? "pause.fill" : "play.fill")
            }
            .buttonStyle(.borderedProminent)
            Button {
                playback.enqueue(item)
            } label: {
                Label(playback.queue.contains(where: { $0.id == item.id }) ? "In queue" : "Add to queue",
                      systemImage: "list.bullet")
            }
            .buttonStyle(.bordered)
            .disabled(playback.queue.contains(where: { $0.id == item.id }))
            if let failure = playback.failure { Text(failure).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private var messageHistory: some View {
        if let detail {
            if detail.coverage == "partial" {
                Label("Partial capture", systemImage: "clock")
                    .font(.caption).foregroundStyle(Palette.amber)
            }
            ForEach(detail.messages) { message in
                messageCard(message.author, text: message.bodyText)
            }
            ForEach(Array(workspace.sentReplies(item.id).enumerated()), id: \.offset) { entry in
                messageCard("You · Sample reply", text: entry.element)
            }
        } else if failed {
            Text("Details could not load.")
        } else {
            ProgressView()
        }
    }

    @ViewBuilder private var articleContent: some View {
        if item.service == "RSS", let body = detail?.bodyText, body != item.summary {
            Divider()
            Text("From the publisher").font(.headline)
            Text(body).textSelection(.enabled)
        }
        if let links = detail?.related, !links.isEmpty {
            Divider()
            Text("Related coverage").font(.headline)
            ForEach(links) { linked in
                NavigationLink {
                    AnyView(DetailView(item: linked, client: client))
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(linked.title)
                        Text(linked.accountLabel).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder private var taskControls: some View {
        if item.service == "Tasks" {
            Button(workspace.completed(item.id) ? "Mark incomplete" : "Complete sample task") {
                workspace.toggleCompleted(item.id)
            }
            .buttonStyle(.borderedProminent)
            Button("Reschedule") { sheet = .reschedule }
                .buttonStyle(.bordered)
            Button("Snooze for one hour") {
                workspace.snooze(item.id, until: .now.addingTimeInterval(3600))
                dismiss()
            }
            .buttonStyle(.bordered)
        }
    }

    @ViewBuilder private var detailActions: some View {
        if item.service == "Mail" {
            mailActions
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
                .background(.regularMaterial)
        } else if item.service == "Chat" {
            action("Ask assistant", icon: "sparkles", sheet: .assistant)
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(.regularMaterial)
        }
    }

    private var mailActions: some View {
        HStack {
            action("Reply", icon: "arrowshape.turn.up.left", sheet: .reply)
            Spacer()
            archiveButton
            Spacer()
            action("Move", icon: "folder", sheet: .move)
            Spacer()
            action("Ask assistant", icon: "sparkles", sheet: .assistant)
        }
        .labelStyle(.iconOnly)
        .font(.title3)
    }

    private var archiveButton: some View {
        Button {
            workspace.file(item.id, in: "Archive")
            dismiss()
        } label: {
            Label("Archive", systemImage: "archivebox")
                .frame(minWidth: 44, minHeight: 44)
        }
    }

    @ViewBuilder private var saveArticle: some View {
        if item.service == "RSS" {
            Button { workspace.toggleSaved(item.id) } label: {
                Label(workspace.saved(item.id) ? "Remove saved" : "Save",
                      systemImage: workspace.saved(item.id) ? "bookmark.fill" : "bookmark")
            }
        }
    }

    @ViewBuilder private func sheetContent(_ current: DetailSheet) -> some View {
        switch current {
        case .reply:
            ReplyView(item: item, client: client) { workspace.appendReply($0, to: item.id) }
        case .move:
            MoveView { folder in
                workspace.file(item.id, in: folder)
                sheet = nil
                dismiss()
            }
        case .assistant:
            AssistantView(item: item, client: client)
        case .reschedule:
            RescheduleView { date in workspace.reschedule(item.id, to: date) }
        }
    }

    private func action(_ label: String, icon: String, sheet target: DetailSheet) -> some View {
        Button { sheet = target } label: {
            Label(label, systemImage: icon)
                .frame(minWidth: 44, minHeight: 44)
        }
    }

    private func messageCard(_ sender: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(sender).font(.headline)
            Text(text).textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 13))
    }
}

private struct ReplyView: View {
    let item: DaybreakItem
    let client: DemoClient
    let send: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var message = "Preparing a sample draft…"

    private var trimmed: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("From", value: item.accountLabel)
                    LabeledContent("To", value: "Sample sender")
                    LabeledContent("Subject", value: "Re: " + item.title)
                }
                Section {
                    TextEditor(text: $draft).frame(minHeight: 160).accessibilityLabel("Reply")
                } header: { Text("Sample reply") }
                footer: { Text(message + " This reply stays in the demo.") }
            }
            .navigationTitle("Reply").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send sample") { send(trimmed); dismiss() }.disabled(trimmed.isEmpty)
                }
            }
            .task {
                do {
                    let suggestion = try await client.draft(for: item, goal: "draft_reply")
                    if draft.isEmpty { draft = suggestion }
                    message = "Edit the draft before sending."
                } catch {
                    message = "A draft is unavailable. You can still write a reply."
                }
            }
        }
    }
}

private struct MoveView: View {
    let move: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var choice = "Projects"

    var body: some View {
        NavigationStack {
            Form {
                Picker("Folder", selection: $choice) {
                    ForEach(["Projects", "Later", "Archive"], id: \.self) { Text($0) }
                }
                .pickerStyle(.inline)
                Text("Folders in this demo are stored locally.").foregroundStyle(.secondary)
            }
            .navigationTitle("Move message").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Move") { move(choice) } }
            }
        }
    }
}

private struct AssistantView: View {
    let item: DaybreakItem
    let client: DemoClient
    @Environment(\.dismiss) private var dismiss
    @State private var goal = "summarize"
    @State private var result = ""
    @State private var pending = false

    var body: some View {
        NavigationStack {
            Form {
                Picker("Request", selection: $goal) {
                    Text("Summarize").tag("summarize")
                    Text("Draft a reply").tag("draft_reply")
                    Text("Suggest a folder").tag("suggest_folder")
                }
                LabeledContent("Scope", value: item.title)
                Button {
                    pending = true
                    result = ""
                    Task {
                        do { result = try await client.draft(for: item, goal: goal) }
                        catch { result = "The sample suggestion could not load." }
                        pending = false
                    }
                } label: {
                    if pending { ProgressView() } else { Text("Request sample") }
                }
                .disabled(pending)
                if !result.isEmpty {
                    Section("Result") { Text(result).textSelection(.enabled) }
                }
            }
            .navigationTitle("Ask assistant").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}


struct SourcesView: View {
    let sources: [DaybreakSource]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Sample sources") {
                    ForEach(sources) { source in
                        LabeledContent {
                            Text(source.status.capitalized).foregroundStyle(.secondary)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(source.service)
                                Text(source.accountLabel).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Sources")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
    }
}

private struct RescheduleView: View {
    let save: (Date) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now

    var body: some View {
        NavigationStack {
            Form { DatePicker("Due date", selection: $date) }
                .navigationTitle("Reschedule sample")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Save") { save(date); dismiss() } }
                }
        }
    }
}
