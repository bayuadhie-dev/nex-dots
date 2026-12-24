const root = document.documentElement, calm = matchMedia("(prefers-reduced-motion: reduce)"), wide = matchMedia("(min-width: 900px)");

// ── light and dark: the page, and the pictures that exist in both ──
function mode(m) {
    root.dataset.mode = m;
    document.getElementById("mode").textContent = m === "dark" ? "Light" : "Dark";
    document.getElementById("mode").ariaLabel = `Switch to ${m === "dark" ? "light" : "dark"}`;
    document.querySelectorAll("img[data-both]").forEach(i => i.src = `media/${i.dataset.both}-${m}.webp`);
    Dots.ink(getComputedStyle(root).getPropertyValue("--ink").trim());
}
document.getElementById("mode").onclick = () => mode(root.dataset.mode === "dark" ? "light" : "dark");

// ── the dots follow the part you are reading ──
const parts = [...document.querySelectorAll("[data-shape]")];
function where(p) {
    if (!p.dataset.shape) return { x: .5, y: .5, r: .3, a: 0 };
    if (p.id === "top") return wide.matches ? { x: .5, y: .4, r: .27, a: 1 } : { x: .5, y: .33, r: .36, a: 1 };
    return wide.matches ? { x: .74, y: .5, r: .25, a: 1 } : { x: .5, y: .24, r: .3, a: 1 };
}
let current = null;
function follow() {
    const mid = innerHeight * (wide.matches ? .5 : .62);
    let best = parts[0];
    for (const p of parts) if (p.getBoundingClientRect().top <= mid) best = p;
    if (best === current) return;
    current = best;
    Dots.become(best.dataset.shape || "sphere", where(best));
}
let queued = false;
addEventListener("scroll", () => { if (!queued) { queued = true; requestAnimationFrame(() => { queued = false; follow(); }); } }, { passive: true });
wide.addEventListener("change", () => { current = null; follow(); });
calm.addEventListener("change", () => Dots.still(calm.matches));

// ── copying the install lines ──
document.getElementById("copy").onclick = async e => {
    const b = e.currentTarget;
    try { await navigator.clipboard.writeText(document.getElementById("lines").textContent.trim()); b.textContent = "Copied"; }
    catch { getSelection().selectAllChildren(document.getElementById("lines")); b.textContent = "Selected, press Ctrl+C"; }
    setTimeout(() => b.textContent = "Copy", 2000);
};

Dots.still(calm.matches);
Dots.start(where(parts[0]));
mode("dark");
follow();
