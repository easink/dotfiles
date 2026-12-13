import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls

// dmenu_run/passmenu replacement; xmonad runs `qs ipc call launcher toggle` (mod+p, .desktop apps)
// and `qs ipc call launcher pass` (mod+o, `pass show -c` like passmenu).
// A normal window (not a panel) so xmonad focuses it; xmonad.hs centers it by this title.
FloatingWindow {
    id: win
    title: "quickshell-launcher"
    // own flag: reading back `visible` is unreliable on X11 (stays false while mapped)
    property bool open: false
    property bool passMode: false
    property var passEntries: []
    visible: open
    implicitWidth: 800
    implicitHeight: field.implicitHeight + Math.min(list.count, 12) * 30 + 2
    color: Theme.colMuted

    readonly property var apps: (passMode ? passEntries : DesktopEntries.applications.values.filter(a => !a.noDisplay))
        .filter(a => a.name.toLowerCase().includes(field.text.toLowerCase()))
        .sort((a, b) => a.name.localeCompare(b.name))

    function launch(app) {
        win.open = false;
        if (passMode)
            Quickshell.execDetached(["pass", "show", "-c", app.name]);
        else
            app.execute();
    }

    // same key again closes, the other key switches mode
    function show(pass) {
        field.text = "";
        win.open = !(win.open && win.passMode === pass);
        win.passMode = pass;
        if (pass && win.open)
            passList.running = true;
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void {
            win.show(false);
        }
        function pass(): void {
            win.show(true);
        }
    }

    Process {
        id: passList
        command: ["find", "-L", Quickshell.env("PASSWORD_STORE_DIR") || Quickshell.env("HOME") + "/.password-store", "-name", "*.gpg", "-printf", "%P\n"]
        stdout: StdioCollector {
            onStreamFinished: win.passEntries = text.split("\n").filter(l => l).map(l => ({
                        name: l.slice(0, -4)
                    }))
        }
    }

    TextField {
        id: field
        x: 1
        y: 1
        width: parent.width - 2
        focus: true
        placeholderText: win.passMode ? "pass (Enter copies, Esc cancels)" : "run (Enter launches, Esc cancels)"
        placeholderTextColor: Theme.colMuted
        color: Theme.colFg
        font.family: "Terminus"
        font.pixelSize: 24
        background: Rectangle {
            color: Theme.colBg
        }
        onTextChanged: list.currentIndex = 0
        Keys.onEscapePressed: win.open = false
        Keys.onUpPressed: list.decrementCurrentIndex()
        Keys.onDownPressed: list.incrementCurrentIndex()
        onAccepted: if (list.currentItem)
            win.launch(list.currentItem.modelData)
    }

    ListView {
        id: list
        x: 1
        y: field.y + field.height
        width: parent.width - 2
        height: parent.height - y - 1
        clip: true
        model: win.apps
        delegate: Rectangle {
            required property var modelData
            required property int index
            width: ListView.view.width
            height: 30
            color: ListView.isCurrentItem ? Theme.colFocusBg : Theme.colBg
            Text {
                anchors.verticalCenter: parent.verticalCenter
                x: 8
                text: parent.modelData.name
                color: parent.ListView.isCurrentItem ? Theme.colFocusFg : Theme.colFg
                font.family: "Terminus"
                font.pixelSize: 20
            }
            MouseArea {
                anchors.fill: parent
                onClicked: win.launch(parent.modelData)
            }
        }
    }
}
