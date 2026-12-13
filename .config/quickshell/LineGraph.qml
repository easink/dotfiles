import QtQuick
import QtQuick.Layouts

// lines: [[values, color]], right-aligned in `slots` positions (minus `pad` empty ones at the end), scaled 0..max
Canvas {
    property var lines: []
    property real max: 1
    property int slots: 60
    property real pad: 0
    Layout.fillWidth: true
    implicitHeight: 120
    onLinesChanged: requestPaint()
    onPadChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.fillStyle = Theme.colFocusBg;
        ctx.fillRect(0, 0, width, height);
        ctx.lineWidth = 2;
        const end = slots - Math.max(0, pad);
        for (const [values, col] of lines) {
            ctx.strokeStyle = col;
            ctx.beginPath();
            values.forEach((v, j) => {
                const x = width * (j + end - values.length) / (slots - 1);
                const y = height - 2 - (height - 4) * v / max;
                j ? ctx.lineTo(x, y) : ctx.moveTo(x, y);
            });
            ctx.stroke();
            if (values.length) {
                ctx.lineTo(width * (end - 1) / (slots - 1), height);
                ctx.lineTo(width * (end - values.length) / (slots - 1), height);
                ctx.globalAlpha = 0.35;
                ctx.fillStyle = col;
                ctx.fill();
                ctx.globalAlpha = 1;
            }
        }
    }
}
