import QtQuick
import qs.theme

// The faint dot pattern on dot-pixel surfaces. Painted once (and on resize), not per frame.
Canvas {
    id: g
    property real step: 10
    property real dot: 1.1
    property real radius: 0          // clip to the surface's rounded corners
    property color ink: Ink.dotGrid
    renderStrategy: Canvas.Cooperative
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onInkChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        if (!(width > 0) || !(height > 0)) return;
        const r = Math.max(0, Math.min(radius || 0, width / 2, height / 2));
        ctx.beginPath();
        ctx.moveTo(r, 0); ctx.lineTo(width - r, 0); ctx.arcTo(width, 0, width, r, r);
        ctx.lineTo(width, height - r); ctx.arcTo(width, height, width - r, height, r);
        ctx.lineTo(r, height); ctx.arcTo(0, height, 0, height - r, r);
        ctx.lineTo(0, r); ctx.arcTo(0, 0, r, 0, r);
        ctx.clip();
        ctx.fillStyle = ink;
        const off = (step - dot) / 2;
        for (let y = off; y < height; y += step)
            for (let x = off; x < width; x += step) ctx.fillRect(x, y, dot, dot);
    }
}
