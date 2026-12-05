const byID = id => document.getElementById(id);
const content = byID("content");
const dialog = byID("detail");
let tab = "inbox";
let activeItem;
let requestVersion = 0;
let detailVersion = 0;
let activeDetail;
let inboxData;
const stateKey = "daybreak.workspace.v1";
const emptyState = { saved: [], filed: {}, completed: [], replies: {}, due: {}, snoozed: {}, caughtUp: false };
let workspace;
try { workspace = { ...emptyState, ...JSON.parse(localStorage.getItem(stateKey) ?? "{}") }; }
catch { workspace = { ...emptyState }; }
function saveWorkspace() {
  try { localStorage.setItem(stateKey, JSON.stringify(workspace)); } catch { }
}
function toggleMembership(key, id) {
  workspace[key] = workspace[key].includes(id) ? workspace[key].filter(value => value !== id) : [...workspace[key], id];
  saveWorkspace();
}

function element(tag, value, className) {
  const node = document.createElement(tag);
  node.textContent = value;
  if (className) node.className = className;
  return node;
}
async function get(path, options) {
  const response = await fetch("/v1/" + path, options);
  if (!response.ok) throw new Error("The demo could not load this request.");
  return response.json();
}
const iconPaths = {
  inbox: "M3 14l3-8h12l3 8v5H3z M3 14h5l2 2h4l2-2h5",
  feed: "M3 9l9-5 9 5-9 5z M3 13l9 5 9-5 M3 17l9 5 9-5",
  mail: "M3 6h18v12H3z M3 7l9 7 9-7",
  chat: "M4 5h16v12H9l-5 4z M8 10h8 M8 13h5",
  article: "M5 4h14v16H5z M8 8h8 M8 12h8 M8 16h5",
  event: "M4 6h16v14H4z M4 10h16 M8 3v5 M16 3v5",
  task: "M5 5h14v14H5z",
  search: "M15.5 15.5l5 5 M17 10.5a6.5 6.5 0 1 1-13 0 6.5 6.5 0 0 1 13 0",
  refresh: "M20 10a8 8 0 1 0-.8 6 M20 5v5h-5",
  episode: "M5 10v4 M9 6v12 M13 4v16 M17 7v10 M21 10v4",
  weather: "M12 3v18 M4.2 7.5l15.6 9 M4.2 16.5l15.6-9"
};

function icon(kind) {
  const namespace = "http://www.w3.org/2000/svg";
  const graphic = document.createElementNS(namespace, "svg");
  graphic.setAttribute("viewBox", "0 0 24 24");
  graphic.setAttribute("fill", "none");
  graphic.setAttribute("stroke", "currentColor");
  graphic.setAttribute("stroke-width", "1.7");
  graphic.setAttribute("stroke-linecap", "round");
  graphic.setAttribute("stroke-linejoin", "round");
  graphic.setAttribute("aria-hidden", "true");
  const path = document.createElementNS(namespace, "path");
  path.setAttribute("d", iconPaths[kind] ?? iconPaths.article);
  graphic.append(path);
  return graphic;
}

const timeFormat = new Intl.DateTimeFormat("en", {timeStyle: "short", timeZone: "UTC"});

function row(item) {
  const button = element("button", "", "row");
  button.type = "button";
  const glyph = element("span", "", "source-icon");
  glyph.dataset.kind = item.kind;
  glyph.append(icon(item.kind));
  const meta = element("span", "", "meta row-meta");
  const time = element("time", timeFormat.format(new Date(item.occurred_at)));
  time.dateTime = item.occurred_at;
  meta.append(element("span", item.service + " · " + item.account_label), time);
  const copy = element("span", "", "row-copy");
  const due = workspace.due[item.id];
  const summary = due ? "Due " + new Date(due).toLocaleString() : item.summary;
  copy.append(meta, element("span", item.title, "title"), element("span", summary, "desc"));
  button.append(glyph, copy);
  button.addEventListener("click", () => openItem(item.id));
  if (item.kind !== "episode") return button;
  const wrap = element("div", "", "episode-row");
  const play = control("▶", togglePlayer);
  play.setAttribute("aria-label", "Play " + item.title);
  play.className = "icon-button episode-play";
  wrap.append(button, play);
  return wrap;
}

function panel(title, items) {
  const group = element("section", "", "panel");
  group.append(element("h2", title), ...items.map(row));
  return group;
}

