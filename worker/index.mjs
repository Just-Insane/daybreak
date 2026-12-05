import { fixtureActor, fixtureConnector } from "./connectors.mjs";

const send = (body, status = 200) => Response.json(body, {
  status, headers: { "Cache-Control": "no-store", "X-Content-Type-Options": "nosniff" }
});
const error = (code, message, status) => send({ code, message }, status);

export function createAPI(connector, actor) {
  return async function api(request) {
    const url = new URL(request.url);
    if (request.method === "POST" && url.pathname === "/v1/demo/suggestions") {
      let input;
      try {
        input = await request.json();
      } catch {
        return error("invalid_request", "Send a JSON request.", 400);
      }
      if (typeof input?.item_id !== "string" ||
          !["draft_reply", "summarize", "suggest_folder"].includes(input.goal)) {
        return error("invalid_request", "Choose a demo item and a supported goal.", 400);
      }
      const detail = await connector.getItem(input.item_id);
      if (!detail) return error("not_found", "Item not found.", 404);
      return send(await actor.suggest({ goal: input.goal, item: detail.item }));
    }
    if (request.method !== "GET") return error("method_not_allowed", "This demo has read-only sources.", 405);
    if (url.pathname === "/v1/health") return send({ status: "ok", mode: "fixture" });
    if (url.pathname === "/v1/sources") return send(await connector.listSources());
    if (url.pathname.startsWith("/v1/items/")) {
      const detail = await connector.getItem(url.pathname.slice("/v1/items/".length));
      return detail ? send(detail) : error("not_found", "Item not found.", 404);
    }
    if (url.pathname === "/v1/feed") {
      const items = (await connector.listItems())
        .filter(item => !["task", "event"].includes(item.kind))
        .filter(item => !url.searchParams.has("kind") || item.kind === url.searchParams.get("kind"))
        .sort((left, right) => right.occurred_at.localeCompare(left.occurred_at));
      return send({ items, new_count: 2, snapshot_id: "fixture-v1" });
    }
    if (url.pathname === "/v1/inbox") {
      const items = await connector.listItems();
      return send({
        up_next: items.filter(item => item.kind === "task"),
        agenda: items.filter(item => item.kind === "event"),
        needs_you: items.filter(item => item.kind === "mail"),
        weather: {
          location: "Sample city", summary: "Light snow", temperature_c: -2,
          observed_at: "2026-12-05T14:00:00Z", stale: false
        },
        sources: await connector.listSources()
      });
    }
    return error("not_found", "Route not found.", 404);
  };
}

const api = createAPI(fixtureConnector, fixtureActor);
export default {
  fetch(request, env) {
    if (new URL(request.url).pathname.startsWith("/v1/")) return api(request);
    return env.ASSETS.fetch(request);
  }
};
