import Quickshell.Services.SystemTray
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts

// StatusNotifierItem only, XEmbed-only apps (e.g. redshift-gtk) won't show
RowLayout {
    id: tray
    required property var bar // window the menus open on
    visible: SystemTray.items.values.length > 0
    spacing: 8

    Repeater {
        model: SystemTray.items
        IconImage {
            id: trayIcon
            required property var modelData
            implicitSize: 20
            source: modelData.icon
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                onClicked: mouse => {
                    const item = trayIcon.modelData;
                    if (mouse.button === Qt.MiddleButton) {
                        item.secondaryActivate();
                    } else if (mouse.button === Qt.RightButton || item.onlyMenu) {
                        if (item.hasMenu) {
                            const p = trayIcon.mapToItem(null, 0, trayIcon.height);
                            item.display(tray.bar, p.x, p.y);
                        }
                    } else {
                        item.activate();
                    }
                }
                onWheel: wheel => trayIcon.modelData.scroll(wheel.angleDelta.y, false)
            }
        }
    }
}
