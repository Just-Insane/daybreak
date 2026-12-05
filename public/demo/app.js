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
function row(item) {
  const button = element("button", "", "row");
  button.append(
    element("span", item.service + " · " + item.account_label, "meta"),
    element("span", item.title, "title"),
    element("span", item.summary, "desc")
  );
  button.addEventListener("click", () => openItem(item.id));
  return button;
}
async function load() {
  const version = ++requestVersion;
  const selected = tab;
  byID("status").textContent = "Loading…";
  try {
    const data = await get(selected);
    if (version !== requestVersion) return;
    content.replaceChildren();
    if (selected === "inbox") {
      for (const [title, key] of [["Up next", "up_next"], ["Agenda", "agenda"], ["Needs you", "needs_you"]]) {
        content.append(element("h2", title), ...data[key].map(row));
      }
    } else {
      const marker = element("p", "Read up to here", "marker");
      content.append(...data.items.slice(0, data.new_count).map(row), marker,
        ...data.items.slice(data.new_count).map(row));
      byID("badge").textContent = data.new_count;
      byID("badge").hidden = data.new_count === 0;
    }
    byID("status").textContent = "";
  } catch (error) {
    if (version === requestVersion) byID("status").textContent = error.message;
  }
}
function select(next) {
  tab = next;
  content.replaceChildren();
  byID("heading").textContent = tab === "inbox" ? "Inbox" : "Feed";
  byID("description").textContent = tab === "inbox"
    ? "See what’s coming up and what needs you." : "A single timeline across your sources.";
  for (const name of ["inbox", "feed"]) {
    if (name === tab) byID(name).setAttribute("aria-current", "page");
    else byID(name).removeAttribute("aria-current");
  }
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
byID("refresh").addEventListener("click", load);
byID("inbox").addEventListener("click", () => select("inbox"));
byID("feed").addEventListener("click", () => select("feed"));
load();
