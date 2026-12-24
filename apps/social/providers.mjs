// Web OAuth, read-only. No platform tokens, titles or analytics appear in logs.
export const platforms = ["instagram", "tiktok"];
const tik = "https://open.tiktokapis.com/v2";
const ig = "https://graph.instagram.com";
const object = (value) => {
  if (!value || typeof value !== "string")
    throw Error("Invalid provider response");
  return value;
};
const metric = (n) => (Number.isSafeInteger(n) && n >= 0 ? n : null);
const params = (o) => new URLSearchParams(o);
export function providers(config, request = fetch) {
  const graph = ig + "/" + (config.IG_VERSION || "v24.0");
  if (!/^v\d+\.\d+$/.test(config.IG_VERSION || "v24.0"))
    throw Error("Check IG_VERSION");
  const creds = (n) =>
    n === "instagram"
      ? { client_id: config.IG_ID, client_secret: config.IG_SECRET }
      : { client_key: config.TT_KEY, client_secret: config.TT_SECRET };
  const redirect = (n) => config.ORIGIN + "/social/" + n + "/callback";
  function authorize(n, state) {
    const instagram = n === "instagram";
    const client = instagram
      ? {
          client_id: config.IG_ID,
          scope: "instagram_business_basic,instagram_business_manage_insights",
        }
      : { client_key: config.TT_KEY, scope: "user.info.basic,video.list" };
    const base = instagram
      ? "https://www.instagram.com/oauth/authorize"
      : "https://www.tiktok.com/v2/auth/authorize/";
    return (
      base +
      "?" +
      params({
        ...client,
        state,
        redirect_uri: redirect(n),
        response_type: "code",
      })
    );
  }
  async function json(url, options = {}) {
    const response = await request(url, {
      ...options,
      redirect: "error",
      signal: AbortSignal.timeout(12000),
    });
    if (!response.ok) throw Error("Provider unavailable");
    const data = await response.json();
    if (data.error && data.error.code !== "ok")
      throw Error("Provider rejected request");
    return data;
  }
  async function tiktok(form, previous) {
    const data = await json(tik + "/oauth/token/", {
      method: "POST",
      body: params({ ...creds("tiktok"), ...form }),
    });
    if (
      !data.scope?.split(",").includes("video.list") ||
      (previous && previous !== data.open_id)
    )
      throw Error("Missing scope or account changed");
    return {
      account: object(data.open_id),
      token: object(data.access_token),
      refresh: object(data.refresh_token),
      expires: Date.now() + 1000 * Number(data.expires_in),
    };
  }
  async function exchange(n, code) {
    const grant = {
      code,
      grant_type: "authorization_code",
      redirect_uri: redirect(n),
    };
    if (n === "tiktok") return tiktok(grant);
    const body = new FormData();
    for (const [key, value] of Object.entries({ ...creds(n), ...grant }))
      body.set(key, value);
    const initial = await json("https://api.instagram.com/oauth/access_token", {
      method: "POST",
      body,
    });
    const long = await json(
      ig +
        "/access_token?" +
        params({
          grant_type: "ig_exchange_token",
          client_secret: config.IG_SECRET,
          access_token: object(initial.access_token),
        }),
    );
    const token = object(long.access_token);
    const profile = await json(graph + "/me?fields=id,username", {
      headers: { Authorization: "Bearer " + token },
    });
    return {
      account: object(profile.id),
      token,
      expires: Date.now() + 1000 * Number(long.expires_in),
    };
  }
  async function refresh(n, auth) {
    if (n === "tiktok")
      return tiktok(
        { grant_type: "refresh_token", refresh_token: auth.refresh },
        auth.account,
      );
    const result = await json(
      ig +
        "/refresh_access_token?" +
        params({ grant_type: "ig_refresh_token", access_token: auth.token }),
    );
    return {
      ...auth,
      token: object(result.access_token),
      expires: Date.now() + 1000 * Number(result.expires_in),
    };
  }
  async function read(n, auth) {
    const headers = { Authorization: "Bearer " + auth.token };
    if (n === "tiktok") {
      const r = await json(
        tik +
          "/video/list/?fields=id,create_time,share_url,view_count,share_count",
        {
          method: "POST",
          headers: { ...headers, "Content-Type": "application/json" },
          body: JSON.stringify({ max_count: 20 }),
        },
      );
      if (!Array.isArray(r.data?.videos)) throw Error("Invalid videos");
      return {
        skipped: 0,
        videos: r.data.videos.map((v) => ({
          id: object(v.id),
          published: v.create_time,
          url: v.share_url,
          views: metric(v.view_count),
          shares: metric(v.share_count),
          saves: null,
        })),
      };
    }
    const page = await json(
      graph +
        "/me/media?fields=id,timestamp,media_product_type,permalink&limit=30",
      { headers },
    );
    const reels = page.data
      .filter((v) => v.media_product_type === "REELS")
      .slice(0, 12);
    let skipped = 0;
    const videos = [];
    for (let i = 0; i < reels.length; i += 4) {
      await Promise.all(
        reels.slice(i, i + 4).map(async (v) => {
          try {
            const r = await json(
              graph +
                "/" +
                encodeURIComponent(object(v.id)) +
                "/insights?metric=views,shares,saved",
              { headers },
            );
            const value = (name) =>
              metric(r.data.find((m) => m.name === name)?.values?.[0]?.value);
            if (value("views") === null) throw Error("Missing views");
            videos.push({
              id: v.id,
              published: Date.parse(v.timestamp) / 1000,
              url: v.permalink,
              views: value("views"),
              shares: value("shares"),
              saves: value("saved"),
            });
          } catch {
            skipped++;
          }
        }),
      );
    }
    if (skipped && !videos.length) throw Error("Missing insights");
    return { videos, skipped };
  }
  return {
    available: (n) =>
      platforms.includes(n) && Object.values(creds(n)).every(Boolean),
    authorize,
    exchange,
    refresh,
    read,
  };
}