function weatherCard(weather) {
  const card = element("details", "", "weather");
  const title = element("summary", "");
  title.append(icon("weather"), element("span", weather.temperature_c + "° · " + weather.summary));
  const time = timeFormat.format(new Date(weather.observed_at));
  const forecast = element("div", "", "forecast");
  for (const [name, degrees] of [["10 AM", "−2°"], ["Noon", "0°"], ["2 PM", "1°"]]) {
    const hour = element("div", "", "forecast-hour");
    hour.append(element("span", name, "meta"), element("strong", degrees));
    forecast.append(hour);
  }
  card.append(title, element("p", weather.location + " · Sample conditions at " + time + " UTC", "meta"),
    forecast, element("p", "Sun −4° / 2° · Mon −2° / 3° · Tue −5° / 1°", "meta"));
  return card;
}

function week() {
  const strip = element("button", "", "week");
  strip.type = "button";
  strip.setAttribute("aria-label", "Open calendar, week of November 29");
  strip.addEventListener("click", openCalendar);
  ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].forEach((day, index) => {
    const cell = element("div", day, "day");
    cell.append(element("strong", [29, 30, 1, 2, 3, 4, 5][index]));
    if (index === 6) cell.setAttribute("aria-current", "date");
    strip.append(cell);
  });
  return strip;
}

let feedData = null;
function renderFeed() {
  if (!feedData || tab !== "feed") return;
  const kind = byID("kind").value;
  const query = byID("search").value.trim().toLocaleLowerCase();
  const matches = item => !workspace.filed[item.id] &&
    (!kind || (kind === "saved" ? workspace.saved.includes(item.id) : item.kind === kind)) &&
    (!query || [item.title, item.summary, item.service, item.account_label].some(value => value.toLocaleLowerCase().includes(query)));
  const threshold = workspace.caughtUp ? 0 : feedData.new_count;
  const fresh = feedData.items.slice(0, threshold).filter(matches);
  const earlier = feedData.items.slice(threshold).filter(matches);
  const marker = element("p", "", "marker");
  if (fresh.length) marker.append(element("strong", fresh.length + " new"));
  marker.append(element("span", "Read up to here"));
  content.replaceChildren();
  if (kind === "article" && !query) {
    const briefing = control("Read the daily briefing", () => {
      byID("briefing-items").replaceChildren(...[...fresh, ...earlier].map(item => {
        const entry = row(item);
        entry.addEventListener("click", () => byID("briefing").close(), { once: true });
        return entry;
      }));
      byID("briefing").showModal();
    });
    briefing.className = "catch-up";
    content.append(briefing);
  }
  content.append(...fresh.map(row));
  if (earlier.length) content.append(...(workspace.caughtUp ? [] : [marker]), ...earlier.map(row));
  if (!fresh.length && !earlier.length) content.append(element("p", "No items match this view.", "status"));
  const count = feedData.items.slice(0, threshold).filter(item => !workspace.filed[item.id]).length;
  byID("badge").textContent = count;
  byID("badge").hidden = count === 0;
  const catchUp = element("button", workspace.caughtUp ? "Reset sample read marker" : "Mark caught up", "catch-up");
  catchUp.type = "button";
  catchUp.addEventListener("click", () => {
    workspace.caughtUp = !workspace.caughtUp;
    saveWorkspace();
    renderFeed();
    content.querySelector(".catch-up")?.focus();
  });
  if (feedData.items.length) content.append(catchUp);
}

async function load({ refresh = false } = {}) {
  const version = ++requestVersion;
  const selected = tab;
  byID("refresh-strip").hidden = !refresh || selected !== "feed";
  byID("status").textContent = refresh ? "Refreshing…" : (content.childElementCount ? "" : "Loading…");
  try {
    const data = await get(selected);
    if (version !== requestVersion) return;
    if (selected === "inbox") {
      inboxData = data;
      renderInbox();
    } else {
      feedData = data;
      renderFeed();
    }
    byID("status").textContent = "";
  } catch (error) {
    if (version === requestVersion) byID("status").textContent = error.message;
  } finally {
    if (version === requestVersion) byID("refresh-strip").hidden = true;
  }
}

