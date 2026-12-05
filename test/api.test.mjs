import test from "node:test";
import assert from "node:assert/strict";
import worker from "../worker/index.mjs";

function request(path, options) {
  return worker.fetch(new Request("https://demo.example" + path, options), {});
}

test("the public fixture exposes an inbox, ordered feed and partial chat", async () => {
  const inbox = await (await request("/v1/inbox")).json();
  assert.equal(inbox.up_next.length, 1);
  const feed = await (await request("/v1/feed")).json();
  assert.deepEqual(feed.items.map(item => item.id), ["proposal", "meetup", "library", "market", "notes", "reading"]);
  const chat = await (await request("/v1/items/meetup")).json();
  assert.equal(chat.coverage, "partial");
  assert.equal(chat.messages.length, 2);
  assert.deepEqual(chat.actions, []);
});

test("the sample actor can draft without a source write", async () => {
  const result = await request("/v1/demo/suggestions", {
    method: "POST", body: JSON.stringify({ item_id: "proposal", goal: "draft_reply" })
  });
  assert.equal(result.status, 200);
  assert.match((await result.json()).text, /Thanks/);
  assert.equal((await request("/v1/actions", { method: "POST" })).status, 405);
});
