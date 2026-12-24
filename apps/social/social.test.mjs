import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { createBridge } from "./server.mjs";
import { providers } from "./providers.mjs";

const config = {
  ORIGIN: "https://test.invalid",
  SOCIAL_DB: ":memory:",
  SOCIAL_KEY: "a".repeat(64),
  IG_ID: "ig",
  IG_SECRET: "demo",
  TT_KEY: "tt",
  TT_SECRET: "demo",
};
for (const network of ["instagram", "tiktok"])
  test(network + " login, account binding and disconnection", async (t) => {
    const responses =
      network === "instagram"
        ? [
            { access_token: "short" },
            { access_token: "private", expires_in: 5184000 },
            { id: "ig" },
            {
              data: [
                {
                  id: "123",
                  timestamp: "2026-12-01T00:00:00Z",
                  media_product_type: "REELS",
                  permalink: "https://www.instagram.com/reel/123/",
                },
                { id: "124", media_product_type: "FEED" },
              ],
            },
            {
              data: [
                { name: "views", values: [{ value: 200 }] },
                { name: "shares", values: [{ value: 2 }] },
                { name: "saved", values: [{ value: 3 }] },
              ],
            },
          ]
        : [
            {
              access_token: "private",
              refresh_token: "old",
              expires_in: 60,
              open_id: "tt",
              scope: "video.list,user.info.basic",
            },
            {
              access_token: "new",
              refresh_token: "fresh",
              expires_in: 3600,
              open_id: "tt",
              scope: "video.list",
            },
            {
              data: {
                videos: [
                  {
                    id: "456",
                    create_time: 1796083200,
                    view_count: 200,
                    share_count: 2,
                  },
                ],
              },
              error: { code: "ok" },
            },
          ];
    const api = providers(config, async (url, init) => {
      assert.equal(init.redirect, "error");
      if (url.includes("/video/list/"))
        assert.equal(init.headers.Authorization, "Bearer new");
      if (url.includes("/insights"))
        assert.equal(init.headers.Authorization, "Bearer private");
      return Response.json(responses.shift());
    });
    const service = createBridge(config, api);
    await new Promise((resolve) => service.listen(0, "127.0.0.1", resolve));
    t.after(() => service.close());
    const base =
      "http://127.0.0.1:" + service.address().port + "/social/" + network + "/";
    const verifier = "1".repeat(64);
    const challenge = createHash("sha256").update(verifier).digest("hex");
    const get = (path, headers = {}) =>
      fetch(base + path, { redirect: "manual", headers });
    const open = await get("start?challenge=" + challenge);
    const auth = new URL(open.headers.get("location"));
    assert.equal(
      auth.searchParams.get("redirect_uri"),
      config.ORIGIN + "/social/" + network + "/callback",
    );
    assert.equal(
      auth.searchParams.get("scope"),
      network === "instagram"
        ? "instagram_business_basic,instagram_business_manage_insights"
        : "user.info.basic,video.list",
    );
    assert(!auth.href.includes("secret"));
    const cookie = open.headers.get("set-cookie").split(";")[0];
    const callback =
      "callback?code=testcode&state=" + auth.searchParams.get("state");
    assert.equal((await get(callback)).status, 400);
    const received = await get(callback, { cookie });
    const back = new URL(received.headers.get("location"));
    assert(!back.href.includes("testcode"));
    assert.equal(back.searchParams.get("challenge"), challenge);
    assert.equal((await get(callback, { cookie })).status, 400);
    const post = (path, secret) =>
      fetch(base + path, {
        method: "POST",
        headers: {
          "X-Ritual-Ticket": back.searchParams.get("ticket"),
          Authorization: "Bearer " + secret,
        },
      });
    assert.equal((await post("claim", "0".repeat(64))).status, 401);
    const link = await (await post("claim", verifier)).json();
    assert.match(link.session, /^[a-f0-9]{64}$/);
    assert.equal((await post("claim", verifier)).status, 401);
    const metrics = await (await post("videos", link.session)).json();
    assert.equal(metrics.account, link.account);
    assert.equal(metrics.videos.length, 1);
    assert.equal(metrics.videos[0].views, 200);
    assert.equal(metrics.videos[0].shares, 2);
    assert.equal(metrics.videos[0].saves, network === "instagram" ? 3 : null);
    assert(!JSON.stringify([link, metrics]).includes("private"));
    assert.equal(responses.length, 0);
    assert.equal((await post("disconnect", link.session)).status, 200);
    assert.equal((await post("videos", link.session)).status, 401);
  });
test("No configured provider, no activation", () => {
  const provider = providers({});
  assert(!provider.available("instagram") && !provider.available("tiktok"));
  assert.throws(() =>
    createBridge({ ...config, ORIGIN: "http://test.invalid" }),
  );
});
