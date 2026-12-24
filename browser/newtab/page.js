const $ = id => document.getElementById(id);
const api = globalThis.chrome ?? {};
const calm = matchMedia("(prefers-reduced-motion: reduce)");
let set = { city: null, twelve: false, calm: false }, places = [], marks = [], hits = [], at = -1;

const save = () => api.storage?.local.set({ set });

// ── time ──
function tick() {
    const d = new Date(), two = n => String(n).padStart(2, "0");
    const hour = set.twelve ? d.getHours() % 12 || 12 : d.getHours();
    Field.show((set.twelve ? String(hour) : two(hour)) + ":" + two(d.getMinutes()));
    $("spoken").textContent = d.toLocaleTimeString([], { hour: "numeric", minute: "2-digit" });
    $("date").textContent = d.toLocaleDateString("en-GB", { weekday: "long", day: "numeric", month: "long" });
    clearTimeout(tick.next);
    tick.next = setTimeout(tick, 60050 - d.getSeconds() * 1000 - d.getMilliseconds());
}
document.addEventListener("visibilitychange", () => { if (!document.hidden) { tick(); weather(); } });

// ── places ──
const host = url => { try { return new URL(url).hostname.replace(/^www\./, ""); } catch { return url; } };
function name(p) {
    const h = host(p.url).split(".");
    const own = h.length > 2 && h[0].length > 2 && !/^(wiki|news|docs|app|old|web|home)$/.test(h[0]);     // mail.example.com is "mail", wiki.example.com "example"
    return own ? h[0] : h.at(-2) ?? h[0];
}
function drawPlaces() {
    const seen = new Set(), used = new Set();
    // one tile for a site, and none for signing in
    const list = places.filter(p => !/^(accounts?|login|auth|signin|sso|id)\./.test(host(p.url)) && !seen.has(host(p.url)) && seen.add(host(p.url))).slice(0, 8);
    const twins = n => list.filter(p => name(p) === n).length > 1;       // two called "erp": say whose
    $("places").replaceChildren(...list.map(p => {
        const a = document.createElement("a"), b = document.createElement("b"), s = document.createElement("span");
        a.href = p.url; a.title = p.title || p.url;
        const h = host(p.url).split(".");
        s.textContent = [twins(name(p)) ? "" : name(p), h.at(-2), h.join(".")].find(x => x && !used.has(x)) ?? h.join(".");
        used.add(s.textContent);
        b.textContent = (s.textContent.match(/[a-z0-9]/i) ?? ["·"])[0]; b.ariaHidden = "true";
        a.append(b, s);
        return a;
    }));
}

// ── search ──
const isSite = s => /^(https?|file):\/\//i.test(s) || /^localhost(:\d+)?(\/|$)/.test(s) || /^[^\s]+\.[a-z]{2,}(:\d+)?(\/\S*)?$/i.test(s);
function go(s) {
    if (isSite(s)) location.href = /^[a-z]+:\/\//i.test(s) ? s : (/^localhost/.test(s) ? "http://" : "https://") + s;
    else if (api.search?.query) api.search.query({ text: s, disposition: "CURRENT_TAB" });      // the browser's own search engine
    else location.href = "https://duckduckgo.com/?q=" + encodeURIComponent(s);
}
function look() {
    const words = $("q").value.toLowerCase().split(/\s+/).filter(Boolean), seen = new Set();
    hits = words.length ? [...places, ...marks].filter(p => {
        const t = ((p.title ?? "") + " " + p.url).toLowerCase();
        return words.every(x => t.includes(x)) && !seen.has(p.url) && seen.add(p.url);
    }).slice(0, 5) : [];
    at = -1;
    $("hits").replaceChildren(...hits.map((p, i) => {
        const li = document.createElement("li"), t = document.createElement("span"), u = document.createElement("small");
        li.id = "hit" + i; li.role = "option"; t.textContent = p.title || host(p.url); u.textContent = host(p.url);
        li.append(t, u);
        li.onpointerdown = e => e.preventDefault();
        li.onclick = () => location.href = p.url;
        return li;
    }));
    mark();
}
function mark() {
    $("hits").hidden = !hits.length;
    [...$("hits").children].forEach((li, i) => li.ariaSelected = String(i === at));
    if (at < 0) $("q").removeAttribute("aria-activedescendant"); else $("q").setAttribute("aria-activedescendant", "hit" + at);
}
$("q").addEventListener("input", () => {
    look();
    const r = $("q").getBoundingClientRect();
    Field.ring(Math.min(r.right, r.left + $("q").value.length * 9), r.top + r.height / 2, .45);
});
$("q").addEventListener("keydown", e => {
    if (e.key === "Escape") { $("q").value = ""; look(); }
    if (!hits.length || (e.key !== "ArrowDown" && e.key !== "ArrowUp")) return;
    e.preventDefault();
    const n = hits.length + 1;                      // the field itself is one of the stops
    at = (at + 1 + (e.key === "ArrowDown" ? 1 : n - 1)) % n - 1;
    mark();
});
$("q").addEventListener("blur", () => { hits = []; mark(); });
$("q").addEventListener("focus", look);
$("find").addEventListener("submit", e => { e.preventDefault(); const s = $("q").value.trim(); if (at >= 0) location.href = hits[at].url; else if (s) go(s); });
// anywhere on the page: just type
addEventListener("keydown", e => {
    if (e.key.length === 1 && !e.ctrlKey && !e.metaKey && !e.altKey && e.key !== " " && document.activeElement === document.body && !$("settings").open) $("q").focus();
});

