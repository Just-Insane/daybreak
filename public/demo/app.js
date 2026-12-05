const byID = id => document.getElementById(id);
const content = byID("content");
const dialog = document.querySelector("dialog");
let tab = "inbox";
let activeItem;
let requestVersion = 0;
let detailVersion = 0;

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
  copy.append(meta, element("span", item.title, "title"), element("span", item.summary, "desc"));
  button.append(glyph, copy);
  button.addEventListener("click", () => openItem(item.id));
  return button;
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
  card.append(title, element("p", weather.location + " · Sample conditions at " + time + " UTC", "meta"));
  return card;
}

function week() {
  const strip = element("div", "", "week");
  strip.setAttribute("aria-label", "Week of November 29");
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
  const matches = item => (!kind || item.kind === kind) &&
    (!query || [item.title, item.summary, item.service, item.account_label].some(value => value.toLocaleLowerCase().includes(query)));
  const fresh = feedData.items.slice(0, feedData.new_count).filter(matches);
  const earlier = feedData.items.slice(feedData.new_count).filter(matches);
  const marker = element("p", "", "marker");
  if (fresh.length) marker.append(element("strong", fresh.length + " new"));
  marker.append(element("span", "Read up to here"));
  content.replaceChildren(...fresh.map(row));
  if (earlier.length) content.append(marker, ...earlier.map(row));
  if (!fresh.length && !earlier.length) content.append(element("p", "No items match this view.", "status"));
  byID("badge").textContent = feedData.new_count;
  byID("badge").hidden = feedData.new_count === 0;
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
      const sections = [panel("Up next", [...data.up_next, ...data.agenda]), week(), panel("Needs you", data.needs_you)];
      if (data.weather) sections.unshift(weatherCard(data.weather));
      content.replaceChildren(...sections);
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
async function openItem(id) {
  const version = ++detailVersion;
  try {
    const detail = await get("items/" + encodeURIComponent(id));
    if (version !== detailVersion) return;
    activeItem = detail.item;
    byID("detail-title").textContent = activeItem.title;
    byID("source").textContent = activeItem.service + " · " + activeItem.account_label;
    byID("coverage").textContent = detail.coverage === "partial" ? "Partial capture · sample data" : "";
    byID("suggestion").replaceChildren();
    byID("suggest").hidden = !["mail", "chat"].includes(activeItem.kind);
    const rows = detail.messages.map(message => {
      const entry = element("article", "", "message");
      entry.append(element("strong", message.author), element("p", message.body_text));
      return entry;
    });
    byID("messages").replaceChildren(...(rows.length ? rows : [element("p", detail.body_text)]));
    if (!dialog.open) dialog.showModal();
  } catch (error) {
    if (version === detailVersion) byID("status").textContent = error.message;
  }
}
byID("suggest").addEventListener("click", async () => {
  const item = activeItem;
  byID("suggestion").textContent = "Preparing a sample…";
  try {
    const result = await get("demo/suggestions", {
      method: "POST", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ item_id: item.id, goal: "draft_reply" })
    });
    if (dialog.open && activeItem === item) byID("suggestion").textContent = result.text;
  } catch (error) {
    if (dialog.open && activeItem === item) byID("suggestion").textContent = error.message;
  }
});
for (const element of document.querySelectorAll("[data-icon]")) element.append(icon(element.dataset.icon));
byID("refresh").replaceChildren(icon("refresh"));
byID("search-toggle").replaceChildren(icon("search"));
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
