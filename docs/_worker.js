const releases = "https://github.com/sonim1/switchtab/releases";
const latest = releases + "/latest";

function dmgURL(manifest) {
  if (manifest?.schemaVersion !== 1 || manifest.repository !== "sonim1/switchtab"
      || !Array.isArray(manifest.packages)) return null;

  const pkg = manifest.packages.find(pkg => pkg?.type === "cask" && pkg.token === "switchtab");
  const source = pkg?.source;
  if (source?.kind !== "release-asset" || typeof source.name !== "string") return null;

  const match = /^SwitchTab-(\d+(?:\.\d+)*)-(\d+(?:\.\d+){0,2})\.dmg$/.exec(source.name);
  if (!match || manifest.version !== match[1] || manifest.tag !== "v" + match[1]) return null;

  return releases + "/download/" + manifest.tag + "/" + source.name;
}

export default {
  async fetch(request, env) {
    if (new URL(request.url).pathname !== "/download/") return env.ASSETS.fetch(request);
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response(null, { status: 405, headers: { Allow: "GET, HEAD" } });
    }

    let target;
    try {
      const manifest = await fetch(latest + "/download/release-manifest.json", {
        redirect: "follow",
        signal: AbortSignal.timeout(4000),
        cf: { cacheEverything: true, cacheTtl: 60 }
      });
      if (manifest.ok) target = dmgURL(await manifest.json());
    } catch {
      // The release page remains usable when the manifest cannot be read.
    }
    return new Response(null, {
      status: 302,
      headers: { Location: target || latest, "Cache-Control": target ? "public, max-age=60" : "no-store" }
    });
  }
};
