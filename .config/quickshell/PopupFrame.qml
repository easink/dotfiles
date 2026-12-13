import Quickshell
import QtQuick

// popup below anchor.item with a 1px border; children go in the inner rectangle
PopupWindow {
    default property alias content: inner.data
    anchor.edges: Edges.Bottom
    anchor.gravity: Edges.Bottom
    color: Theme.colMuted

    Rectangle {
        id: inner
        anchors.fill: parent
        anchors.margins: 1
        color: Theme.colBg
    }
}