function select(next) {
  if (tab === next) return;
  tab = next;
  const feed = tab === "feed";
  document.body.dataset.view = tab;
  content.replaceChildren();
  byID("heading").textContent = feed ? "Feed" : "Inbox";
  byID("date").hidden = feed;
  byID("demo-settings").hidden = feed;
  byID("kind").parentElement.hidden = !feed;
  byID("search-toggle").hidden = !feed;
  byID("search").hidden = !feed || byID("search-toggle").getAttribute("aria-expanded") === "false";
  for (const name of ["inbox", "feed"]) {
    if (name === tab) byID(name).setAttribute("aria-current", "page");
    else byID(name).removeAttribute("aria-current");
  }
  window.scrollTo(0, 0);
  if (feed) renderFeed();
  load();
}
function renderInbox() {
  if (!inboxData || tab !== "inbox") return;
  const data = inboxData;
  const sections = [
    panel("Up next", [...data.up_next.filter(item => !workspace.completed.includes(item.id) && (workspace.snoozed[item.id] ?? 0) <= Date.now()), ...data.agenda]),
    week(),
    panel("Needs you", data.needs_you.filter(item => !workspace.filed[item.id]))
  ];
  if (data.weather) sections.unshift(weatherCard(data.weather));
  content.replaceChildren(...sections);
}

function openCalendar() {
  const calendar = byID("calendar");
  const grid = byID("calendar-grid");
  grid.replaceChildren(...["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].map(day => element("span", day, "meta")));
  grid.append(element("span", ""), element("span", ""));
  const buttons = [];
  function selectDay(day) {
    for (const [index, button] of buttons.entries()) button.setAttribute("aria-pressed", String(index + 1 === day));
    const date = new Date(2026, 11, day);
    byID("agenda-date").textContent = new Intl.DateTimeFormat("en", { dateStyle: "full" }).format(date);
    byID("agenda-items").replaceChildren(...(day === 5 ? (inboxData?.agenda ?? []).map(item => {
      const event = row(item);
      event.addEventListener("click", () => calendar.close(), { once: true });
      return event;
    }) : [element("p", "No sample events", "meta")]));
  }
  for (let day = 1; day <= 31; day++) {
    const button = element("button", String(day));
    button.type = "button";
    button.addEventListener("click", () => selectDay(day));
    buttons.push(button);
    grid.append(button);
  }
  selectDay(5);
  calendar.showModal();
}

function renderMessages(detail) {
  const messages = [...detail.messages, ...(workspace.replies[detail.item.id] ?? []).map(body_text => ({
    author: "You · Sample reply", body_text
  }))];
  const rows = messages.map(message => {
    const entry = element("article", "", "message");
    entry.append(element("strong", message.author), element("p", message.body_text));
    return entry;
  });
  byID("messages").replaceChildren(...(rows.length ? rows : [element("p", detail.body_text)]));
  if (detail.related?.length) {
    byID("messages").append(element("h3", "Related coverage"), ...detail.related.map(row));
  }
}

async function openItem(id) {
  const version = ++detailVersion;
  try {
    const detail = await get("items/" + encodeURIComponent(id));
    if (version !== detailVersion) return;
    activeItem = detail.item;
    byID("detail-title").textContent = activeItem.title;
    byID("source").textContent = activeItem.service + " · " + activeItem.account_label;
    byID("coverage").textContent = detail.coverage === "partial" ? "Partial capture · sample data" : "";
    activeDetail = detail;
    byID("suggestion").replaceChildren();
    byID("detail-work").replaceChildren();
    byID("detail-work").hidden = true;
    for (const id of ["reply", "archive", "move"]) byID(id).hidden = activeItem.kind !== "mail";
    byID("suggest").hidden = !["mail", "chat"].includes(activeItem.kind);
    byID("save").hidden = activeItem.kind !== "article";
    byID("save").textContent = workspace.saved.includes(id) ? "Remove saved" : "Save";
    for (const id of ["complete", "reschedule", "snooze"]) byID(id).hidden = activeItem.kind !== "task";
    byID("complete").textContent = workspace.completed.includes(id) ? "Mark incomplete" : "Complete sample task";
    byID("play-detail").hidden = activeItem.kind !== "episode";
    byID("queue-detail").hidden = activeItem.kind !== "episode";
    updateQueue();
    renderMessages(detail);
    if (!dialog.open) dialog.showModal();
  } catch (error) {
    if (version === detailVersion) byID("status").textContent = error.message;
  }
}
async function suggest(item, goal) {
  return get("demo/suggestions", {
    method: "POST", headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ item_id: item.id, goal })
  });
}

function detailWork(...nodes) {
  const area = byID("detail-work");
  area.replaceChildren(...nodes);
  area.hidden = false;
  byID("suggestion").textContent = "";
}

function control(label, action) {
  const button = element("button", label);
  button.type = "button";
  button.addEventListener("click", action);
  return button;
}

