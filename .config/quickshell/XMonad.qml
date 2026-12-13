import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

// workspaces, layout and window title from xmonad, via _XMONAD_LOG (see myPP in xmonad.hs)
RowLayout {
    id: xm
    property var workspaces: []
    property string layoutName: ""
    property string title: ""

    function parseLog(line) {
        const m = line.match(/= "(.*)"$/);
        if (!m)
            return null;
        const parts = m[1].replace(/\\(.)/g, "$1").split(" | ");
        return {
            workspaces: parts[0].split(" ").map(w => "*+!-".includes(w[0]) ? {
                    name: w.slice(1),
                    state: w[0]
                } : {
                    name: w,
                    state: ""
                }),
            layout: parts[1] ?? "",
            title: parts.slice(2).join(" | ")
        };
    }

    Component.onCompleted: {
        const t = parseLog('_XMONAD_LOG = "*main -www 3 | Tall | vim \\"a | b\\""');
        console.assert(t.workspaces[0].state === "*" && t.workspaces[1].name === "www" && t.workspaces[2].state === "" && t.layout === "Tall" && t.title === 'vim "a | b"', "parseLog self-check failed");
    }

    spacing: 8

    Process {
        // qs starts before xmonad at login, and `xprop -spy` never picks up an atom created after it started
        command: ["sh", "-c", "until xprop -root _XMONAD_LOG | grep -q =; do sleep 1; done; exec xprop -root -notype -spy _XMONAD_LOG"]
        running: true
        stdout: SplitParser {
            onRead: data => {
                const r = xm.parseLog(data);
                if (!r)
                    return;
                xm.workspaces = r.workspaces;
                xm.layoutName = r.layout;
                xm.title = r.title;
            }
        }
    }

    Row {
        Layout.fillHeight: true
        Repeater {
            model: xm.workspaces
            Rectangle {
                required property var modelData
                required property int index
                height: parent.height
                width: wsText.implicitWidth + 8
                color: modelData.state === "*" ? Theme.colFocusBg : "transparent"
                BarText {
                    id: wsText
                    anchors.centerIn: parent
                    text: modelData.name
                    color: ({
                            "*": Theme.colFocusFg,
                            "!": Theme.colUrgent,
                            "-": Theme.colMuted
                        })[modelData.state] ?? Theme.colFg
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: Quickshell.execDetached(["xdotool", "set_desktop", String(index)])
                }
            }
        }
    }

    BarIcon {
        id: layoutIcon
        readonly property string file: ({
                "Tall": "tall",
                "Mirror Tall": "mtall",
                "Full": "full",
                "ThreeCol": "threecol"
            })[xm.layoutName] ?? ""
        visible: file !== ""
        // svg size; 2x of the 12px pixel art keeps it crisp
        implicitWidth: 24
        implicitHeight: 24
        src: file ? Qt.resolvedUrl("icons/" + file + ".svg") : ""
    }
    BarText {
        visible: !layoutIcon.visible
        text: xm.layoutName
    }

    BarText {
        Layout.fillWidth: true
        text: xm.title
        color: Theme.colFocusFg
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
    }
}
