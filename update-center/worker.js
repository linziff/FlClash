const REPOSITORY = "linziff/FlClash";
const RELEASE_API = "https://api.github.com/repos/" + REPOSITORY + "/releases/latest";
const SITE = "青年大学习更新中心";
const ALIST = {
  android: "https://pan.toufq.com/d/QNCloud/QNDXX/Android/",
  windows: "https://pan.toufq.com/d/QNCloud/QNDXX/Windows/",
  macos: "https://pan.toufq.com/d/QNCloud/QNDXX/macOS/"
};
const ALIST_FOLDERS = {
  android: "https://pan.toufq.com/QNCloud/QNDXX/Android",
  windows: "https://pan.toufq.com/QNCloud/QNDXX/Windows",
  macos: "https://pan.toufq.com/QNCloud/QNDXX/macOS"
};
const ASSET_RULES = {
  android: {
    arm64: ["android-arm64.apk", "android-universal.apk"],
    armv7: ["android-armv7.apk", "android-universal.apk"],
    amd64: ["android-amd64.apk", "android-universal.apk"],
    universal: ["android-universal.apk"]
  },
  windows: {
    amd64: ["windows-amd64-setup.exe"],
    arm64: ["windows-arm64-setup.exe"]
  },
  macos: {
    amd64: ["macos-amd64.dmg"],
    arm64: ["macos-arm64.dmg"]
  }
};
function json(data, status = 200) {
  return new Response(JSON.stringify(data), { status, headers: {
    "content-type": "application/json; charset=utf-8",
    "cache-control": "no-store",
    "access-control-allow-origin": "*"
  }});
}
function normalizePlatform(value) {
  const p = String(value || "").toLowerCase();
  if (["android", "windows", "macos"].includes(p)) return p;
  if (["mac", "darwin"].includes(p)) return "macos";
  if (["win32", "win"].includes(p)) return "windows";
  return p;
}
function normalizeArch(value) {
  const a = String(value || "").toLowerCase().replace(/[\s_-]/g, "");
  if (["arm64", "aarch64", "arm64v8a"].includes(a)) return "arm64";
  if (["arm", "armv7", "armv7l", "armeabiv7a"].includes(a)) return "armv7";
  if (["amd64", "x64", "x8664"].includes(a)) return "amd64";
  if (["x86", "i386", "i686", "ia32"].includes(a)) return "x86";
  if (["universal", "all"].includes(a)) return "universal";
  return a;
}
function compareVersions(a, b) {
  const parse = value => {
    const normalized = String(value || "").replace(/^v/i, "");
    const [base, build = "0"] = normalized.split("+", 2);
    return {
      parts: base.split("-")[0].split(".").map(x => Number.parseInt(x, 10) || 0),
      build: Number.parseInt(build, 10) || 0
    };
  };
  const av = parse(a), bv = parse(b);
  for (let i = 0; i < Math.max(av.parts.length, bv.parts.length); i++) {
    const left = av.parts[i] || 0, right = bv.parts[i] || 0;
    if (left > right) return 1;
    if (left < right) return -1;
  }
  return av.build > bv.build ? 1 : av.build < bv.build ? -1 : 0;
}
async function latestRelease() {
  const response = await fetch(RELEASE_API, { headers: {
    "accept": "application/vnd.github+json",
    "x-github-api-version": "2022-11-28",
    "user-agent": "QNDXX-Update-Center"
  }, cf: { cacheTtl: 60, cacheEverything: true } });
  if (!response.ok) throw new Error("GitHub Releases API returned " + response.status);
  const data = await response.json();
  if (!Array.isArray(data.assets)) throw new Error("Invalid GitHub release response");
  return data;
}
function findAsset(release, platform, architecture) {
  const names = (ASSET_RULES[platform] || {})[architecture] || [];
  for (const suffix of names) {
    const found = release.assets.find(a => a.name.toLowerCase().endsWith(suffix));
    if (found) return found;
  }
  return null;
}
function alistDownloadUrl(platform, assetName) {
  // Open the matching file in the Alist web UI rather than using its
  // /d direct-download endpoint, so users can see the cloud-drive file page.
  const folder = ALIST_FOLDERS[platform];
  return folder && assetName
    ? folder.replace(/\/+$/, "") + "/" + encodeURIComponent(assetName)
    : "";
}
function assetData(asset, platform) {
  if (!asset) return null;
  return {
    name: asset.name,
    download_url: alistDownloadUrl(platform, asset.name),
    size: asset.size || 0,
    sha256: String(asset.digest || "").replace(/^sha256:/i, "")
  };
}
async function handleApi(request) {
  const url = new URL(request.url);
  const currentVersion = url.searchParams.get("version") || "0.0.0";
  const platform = normalizePlatform(url.searchParams.get("platform"));
  const architecture = normalizeArch(url.searchParams.get("architecture") || url.searchParams.get("arch"));
  if (!["android", "windows", "macos"].includes(platform)) return json({ success: false, error: "unsupported_platform" }, 400);
  if (!architecture) return json({ success: false, error: "architecture_required" }, 400);
  try {
    const release = await latestRelease();
    const latestVersion = String(release.tag_name || "").replace(/^v/i, "");
    const selected = assetData(findAsset(release, platform, architecture), platform);
    return json({
      success: true,
      current_version: currentVersion,
      latest_version: latestVersion,
      update_available: compareVersions(latestVersion, currentVersion) > 0,
      platform, architecture,
      asset_name: selected ? selected.name : "",
      download_url: selected ? selected.download_url : "",
      size: selected ? selected.size : 0,
      sha256: selected ? selected.sha256 : "",
      release_notes: release.body || "本次版本暂无更新说明。",
      force_update: false,
      minimum_version: "",
      published_at: release.published_at || release.created_at || "",
      release_page: release.html_url || "https://github.com/" + REPOSITORY + "/releases/latest",
      asset_available: Boolean(selected)
    });
  } catch (error) {
    return json({ success: false, error: "release_lookup_failed", message: String(error.message || error) }, 502);
  }
}
function escapeHtml(value) {
  return String(value || "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
}
function renderSite(release) {
  const version = String(release.tag_name || "").replace(/^v/i, "");
  const groups = [
    ["Android", "android", [["ARM64 / v8", "arm64"], ["ARMv7 / v7", "armv7"], ["x86_64", "amd64"], ["x86", "x86"], ["通用版", "universal"]]],
    ["Windows", "windows", [["Intel / AMD 64 位", "amd64"], ["ARM64", "arm64"]]],
    ["macOS", "macos", [["Intel", "amd64"], ["Apple Silicon", "arm64"]]]
  ];
  const cards = groups.map(group => {
    const links = group[2].map(choice => {
      const asset = findAsset(release, group[1], choice[1]);
      if (!asset) return '<div class="download unavailable"><span>' + escapeHtml(choice[0]) + '</span><small>暂无独立安装包</small></div>';
      const size = asset.size ? (asset.size / 1048576).toFixed(1) + ' MB' : '下载';
      return '<a class="download" href="' + escapeHtml(alistDownloadUrl(group[1], asset.name)) + '"><span>' + escapeHtml(choice[0]) + '</span><small>' + size + '</small></a>';
    }).join("");
    return '<section class="card"><h2>' + group[0] + '</h2><a class="folder" href="' + ALIST_FOLDERS[group[1]] + '" target="_blank" rel="noopener">打开网盘目录 ↗</a>' + links + '</section>';
  }).join("");
  const notes = escapeHtml(release.body || "本次版本暂无更新说明。").replace(/\r?\n/g, "<br>");
  return '<!doctype html><html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="theme-color" content="#101a32"><title>' + SITE + '</title><style>' +
  '*{box-sizing:border-box}body{margin:0;background:radial-gradient(ellipse at top,#20365d 0,#101a32 48%,#0b1223 100%);color:#edf3ff;font:15px/1.6 system-ui,-apple-system,"Segoe UI",sans-serif;min-height:100vh}.wrap{max-width:1040px;margin:auto;padding:56px 22px 40px}.hero{text-align:center;padding:24px 0 32px}.mark{width:66px;height:66px;border-radius:20px;background:#eaf1ff;color:#214b91;display:grid;place-items:center;font-size:27px;font-weight:800;margin:0 auto 20px;box-shadow:0 12px 40px #0005}.eyebrow{color:#9bb7e9;letter-spacing:.18em;font-size:12px}.hero h1{font-size:clamp(30px,5vw,46px);margin:8px 0}.hero p{color:#b8c7df;margin:8px 0}.version{display:inline-block;margin-top:14px;padding:6px 14px;border:1px solid #49658e;border-radius:99px;color:#cfe0ff}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(250px,1fr));gap:16px}.card{background:#172642cc;border:1px solid #ffffff18;border-radius:18px;padding:20px;box-shadow:0 12px 35px #0002}.card h2{margin:0 0 4px;font-size:19px}.folder{display:inline-block;color:#9bbcf0;font-size:12px;text-decoration:none;margin-bottom:7px}.folder:hover{text-decoration:underline}.download{display:flex;align-items:center;justify-content:space-between;gap:10px;text-decoration:none;color:#edf3ff;background:#22385c;border:1px solid #ffffff10;border-radius:11px;padding:12px 13px;margin-top:9px;transition:.15s}.download:hover{background:#2b4773;border-color:#82aef8}.download small{color:#a9bddc;white-space:nowrap}.unavailable{opacity:.45;cursor:not-allowed}.notes{overflow-wrap:anywhere;background:#111d34;border-radius:16px;padding:20px;margin-top:20px;color:#c4d2e8}.notes h2{margin:0 0 10px;color:#fff;font-size:18px}.foot{text-align:center;color:#8498b8;font-size:12px;padding:28px 0 0}.foot a{color:#aac8ff}@media(max-width:520px){.wrap{padding:30px 14px}.card{padding:16px}}' +
  '</style></head><body><main class="wrap"><header class="hero"><div class="mark">青</div><div class="eyebrow">QNDXX · OFFICIAL DOWNLOAD</div><h1>青年大学习更新中心</h1><p>自动选择适合设备的安装包，亦可手动选择系统与架构。</p><span class="version">最新版本 v' + escapeHtml(version) + '</span></header><div class="grid">' + cards + '</div><section class="notes"><h2>更新日志</h2>' + notes + '</section><footer class="foot">安装包由 QNCloud Alist 网盘提供 · <a href="https://github.com/' + REPOSITORY + '/releases">查看全部版本</a></footer></main></body></html>';
}
export default {
  async fetch(request) {
    const url = new URL(request.url);
    if (request.method !== "GET" && request.method !== "HEAD") return new Response("Method Not Allowed", { status: 405 });
    if (url.pathname === "/api/v1/check-update") return handleApi(request);
    if (url.pathname === "/health") return new Response("ok", { headers: { "cache-control": "no-store" } });
    if (url.pathname !== "/" && url.pathname !== "/index.html") return new Response("Not Found", { status: 404 });
    try {
      const release = await latestRelease();
      return new Response(renderSite(release), { headers: { "content-type": "text/html; charset=utf-8", "cache-control": "public, max-age=60" } });
    } catch (_) {
      return new Response("更新中心暂时无法读取最新版本，请稍后重试。", { status: 502 });
    }
  }
};