byID("suggest").addEventListener("click", () => {
  const item = activeItem;
  const choice = document.createElement("select");
  choice.setAttribute("aria-label", "Assistant request");
  for (const [value, label] of [["summarize", "Summarize"], ["draft_reply", "Draft a reply"], ["suggest_folder", "Suggest a folder"]]) {
    const option = element("option", label);
    option.value = value;
    choice.append(option);
  }
  const request = control("Request sample", async () => {
    request.disabled = true;
    byID("suggestion").textContent = "Preparing a sample…";
    try {
      const result = await suggest(item, choice.value);
      if (dialog.open && activeItem === item && request.isConnected) byID("suggestion").textContent = result.text;
    } catch (error) {
      if (dialog.open && activeItem === item && request.isConnected) byID("suggestion").textContent = error.message;
    } finally { request.disabled = false; }
  });
  detailWork(choice, request);
  choice.focus();
});

byID("reply").addEventListener("click", async () => {
  const item = activeItem;
  const draft = document.createElement("textarea");
  draft.setAttribute("aria-label", "Sample reply");
  draft.rows = 5;
  const send = control("Send sample", () => {
    const text = draft.value.trim();
    if (!text) return;
    workspace.replies[item.id] = [...(workspace.replies[item.id] ?? []), text];
    saveWorkspace();
    renderMessages(activeDetail);
    detailWork();
    byID("detail-work").hidden = true;
    byID("suggestion").textContent = "Sample reply added to this thread.";
    byID("reply").focus();
  });
  send.disabled = true;
  draft.addEventListener("input", () => { send.disabled = !draft.value.trim(); });
  detailWork(element("p", "To: Sample sender · This reply stays in the demo.", "meta"), draft, send);
  draft.focus();
  try {
    const result = await suggest(item, "draft_reply");
    if (draft.isConnected && !draft.value) draft.value = result.text;
    send.disabled = !draft.value.trim();
  } catch {
    if (draft.isConnected) byID("suggestion").textContent = "A draft is unavailable. You can still write a reply.";
  }
});

function file(folder) {
  workspace.filed[activeItem.id] = folder;
  saveWorkspace();
  dialog.close();
  if (tab === "feed") renderFeed();
  else renderInbox();
  byID("status").textContent = "Sample message moved to " + folder + ".";
  byID(tab).focus();
}
byID("archive").addEventListener("click", () => file("Archive"));
byID("move").addEventListener("click", () => {
  const select = document.createElement("select");
  select.setAttribute("aria-label", "Folder");
  select.append(...["Projects", "Later", "Archive"].map(folder => element("option", folder)));
  detailWork(select, control("Move sample", () => file(select.value)));
  select.focus();
});
byID("save").addEventListener("click", () => {
  toggleMembership("saved", activeItem.id);
  byID("save").textContent = workspace.saved.includes(activeItem.id) ? "Remove saved" : "Save";
  if (byID("kind").value === "saved") renderFeed();
});
byID("complete").addEventListener("click", () => {
  toggleMembership("completed", activeItem.id);
  byID("complete").textContent = workspace.completed.includes(activeItem.id) ? "Mark incomplete" : "Complete sample task";
  renderInbox();
});

byID("reschedule").addEventListener("click", () => {
  const item = activeItem;
  const date = document.createElement("input");
  date.type = "datetime-local";
  date.setAttribute("aria-label", "New sample due date");
  const save = control("Save due date", () => {
    if (!date.value || !Number.isFinite(new Date(date.value).getTime())) return;
    workspace.due[item.id] = new Date(date.value).toISOString();
    saveWorkspace();
    renderInbox();
    byID("suggestion").textContent = "Sample due date updated.";
  });
  detailWork(date, save);
  date.focus();
});
byID("snooze").addEventListener("click", () => {
  workspace.snoozed[activeItem.id] = Date.now() + 3_600_000;
  saveWorkspace();
  dialog.close();
  renderInbox();
  byID("status").textContent = "Sample task snoozed for one hour.";
});

const audio = byID("episode-audio");
const sampleAudio = fetch("/media/daybreak-sample.mp3").then(async response => {
  if (!response.ok) return null;
  const blob = await response.blob();
  return URL.createObjectURL(blob);
}).catch(() => null);
const mini = byID("mini-player");
const player = byID("player");
let sleepTimer;
let queued = false;

function updateQueue() {
  byID("queue-detail").disabled = queued;
  byID("queue-detail").textContent = queued ? "In queue" : "Add to queue";
  const items = byID("queue-items");
  if (queued) {
    items.replaceChildren(element("p", "A quieter downtown"), control("Play now", playQueued),
      control("Remove from queue", () => { queued = false; updateQueue(); }));
  } else {
    items.replaceChildren(element("p", "Queue is empty.", "meta"));
  }
}