// ── weather, once a city is set ──
const SKY = [[0, "clear"], [2, "some cloud"], [3, "cloudy"], [48, "fog"], [57, "drizzle"], [67, "rain"], [77, "snow"], [82, "showers"], [86, "snow"], [99, "thunder"]];
async function weather() {
    if (!set.city) { $("weather").hidden = true; return; }
    const kept = (await api.storage?.local.get("sky"))?.sky;
    let now = kept?.city === set.city.name && Date.now() - kept.at < 20 * 60e3 ? kept : null;
    if (!now && kept?.city !== set.city.name) $("weather").hidden = true;      // not the last city's
    if (!now) try {
        const r = await fetch(`https://api.open-meteo.com/v1/forecast?latitude=${set.city.lat}&longitude=${set.city.lon}&current=temperature_2m,weather_code`);
        const c = (await r.json()).current;
        now = { city: set.city.name, at: Date.now(), t: Math.round(c.temperature_2m), code: c.weather_code };
        api.storage?.local.set({ sky: now });
    } catch { now = kept?.city === set.city.name ? kept : null; }
    $("weather").hidden = !now;
    if (!now) return;
    const b = document.createElement("b");
    b.textContent = now.t + "°";
    $("weather").replaceChildren(b, `${set.city.name}, ${SKY.find(s => now.code <= s[0])?.[1] ?? ""}`);
}

// ── settings ──
function open() { $("city").value = set.city?.name ?? ""; $("twelve").checked = set.twelve; $("calm").checked = set.calm; $("said").textContent = ""; $("settings").showModal(); }
$("gear").onclick = $("weather").onclick = open;
$("settings").querySelector("form").addEventListener("submit", async e => {
    e.preventDefault();
    set.twelve = $("twelve").checked; set.calm = $("calm").checked;
    const want = $("city").value.trim();
    if (!want) set.city = null;
    else if (want !== set.city?.name) {
        $("said").textContent = "Looking it up…";
        try {
            const r = await fetch("https://geocoding-api.open-meteo.com/v1/search?count=1&name=" + encodeURIComponent(want));
            const c = (await r.json()).results?.[0];
            if (!c) { $("said").textContent = "No city by that name. Try a larger one nearby."; return; }
            set.city = { name: c.name, lat: c.latitude, lon: c.longitude };
        } catch { $("said").textContent = "Couldn't reach open-meteo.com. Check the connection and try again."; return; }
    }
    save(); apply(); $("settings").close();
});
function apply() { Field.still(set.calm || calm.matches); tick(); weather(); }
calm.addEventListener("change", apply);

(async () => {
    Object.assign(set, (await api.storage?.local.get("set"))?.set);
    tick();
    Field.start();
    apply();
    places = await api.topSites?.get() ?? [];
    drawPlaces();
    const walk = n => n.url ? marks.push(n) : n.children?.forEach(walk);
    (await api.bookmarks?.getTree())?.forEach(walk);
})();
