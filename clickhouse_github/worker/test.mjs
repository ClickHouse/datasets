// Tests the Worker without Cloudflare: Node 18+ has fetch's Request/Response and Web Crypto.
//   node clickhouse_github/worker/test.mjs
import assert from "node:assert/strict";
import { createHmac } from "node:crypto";
import worker from "./src/index.js";

const secret = "test-secret";
const stored = new Map();
const env = { WEBHOOK_SECRET: secret, BUCKET: { put: async (k, v) => stored.set(k, v) } };

function delivery(event, payload, { sign = secret, contentType = "application/json", id = "d-1" } = {}) {
  const body = contentType.startsWith("application/json") ? JSON.stringify(payload)
    : "payload=" + encodeURIComponent(JSON.stringify(payload));
  return new Request("https://hook.example/", {
    method: "POST", body,
    headers: {
      "content-type": contentType, "x-github-event": event, "x-github-delivery": id, "x-github-hook-id": "42",
      "x-hub-signature-256": "sha256=" + createHmac("sha256", sign).update(body).digest("hex"),
    },
  });
}

const publicRepo = { full_name: "ClickHouse/ClickHouse", private: false, visibility: "public" };

// a public issue comment is stored, under the hour it arrived, with the body byte for byte
{
  const p = { action: "deleted", issue: { number: 7 }, comment: { body: "bye ✓" }, repository: publicRepo, sender: { login: "u" }, installation: { id: 9 } };
  const r = await worker.fetch(delivery("issue_comment", p, { id: "abc" }), env);
  assert.equal(r.status, 201);
  assert.equal(stored.size, 1);
  const [key, value] = [...stored][0];
  assert.match(key, /^deliveries\/\d{4}\/\d\d\/\d\d\/\d\d\/\d+-abc\.json$/);
  const e = JSON.parse(value);
  assert.deepEqual([e.event, e.action, e.repo, e.number, e.sender, e.hook_id, e.installation_id], ["issue_comment", "deleted", "ClickHouse/ClickHouse", 7, "u", 42, 9]);
  assert.equal(e.payload, JSON.stringify(p));
}
// form-encoded deliveries work too
{
  stored.clear();
  const r = await worker.fetch(delivery("star", { action: "created", repository: publicRepo }, { contentType: "application/x-www-form-urlencoded" }), env);
  assert.equal(r.status, 201);
  assert.equal(JSON.parse([...stored.values()][0]).event, "star");
}
// a wrong signature is refused and nothing is stored
{
  stored.clear();
  const r = await worker.fetch(delivery("issues", { action: "opened", repository: publicRepo }, { sign: "wrong" }), env);
  assert.equal(r.status, 401);
  assert.equal(stored.size, 0);
}
// private and internal repositories, and events with no repository, are dropped
for (const repository of [{ full_name: "ClickHouse/secret", private: true }, { full_name: "ClickHouse/x", private: false, visibility: "internal" }, undefined]) {
  stored.clear();
  const r = await worker.fetch(delivery("issues", { action: "opened", repository }), env);
  assert.equal(r.status, 202);
  assert.equal(stored.size, 0);
}
// a repository object without `private` is not assumed public
{
  stored.clear();
  const r = await worker.fetch(delivery("issues", { action: "opened", repository: { full_name: "a/b" } }), env);
  assert.equal(r.status, 202);
  assert.equal(stored.size, 0);
}
// health check, and an unconfigured Worker refuses rather than storing unverified data
assert.equal((await worker.fetch(new Request("https://hook.example/"), env)).status, 200);
assert.equal((await worker.fetch(delivery("issues", { repository: publicRepo }), { BUCKET: env.BUCKET })).status, 500);
console.log("worker: all tests passed");
