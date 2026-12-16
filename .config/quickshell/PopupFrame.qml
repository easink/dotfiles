import Quickshell
import QtQuick
import "Popups.js" as Popups

// popup for item with a 1px border; children go in the inner rectangle
// edges Bottom (default) opens it flush below item's whole window (the bar), not below item itself
PopupWindow {
    id: popup
    default property alias content: inner.data
    property Item item
    property int edges: Edges.Bottom
    anchor.window: item ? item.QsWindow.window : null
    anchor.edges: edges
    anchor.gravity: edges
    // mapped here since mapToItem isn't reactive; rect is in window coords as anchor.item stays unset
    // +1: the positioner anchors to the rect's last row (QRect::bottom), not one past it
    anchor.onAnchoring: {
        const p = item.mapToItem(null, 0, 0);
        anchor.rect = edges === Edges.Bottom ? Qt.rect(p.x, 0, item.width, item.QsWindow.window.height + 1) : Qt.rect(p.x, p.y, item.width, item.height);
    }
    color: Theme.colMuted
    onVisibleChanged: {
        if (visible) {
            if (Popups.current && Popups.current !== popup)
                Popups.current.visible = false;
            Popups.current = popup;
        } else if (Popups.current === popup) {
            Popups.current = null;
        }
    }

    Rectangle {
        id: inner
        anchors.fill: parent
        anchors.margins: 1
        color: Theme.colBg
    }
}
