import Quickshell
import QtQuick

// Adwaita symbolic icon, recolored: the icons are drawn in #2e3434, which is invisible on Theme.colBg
Canvas {
    property string name
    property color color: Theme.colFg
    property string src: Quickshell.iconPath(name)
    implicitWidth: 16
    implicitHeight: 16
    // imageLoaded only fires on the first load, so cached sources need an explicit repaint
    onSrcChanged: {
        loadImage(src);
        requestPaint();
    }
    onColorChanged: requestPaint()
    onImageLoaded: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        if (!isImageLoaded(src))
            return;
        ctx.drawImage(src, 0, 0, width, height);
        ctx.globalCompositeOperation = "source-in";
        ctx.fillStyle = color;
        ctx.fillRect(0, 0, width, height);
    }
}
