/**
 * A connector owns native identity and credentials. A private deployment can
 * implement these operations without changing the HTTP client.
 * @typedef {{
 *   listSources(): Promise<object[]>,
 *   listItems(): Promise<object[]>,
 *   getItem(id: string): Promise<object | undefined>
 * }} ReadConnector
 *
 * An actor receives scoped context and returns a suggestion. Delivery of an
 * external action belongs to a separately authorized connector.
 * @typedef {{ suggest(request: {
 *   goal: "draft_reply" | "summarize" | "suggest_folder",
 *   item: object
 * }): Promise<{text: string}> }} Actor
 */

const sources = [
  { id: "mail", service: "Mail", account_label: "Personal", status: "current", capabilities: ["read"] },
  { id: "chat", service: "Chat", account_label: "Community", status: "partial", capabilities: ["read"] },
  { id: "rss", service: "RSS", account_label: "Weekend Journal", status: "current", capabilities: ["read"] },
  { id: "podcast", service: "Podcast", account_label: "City Signals", status: "current", capabilities: ["read"] },
  { id: "calendar", service: "Calendar", account_label: "Personal", status: "current", capabilities: ["read"] },
  { id: "tasks", service: "Tasks", account_label: "Projects", status: "current", capabilities: ["read"] }
];

function item(id, sourceID, kind, title, summary, occurredAt) {
  const source = sources.find(candidate => candidate.id === sourceID);
  return {
    id, source_id: sourceID, kind, title, summary,
    service: source.service, account_label: source.account_label,
    occurred_at: occurredAt, revision: "1"
  };
}

const items = [
  item("proposal", "mail", "mail", "Review the garden proposal", "Comments would be helpful before Tuesday.", "2026-12-05T14:42:00Z"),
  item("meetup", "chat", "chat", "The meetup moved to 2 pm", "Two updates in the neighbourhood group.", "2026-12-05T14:25:00Z"),
  item("library", "rss", "article", "Library extends weekend hours", "The central branch will stay open later on Sundays.", "2026-12-05T13:30:00Z"),
  item("market", "rss", "article", "Winter market opens Friday", "Local makers return to the riverside market this weekend.", "2026-12-05T12:40:00Z"),
  item("notes", "chat", "chat", "Weekend build notes", "A quick look at what shipped and what comes next.", "2026-12-05T11:30:00Z"),
  item("reading", "podcast", "episode", "A quieter downtown", "A fictional episode with an original sample audio track.", "2026-12-05T10:20:00Z"),
  item("check-in", "calendar", "event", "Project check-in", "10:00 AM · 30 minutes", "2026-12-05T15:00:00Z"),
  item("review", "tasks", "task", "Read the revised proposal", "Due by noon", "2026-12-05T17:00:00Z")
];

const articles = {
  library: "The library is continuing its weekend pilot at the central branch. The extended Sunday hours are part of a fictional community bulletin included with this demo.",
  market: "Visitors to the fictional riverside market can browse the maker stalls from Friday through Sunday."
};

const messages = {
  proposal: [
    { id: "request", author: "Sample sender", sent_at: "2026-12-04T14:00:00Z", body_text: "The garden proposal is ready for review." },
    { id: "follow-up", author: "Sample sender", sent_at: "2026-12-05T14:42:00Z", body_text: "Could you send comments by Tuesday?" }
  ],
  meetup: [
    { id: "time", author: "Group member", sent_at: "2026-12-05T14:20:00Z", body_text: "Let’s move the meetup to 2 pm." },
    { id: "reply", author: "Group member", sent_at: "2026-12-05T14:25:00Z", body_text: "2 pm works for me." }
  ]
};

/** @type {ReadConnector} */
export const fixtureConnector = {
  async listSources() { return sources; },
  async listItems() { return items; },
  async getItem(id) {
    const record = items.find(candidate => candidate.id === id);
    if (!record) return undefined;
    return {
      item: record, coverage: record.kind === "chat" ? "partial" : "complete",
      actions: [], ...(record.kind === "episode" ? { media_url: "/media/daybreak-sample.mp3" } : {}), messages: messages[id] ?? [], body_text: articles[id] ?? record.summary,
      ...(id === "library" ? { related: items.filter(candidate => candidate.id === "market") } : {})
    };
  }
};

/** @type {Actor} */
export const fixtureActor = {
  async suggest({ goal, item }) {
    const suggestions = {
      draft_reply: "Thanks for the update. I’ll take a look and follow up soon.",
      summarize: item.summary,
      suggest_folder: "Projects"
    };
    return { text: suggestions[goal] };
  }
};