function playQueued() {
  queued = false;
  updateQueue();
  audio.pause();
  audio.currentTime = 0;
  togglePlayer();
}

byID("queue-detail").addEventListener("click", () => { queued = true; updateQueue(); });
audio.addEventListener("ended", () => { if (queued) playQueued(); });
const clock = seconds => Math.floor(seconds / 60) + ":" + String(Math.floor(seconds % 60)).padStart(2, "0");
function updatePlayer() {
  for (const id of ["mini-toggle", "player-toggle"]) {
    byID(id).textContent = audio.paused ? "▶" : "Ⅱ";
    byID(id).setAttribute("aria-label", audio.paused ? "Play episode" : "Pause episode");
  }
  if (Number.isFinite(audio.duration)) {
    byID("seek").max = audio.duration;
    byID("duration").textContent = clock(audio.duration);
  }
  byID("elapsed").textContent = clock(audio.currentTime);
  if (document.activeElement !== byID("seek")) byID("seek").value = audio.currentTime;
}
async function togglePlayer() {
  mini.hidden = false;
  document.body.classList.add("has-player");
  if (!audio.paused) { audio.pause(); return; }
  try {
    if (!audio.getAttribute("src")) {
      const url = await sampleAudio;
      if (!url) throw new Error("Audio unavailable");
      audio.src = url;
    }
    await audio.play();
  } catch {
    byID("status").textContent = "Sample audio could not start.";
  }
}
audio.addEventListener("loadedmetadata", () => {
  try {
    const saved = Number(localStorage.getItem("daybreak.audioPosition"));
    if (Number.isFinite(saved) && saved > 0 && saved < audio.duration) audio.currentTime = saved;
  } catch { }
  updatePlayer();
});
for (const event of ["play", "pause", "timeupdate", "ended"]) audio.addEventListener(event, updatePlayer);
audio.addEventListener("timeupdate", () => {
  try { localStorage.setItem("daybreak.audioPosition", String(audio.ended ? 0 : Math.floor(audio.currentTime))); } catch { }
});
for (const id of ["mini-toggle", "player-toggle", "play-detail"]) byID(id).addEventListener("click", togglePlayer);
byID("expand-player").addEventListener("click", () => player.showModal());
byID("rewind").addEventListener("click", () => { audio.currentTime = Math.max(0, audio.currentTime - 15); });
byID("forward").addEventListener("click", () => { audio.currentTime = Math.min(audio.duration, audio.currentTime + 30); });
byID("seek").addEventListener("input", event => { audio.currentTime = Number(event.target.value); });
byID("rate").addEventListener("change", event => { audio.playbackRate = Number(event.target.value); });
byID("sleep-timer").addEventListener("change", event => {
  clearTimeout(sleepTimer);
  const minutes = Number(event.target.value);
  if (minutes) sleepTimer = setTimeout(() => {
    audio.pause();
    byID("sleep-timer").value = "0";
  }, minutes * 60_000);
});

for (const element of document.querySelectorAll("[data-icon]")) element.append(icon(element.dataset.icon));
byID("refresh").replaceChildren(icon("refresh"));
byID("search-toggle").replaceChildren(icon("search"));
byID("demo-settings").addEventListener("click", async () => {
  byID("settings").showModal();
  const list = byID("sources");
  list.replaceChildren(element("p", "Loading sources…", "meta"));
  try {
    const sources = await get("sources");
    list.replaceChildren(...sources.map(source => {
      const line = element("p", "", "source-status");
      line.append(element("span", source.service + " · " + source.account_label),
        element("span", source.status, "meta"));
      return line;
    }));
  } catch (error) {
    list.replaceChildren(element("p", error.message, "meta"));
  }
});
byID("reset-workspace").addEventListener("click", () => {
  workspace = { ...emptyState };
  saveWorkspace();
  byID("settings").close();
  renderInbox();
  byID("status").textContent = "Sample workspace reset.";
});
byID("refresh").addEventListener("click", () => load({ refresh: true }));
byID("kind").addEventListener("change", renderFeed);
byID("search").addEventListener("input", renderFeed);
byID("search-toggle").addEventListener("click", () => {
  const input = byID("search");
  input.hidden = !input.hidden;
  byID("search-toggle").setAttribute("aria-expanded", String(!input.hidden));
  if (!input.hidden) input.focus();
  else {
    input.value = "";
    renderFeed();
  }
});
byID("inbox").addEventListener("click", () => select("inbox"));
byID("feed").addEventListener("click", () => select("feed"));
load();
