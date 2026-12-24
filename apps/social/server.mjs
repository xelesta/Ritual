import { createServer } from "node:http";
import { DatabaseSync } from "node:sqlite";
import {
  randomBytes,
  createHash,
  createCipheriv,
  createDecipheriv,
} from "node:crypto";
import { pathToFileURL } from "node:url";
import { platforms, providers } from "./providers.mjs";

const random = () => randomBytes(32).toString("hex");
const hash = (s) => createHash("sha256").update(s).digest("hex");
const valid = (s) => typeof s === "string" && /^[0-9a-f]{64}$/.test(s);
const minute = 60000;
export function createBridge(config, api = providers(config)) {
  if (
    !valid(config.SOCIAL_KEY) ||
    new URL(config.ORIGIN).origin !== config.ORIGIN ||
    !config.ORIGIN.startsWith("https://")
  )
    throw Error("Configure ORIGIN and SOCIAL_KEY");
  const key = Buffer.from(config.SOCIAL_KEY, "hex");
  const db = new DatabaseSync(config.SOCIAL_DB || "social.sqlite");
  db.exec(
    "PRAGMA secure_delete=ON; CREATE TABLE IF NOT EXISTS grants (id TEXT PRIMARY KEY, payload TEXT NOT NULL, expires INTEGER NOT NULL)",
  );
  function save(id, auth) {
    if (!Number.isFinite(auth.expires) || auth.expires <= Date.now())
      throw Error("Invalid expiry");
    const iv = randomBytes(12);
    const cipher = createCipheriv("aes-256-gcm", key, iv);
    cipher.setAAD(Buffer.from(id));
    const payload = Buffer.concat([
      iv,
      cipher.update(JSON.stringify(auth)),
      cipher.final(),
      cipher.getAuthTag(),
    ]);
    db.prepare("INSERT OR REPLACE INTO grants VALUES(?,?,?)").run(
      id,
      payload.toString("base64"),
      Date.now() + 60 * 24 * 60 * minute,
    );
  }
  function restore(id) {
    const row = db
      .prepare("SELECT payload FROM grants WHERE id=? AND expires>?")
      .get(id, Date.now());
    if (!row) return;
    const raw = Buffer.from(row.payload, "base64");
    const cipher = createDecipheriv("aes-256-gcm", key, raw.subarray(0, 12));
    cipher.setAAD(Buffer.from(id));
    cipher.setAuthTag(raw.subarray(-16));
    return JSON.parse(
      Buffer.concat([cipher.update(raw.subarray(12, -16)), cipher.final()]),
    );
  }
  const tickets = new Map(),
    busy = new Set();
  const cleanup = () => {
    for (const [id, item] of tickets)
      if (item.expires < Date.now()) tickets.delete(id);
    db.prepare("DELETE FROM grants WHERE expires<=?").run(Date.now());
  };
  const clock = setInterval(cleanup, minute).unref();
  const server = createServer(async (req, res) => {
    res.setHeader("Cache-Control", "no-store");
    res.setHeader("Referrer-Policy", "no-referrer");
    res.setHeader("X-Content-Type-Options", "nosniff");
    const respond = (code, body = {}) => {
      res.writeHead(code, { "Content-Type": "application/json" });
      res.end(JSON.stringify(body));
    };
    const redirect = (location) => {
      res.writeHead(302, { Location: location });
      res.end();
    };
    try {
      const { pathname, searchParams: q } = new URL(req.url, config.ORIGIN);
      if (pathname === "/social/status" && req.method === "GET")
        return respond(200, { providers: platforms.filter(api.available) });
      const match =
        /^\/social\/(instagram|tiktok)\/(start|callback|claim|videos|disconnect)$/.exec(
          pathname,
        );
      if (!match || !api.available(match[1])) return respond(404);
      const [, network, action] = match;
      const cookie = "__Host-ritual-" + network;
      if (action === "start" && req.method === "GET") {
        const challenge = q.get("challenge");
        if (!valid(challenge) || tickets.size >= 1000) return respond(400);
        const state = random(),
          browser = random();
        tickets.set(state, {
          challenge,
          network,
          browser,
          expires: Date.now() + 10 * minute,
        });
        res.setHeader(
          "Set-Cookie",
          cookie +
            "=" +
            browser +
            "; Secure; HttpOnly; SameSite=Lax; Path=/; Max-Age=600",
        );
        return redirect(api.authorize(network, state));
      }
      if (action === "callback" && req.method === "GET") {
        const state = q.get("state"),
          flow = tickets.get(state);
        if (
          !flow?.browser ||
          flow.network !== network ||
          flow.expires < Date.now() ||
          !req.headers.cookie
            ?.split(/; */)
            .includes(cookie + "=" + flow.browser)
        )
          return respond(400);
        tickets.delete(state);
        const back =
          "ritual-local://social/" + network + "?challenge=" + flow.challenge;
        const code = q.get("code");
        if (!code || q.has("error")) return redirect(back + "&error=denied");
        const ticket = random();
        tickets.set(ticket, {
          challenge: flow.challenge,
          network,
          code,
          expires: Date.now() + minute,
        });
        return redirect(back + "&ticket=" + ticket);
      }
      if (req.method !== "POST") return respond(405);
      const proof = req.headers.authorization?.match(
        /^Bearer ([a-f0-9]{64})$/,
      )?.[1];
      if (!proof) return respond(401);
      if (action === "claim") {
        const ticket = req.headers["x-ritual-ticket"],
          flow = tickets.get(ticket);
        if (
          !flow?.code ||
          flow.network !== network ||
          flow.expires < Date.now() ||
          hash(proof) !== flow.challenge
        )
          return respond(401);
        tickets.delete(ticket);
        const auth = await api.exchange(network, flow.code);
        const session = random();
        save(hash(network + session), auth);
        return respond(200, { session, account: auth.account });
      }
      const id = hash(network + proof);
      if (busy.has(id)) return respond(409);
      if (action === "disconnect") {
        db.prepare("DELETE FROM grants WHERE id=?").run(id);
        return respond(200, { removed: true });
      }
      if (action !== "videos") return respond(404);
      let auth = restore(id);
      if (!auth) return respond(401);
      busy.add(id);
      try {
        if (
          auth.expires - Date.now() <
          (network === "instagram" ? 7 * 24 * 60 : 5) * minute
        ) {
          auth = await api.refresh(network, auth);
          save(id, auth);
        }
        const captured = Math.floor(Date.now() / 1000);
        const result = await api.read(network, auth);
        return respond(200, { ...result, captured, account: auth.account });
      } finally {
        busy.delete(id);
      }
    } catch {
      return respond(502, { error: "provider_unavailable" });
    }
  });
  server.on("close", () => {
    clearInterval(clock);
    db.close();
  });
  return server;
}
if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(process.argv[1]).href
) {
  process.umask(0o077);
  createBridge(process.env).listen(
    Number(process.env.PORT || 3820),
    process.env.BIND || "127.0.0.1",
  );
}
