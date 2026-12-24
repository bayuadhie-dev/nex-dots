// The page is one field of dots. The clock is the same dots, grown; a new minute spreads from the middle.
// They swell under the pointer, and a key or a click sends a ring through them.
const Field = (() => {
    const DIGITS = {
        0: "01110 10001 10011 10101 11001 10001 01110", 1: "010 110 010 010 010 010 111", 2: "01110 10001 00001 00110 01000 10000 11111",
        3: "11111 00010 00100 00010 00001 10001 01110", 4: "00010 00110 01010 10010 11111 00010 00010", 5: "11111 10000 11110 00001 00001 10001 01110",
        6: "00110 01000 10000 11110 10001 10001 01110", 7: "11111 00001 00010 00100 01000 01000 01000", 8: "01110 10001 10001 01110 10001 10001 01110",
        9: "01110 10001 10001 01111 00001 00010 01100", ":": "0 0 1 0 1 0 0"
    };
    const canvas = document.getElementById("field"), g = canvas.getContext("2d");
    let w = 0, h = 0, step = 22, x0 = 0, box = { x: 0, y: 0, w: 1, h: 1 }, cols = 0, rows = 0, size = new Float32Array(0), goal = [], text = "", born = -1e9;
    let mouse = { x: -999, y: -999, on: 0 }, rings = [], still = false, ink = "#eee", last = 0, busyUntil = 0;

    function lay() {
        w = innerWidth; h = innerHeight;
        const k = Math.min(devicePixelRatio || 1, 2);
        canvas.width = w * k; canvas.height = h * k;
        g.setTransform(k, 0, 0, k, 0, 0);
        step = Math.max(11, Math.min(26, w / 46, h / 34));
        cols = Math.ceil(w / step / 2) * 2 + 1;          // odd, so one column is the exact middle
        x0 = w / 2 - cols / 2 * step;
        rows = Math.ceil(h / step) + 1;
        size = new Float32Array(cols * rows);
        aim(true);
    }
    // which dots make up the time
    function aim(now) {
        const old = goal;
        goal = new Uint8Array(cols * rows);          // 1: part of a digit
        const wide = [...text].reduce((n, c) => n + DIGITS[c].indexOf(" ") + 1, -1);
        const hole = document.getElementById("hole").getBoundingClientRect();
        const left = (cols - wide) / 2, top = Math.round((hole.top + hole.height / 2) / step - 4);
        box = { x: w / 2, y: (top + 3.5) * step, w: (wide / 2 + 9) * step, h: 9 * step };     // around it the field goes quiet
        let x = left;
        for (const c of text) {
            const lines = DIGITS[c].split(" ");
            lines.forEach((l, y) => [...l].forEach((b, i) => { if (b === "1") set(x + i, top + y, 1); }));
            x += lines[0].length + 1;
        }
        if (!now && old.length === goal.length) born = performance.now();
        wake(2500);
    }
    function set(x, y, v) { if (x >= 0 && y >= 0 && x < cols && y < rows) goal[y * cols + x] = v; }

    function draw(t) {
        g.clearRect(0, 0, w, h);
        g.fillStyle = ink;
        g.beginPath();
        const s = still ? 0 : t / 1000, big = step * .43, cx = w / 2, reach = step * 5;
        rings = rings.filter(r => t - r.t < 1600);
        for (let j = 0, n = 0; j < rows; j++) for (let i = 0; i < cols; i++, n++) {
            const x = x0 + (i + .5) * step, y = (j + .5) * step;
            const wave = Math.sin(x / 210 + Math.sin(y / 260 + s * .13) * 1.4 + s * .1) * .5 + .5;
            const far = Math.min(1, ((x - box.x) / box.w) ** 2 + ((y - box.y) / box.h) ** 2);
            let r = goal[n] ? big : .7 + wave ** 3 * step * .1 * far * far;
            if (mouse.on > .01) {
                const d = (x - mouse.x) ** 2 + (y - mouse.y) ** 2;
                if (d < reach * reach * 4) r += Math.exp(-d / (reach * reach * .45)) * step * .2 * mouse.on;
            }
            for (const k of rings) {
                const age = (t - k.t) / 1600, off = Math.hypot(x - k.x, y - k.y) - age * 900;
                if (off > -90 && off < 90) r += Math.exp(-off * off / 1400) * (1 - age) * step * .24 * k.p;
            }
            // a dot waits for the wave from the middle before it changes
            const wait = Math.abs(x - cx) * .9 - (t - born);
            if (wait <= 0 || still) size[n] += (r - size[n]) * (still ? 1 : goal[n] ? .14 : .22);
            const v = Math.min(size[n], step * .48);
            if (v < .25) continue;
            g.moveTo(x + v, y);
            g.arc(x, y, v, 0, 7);
        }
        g.fill();
    }
    function frame(t) {
        requestAnimationFrame(frame);
        if (document.hidden) return;
        const busy = t < busyUntil || rings.length;
        if (still && !busy) return;
        if (!busy && t - last < 80) return;           // only drifting: twelve times a second will do
        last = t;
        if (mouse.on > 0 && !mouse.here) mouse.on = Math.max(0, mouse.on - .04);
        draw(t);
    }
    function wake(ms) { busyUntil = Math.max(busyUntil, performance.now() + ms); }
    function colour() { ink = getComputedStyle(document.documentElement).getPropertyValue("--ink").trim(); wake(200); }

    addEventListener("resize", lay);
    addEventListener("pointermove", e => { if (still) return; mouse = { x: e.clientX, y: e.clientY, on: 1, here: true }; wake(700); });
    document.addEventListener("pointerleave", () => { mouse.here = false; wake(900); });
    addEventListener("pointerdown", e => Field.ring(e.clientX, e.clientY, 1));
    matchMedia("(prefers-color-scheme: light)").addEventListener("change", colour);

    return {
        start() { colour(); lay(); requestAnimationFrame(frame); },
        show(s) { if (s === text) return; const first = !text; text = s; if (cols) aim(first); },
        ring(x, y, p) { if (!still) { rings.push({ x, y, p, t: performance.now() }); if (rings.length > 6) rings.shift(); } },
        still(on) { still = on; wake(400); }
    };
})();
