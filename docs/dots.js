// One cloud of dots. It is the sphere at the top, and turns into each part of the desktop as you scroll to it.
const Dots = (() => {
    const N = 2600, TAU = Math.PI * 2, canvas = document.getElementById("dots"), g = canvas.getContext("2d");
    const rnd = (seed => () => (seed = (seed * 16807) % 2147483647) / 2147483647)(7);
    const fib = (i, n) => { const y = 1 - 2 * (i + .5) / n, r = Math.sqrt(1 - y * y), a = i * 2.399963; return [Math.cos(a) * r, y, Math.sin(a) * r]; };
    // a shape: i -> [x, y, z, size, lit]. lit: shaded like a ball around the given middle
    const ball = (i, n, x, y, z, r, s = 1) => { const p = fib(i, n); return [x + p[0] * r, y + p[1] * r, z + p[2] * r, s, p]; };
    const share = (parts) => {                       // [count, i => point] each; the rest goes to the last one
        const out = [];
        for (const [n, f] of parts) for (let i = 0; i < n && out.length < N; i++) out.push(f(i, n));
        while (out.length < N) { const q = out[Math.floor(rnd() * out.length)]; out.push([q[0], q[1], q[2], 0]); }
        return out;
    };
    const line = (a, b) => (i, n) => { const t = (i + .5) / n; return [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, .6]; };
    const sheet = (y, w, d, nx, nz, s) => i => [((i % nx) / (nx - 1) - .5) * w, y, (Math.floor(i / nx) / (nz - 1) - .5) * d, s];

    const SHAPES = {
        sphere: () => share([[N, (i, n) => ball(i, n, 0, 0, 0, 1)]]),
        nexus: () => {
            const parts = [[900, (i, n) => ball(i, n, 0, 0, 0, .36)]];
            for (let k = 0; k < 13; k++) {
                const a = k / 13 * TAU, z = (k % 3 - 1) * .22, p = [Math.cos(a) * 1.02, Math.sin(a) * 1.02, z];
                parts.push([80, (i, n) => ball(i, n, ...p, .095)], [16, line([p[0] * .4, p[1] * .4, z * .4], [p[0] * .88, p[1] * .88, z * .88])]);
            }
            return share(parts);
        },
        atrium: () => share([[900, sheet(.62, 2.3, 2.3, 30, 30, .55)], [780, (i, n) => ball(i, n, -.5, .2, .1, .42)], [360, (i, n) => ball(i, n, .45, .36, .5, .26)],
            [300, i => [.05 + (i % 25) / 24, -.62 + Math.floor(i / 25) / 11 * .62, -.75, .9]], [160, (i, n) => ball(i, n, .75, .48, -.1, .14)]]),
        cosmos: () => {
            const parts = [[620, i => { const a = i / 620 * TAU * 2; return i < 310 ? [Math.cos(a), Math.sin(a), 0, .8] : [Math.cos(a), 0, Math.sin(a), .45]; }]];
            for (const [x, y, z, r, n] of [[-.4, .1, 0, .42, 760], [.38, -.34, .15, .3, 420], [.42, .36, -.1, .25, 320], [-.1, -.62, -.2, .18, 200], [.02, .62, .25, .13, 130], [.8, 0, 0, .1, 90]])
                parts.push([n, (i, c) => ball(i, c, x, y, z, r)]);
            return share(parts);
        },
        metropolis: () => {
            const parts = [[484, sheet(.6, 2.1, 2.1, 22, 22, .4)]];
            for (let k = 0; k < 16; k++) {
                const x = (k % 4 - 1.5) * .46, z = (Math.floor(k / 4) - 1.5) * .46, h = .16 + rnd() ** 2 * 1.15 * (1.3 - Math.hypot(x, z));
                const n = Math.round(50 + h * 110);
                parts.push([n, i => {
                    const side = i % 4, u = (Math.floor(i / 4) % 4) / 3 - .5, y = .58 - Math.floor(i / 16) / Math.max(1, Math.floor(n / 16)) * h;
                    return [x + (side === 0 ? .14 : side === 1 ? -.14 : u * .28), y, z + (side === 2 ? .14 : side === 3 ? -.14 : u * .28), .8];
                }]);
            }
            return share(parts);
        },
        singularity: () => share([[1900, () => { const r = .5 + rnd() ** 1.7 * .8, a = rnd() * TAU; return [Math.cos(a) * r, (rnd() - .5) * .05, Math.sin(a) * r, 1.25 - (r - .5) * 1.1]; }],
            [420, i => { const a = i / 420 * TAU, r = .46 + (i % 3) * .022; return [Math.cos(a) * r, Math.sin(a) * r, 0, .8, null, true]; }]]),
        strata: () => share([0, 1, 2, 3].map(k => [640, i => { const p = sheet((k - 1.5) * .42, 1.7, 1.1, 32, 20, 1)(i), x = i % 32, z = Math.floor(i / 32);
            const win = (x > 2 + k && x < 13 && z > 3 && z < 12) || (x > 17 && x < 29 - k && z > 6 && z < 17 - k); p[3] = win ? 1.35 : .4; return p; }])),
        xray: () => share([-.5, 0, .5].map((z, k) => [860, i => { const x = i % 43, y = Math.floor(i / 43), edge = x === 0 || y === 0 || x === 42 || y === 19 || y === 2, bar = y > 3 && y < 18 && y % 3 === 1 && x > 2 && x < 10 + ((y * 7 + k * 11) % 29);
            return [(x / 42 - .5) * 1.8 + z * .25, (y / 19 - .5) * 1.1 + z * .3, z, edge ? .9 : bar ? 1.2 : .12]; }])),
        rewind: () => share([[2100, i => { const t = i / 2100, a = t * TAU * 5, r = .98 - t * .72, w = (i % 6 - 2.5) * .022; return [Math.cos(a) * (r + w), (t - .5) * 1.1, Math.sin(a) * (r + w), 1.15 - t * .6]; }],
            [300, (i, n) => ball(i, n, 0, .62, 0, .15)]])
    };
    const made = {};
    const shape = name => made[name] ??= SHAPES[name]();

    const now = shape("sphere").map(p => [p[0], p[1], p[2], p[3], 1]);
    let to = shape("sphere"), toName = "sphere", since = -1e9, from = now.map(p => p.slice());
    let w = 0, h = 0, yaw = .5, pitch = -.28, vy = .0022, vp = 0, drag = null, still = false, ink = "#eee", place = { x: .5, y: .5, r: .3, a: 1 }, at = { ...place }, last = 0, sway = 0;

    function fit() {
        const k = Math.min(devicePixelRatio || 1, 2);
        w = canvas.clientWidth; h = canvas.clientHeight;
        canvas.width = w * k; canvas.height = h * k;
        g.setTransform(k, 0, 0, k, 0, 0);
        draw(performance.now(), true);
    }
    const ease = t => t < 0 ? 0 : t > 1 ? 1 : t * t * (3 - 2 * t);

    function draw(t, once) {
        g.clearRect(0, 0, w, h);
        const k = still || once ? 1 : .09;
        for (const n of ["x", "y", "r", "a"]) at[n] += (place[n] - at[n]) * k;
        const R = Math.min(w, h * 1.1) * at.r, X = w * at.x, Y = h * at.y, unit = Math.max(1.1, R / 58);
        // flat panes only rock to and fro: edge on there would be nothing to see
        sway += ((toName === "xray" ? 1 : 0) - sway) * (still || once ? 1 : .05);
        const turn = Math.atan2(Math.sin(yaw), Math.cos(yaw)), Y0 = turn + (Math.sin(yaw) * .55 - turn) * sway;
        const cy = Math.cos(Y0), sy = Math.sin(Y0), cp = Math.cos(pitch), sp = Math.sin(pitch);
        g.globalAlpha = at.a;
        g.fillStyle = ink;
        g.beginPath();
        for (let i = 0; i < N; i++) {
            const a = from[i], b = to[i], q = now[i], e = still ? 1 : ease((t - since - i / N * 420) / 900);
            for (let c = 0; c < 4; c++) q[c] = a[c] + (b[c] - a[c]) * e;
            let x = q[0], y = q[1], z = q[2];
            if (!b[5]) { const x1 = x * cy + z * sy; z = z * cy - x * sy; x = x1; const y1 = y * cp - z * sp; z = z * cp + y * sp; y = y1; }     // b[5]: always faces you
            const deep = 3.4 / (3.4 - z);
            let light = .55 + z * .42;
            const n = b[4];
            if (n) {
                const nx = n[0] * cy + n[2] * sy, n1 = n[2] * cy - n[0] * sy, ny = n[1] * cp - n1 * sp, nz = n1 * cp + n[1] * sp;
                light = nz < -.12 ? 0 : .1 + 1.05 * Math.max(0, -.5 * nx - .55 * ny + .62 * nz);
            }
            q[4] += (light - q[4]) * (still || once ? 1 : .25);
            const r = Math.min(1.75, q[3] * Math.max(0, q[4])) * unit * deep;
            if (r < .28) continue;
            const px = X + x * R * deep, py = Y + y * R * deep;
            g.moveTo(px + r, py);
            g.arc(px, py, r, 0, 7);
        }
        g.fill();
    }
    function frame(t) {
        requestAnimationFrame(frame);
        if (document.hidden || still || at.a < .01 && place.a < .01) return;
        const calm = !drag && Math.abs(vy) < .004 && t - since > 1600 && Math.abs(place.x - at.x) + Math.abs(place.r - at.r) < .002;
        if (calm && t - last < 30) return;           // just turning: half the frames will do
        const steps = Math.min(4, (t - last) / 16.7); last = t;
        if (!drag) { yaw += vy * steps; pitch += vp * steps; vp *= .94; vy += (.0022 - vy) * .03; pitch += (-.28 - pitch) * .01; }
        draw(t);
    }

    const grip = document.getElementById("grip");    // the hero: drag it round
    grip.addEventListener("pointerdown", e => { drag = { x: e.clientX, y: e.clientY }; grip.setPointerCapture(e.pointerId); });
    grip.addEventListener("pointermove", e => {
        if (!drag) return;
        vy = (e.clientX - drag.x) * .006; vp = -(e.clientY - drag.y) * .005;
        yaw += vy; pitch = Math.max(-1.4, Math.min(1.4, pitch + vp));
        drag = { x: e.clientX, y: e.clientY };
        if (still) draw(performance.now(), true);
    });
    for (const n of ["pointerup", "pointercancel"]) grip.addEventListener(n, () => drag = null);
    addEventListener("keydown", e => { if (document.activeElement !== grip) return; const d = { ArrowLeft: -1, ArrowRight: 1 }[e.key]; if (d) { e.preventDefault(); vy = d * .06; if (still) { yaw += d * .2; draw(0, true); } } });
    addEventListener("resize", fit);

    return {
        become(name, where) {
            place = where;
            if (name !== toName) { from = now.map(p => p.slice()); to = shape(name); toName = name; since = performance.now(); }
            if (still) { at = { ...place }; draw(since + 1e5, true); }
        },
        ink(c) { ink = c; if (still) draw(performance.now(), true); },
        still(on) { still = on; if (w) draw(performance.now(), true); },
        start(where) { place = where; at = { ...where }; fit(); requestAnimationFrame(frame); }
    };
})();
