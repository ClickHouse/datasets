// Receives the GitHub App's webhook deliveries and stores each one, untouched, as an object in R2.
//
// Nothing else happens here, on purpose: the Worker must answer GitHub within ten seconds, every
// time, whatever state the writer machine is in. The writer reads the bucket at its own pace
// (clickhouse_github/lib.sh, chg_ingest_webhooks), so a writer that is down for a day loses
// nothing.
//
//   POST /   a delivery: verified against WEBHOOK_SECRET (X-Hub-Signature-256), dropped unless it
//            is about a public repository, stored as
//            deliveries/YYYY/MM/DD/HH/<received ms>-<delivery GUID>.json
//   GET  /   "ok", for a health check
//
// The object is an envelope: the headers that matter, a few fields the loader would otherwise have
// to dig for, and `payload` - the request body as a string, byte for byte what GitHub signed.

const encoder = new TextEncoder();

async function hmacHex(secret, body) {
  const key = await crypto.subtle.importKey("raw", encoder.encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = await crypto.subtle.sign("HMAC", key, body);
  return [...new Uint8Array(mac)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

// constant time: a byte-by-byte comparison that stops early leaks how much of a guess was right
function equal(a, b) {
  if (a.length !== b.length) return false;
  let d = 0;
  for (let i = 0; i < a.length; i++) d |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return d === 0;
}

function pad(n, w = 2) {
  return String(n).padStart(w, "0");
}

export default {
  async fetch(request, env) {
    if (request.method === "GET") return new Response("ok\n");
    if (request.method !== "POST") return new Response("method not allowed\n", { status: 405 });
    if (!env.WEBHOOK_SECRET) return new Response("not configured\n", { status: 500 });

    const body = await request.arrayBuffer();
    const signature = request.headers.get("x-hub-signature-256") || "";
    const expected = "sha256=" + (await hmacHex(env.WEBHOOK_SECRET, body));
    if (!equal(signature, expected)) return new Response("bad signature\n", { status: 401 });

    const event = request.headers.get("x-github-event") || "";
    const delivery = request.headers.get("x-github-delivery") || crypto.randomUUID();
    let text = new TextDecoder().decode(body);
    // an App can be set to send form-encoded deliveries; the JSON is then the `payload` field
    if ((request.headers.get("content-type") || "").startsWith("application/x-www-form-urlencoded")) {
      text = new URLSearchParams(text).get("payload") || "";
    }
    let p;
    try {
      p = JSON.parse(text);
    } catch {
      return new Response("not JSON\n", { status: 400 });
    }

    // Public repositories only. Events about the organization itself (members, teams,
    // installations) carry no repository and are dropped too: they are not public information.
    const repo = p.repository;
    if (!repo || repo.private !== false || (repo.visibility && repo.visibility !== "public")) {
      return new Response("ignored\n", { status: 202 });
    }

    const now = new Date();
    const received = now.toISOString();
    const subject = p.issue || p.pull_request || p.discussion || {};
    const envelope = {
      delivery_id: delivery,
      event,
      action: typeof p.action === "string" ? p.action : "",
      received_at: received,
      repo: repo.full_name || "",
      number: Number.isInteger(subject.number) ? subject.number : 0,
      sender: (p.sender && p.sender.login) || "",
      hook_id: Number(request.headers.get("x-github-hook-id") || 0),
      installation_id: (p.installation && p.installation.id) || 0,
      payload: text,
    };
    const key =
      `deliveries/${now.getUTCFullYear()}/${pad(now.getUTCMonth() + 1)}/${pad(now.getUTCDate())}/${pad(now.getUTCHours())}/` +
      `${now.getTime()}-${delivery}.json`;
    await env.BUCKET.put(key, JSON.stringify(envelope), { httpMetadata: { contentType: "application/json" } });
    return new Response("stored\n", { status: 201 });
  },
};
