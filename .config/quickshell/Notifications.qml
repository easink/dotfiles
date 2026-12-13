import Quickshell
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Notification daemon (replaces dunst): popups under the bar, at the side away from gkrellm.
// Never hidden: on X11, hiding a PanelWindow makes quickshell resize every other panel to 1x1 and back
// (XPanelStack::removePanel), which flashes the bar and gkrellm. When empty it is 1x1 in the bar's colour,
// under the bar's corner.
PanelWindow {
    id: nt
    required property var bar
    property int timeout: 10 // seconds, when the sender leaves it to us; critical ones stay
    readonly property var list: server.trackedNotifications.values
    readonly property bool empty: list.length === 0

    // ms until expiry, 0 = never; expire: the sender's expireTimeout in ms (quickshell 0.3.2 passes ms, not the documented seconds), -1 = ours, 0 = never
    function timeoutMs(expire, critical, fallbackSec) {
        return expire > 0 ? expire : expire === 0 || critical ? 0 : fallbackSec * 1000;
    }

    Component.onCompleted: {
        console.assert(timeoutMs(5000, true, 10) === 5000 && timeoutMs(0, false, 10) === 0 && timeoutMs(-1, false, 10) === 10000 && timeoutMs(-1, true, 10) === 0, "timeoutMs self-check failed");
    }

    anchors {
        top: true
        right: Config.gkrellm.side === "left"
        left: Config.gkrellm.side !== "left"
    }
    margins.top: bar.implicitHeight
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: empty ? 1 : 600
    implicitHeight: empty ? 1 : col.implicitHeight + 2
    color: empty ? Theme.colBg : Theme.colMuted // 1px border around and between the notifications

    NotificationServer {
        id: server
        actionsSupported: true
        inlineReplySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        onNotification: n => {
            n.tracked = true;
            nt.raiseLater();
        }
    }

    // xmonad ignores "stay on top" (_NET_WM_STATE_ABOVE), so windows opened later stack above us;
    // raise on every new notification and every focus/workspace change xmonad reports via _XMONAD_LOG
    function raiseLater() {
        Qt.callLater(() => col.Window.window.raise());
    }

    Connections {
        target: nt.bar.xmonad
        function onTitleChanged() {
            nt.raiseLater();
        }
        function onWorkspacesChanged() {
            nt.raiseLater();
        }
    }

    component Txt: Text {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        color: Theme.colFg
        font.family: "Terminus"
        font.pixelSize: 24
    }

    component Btn: Rectangle {
        id: button
        property string text
        signal clicked
        implicitWidth: label.implicitWidth + 24
        implicitHeight: label.implicitHeight + 8
        color: hover.containsMouse ? Theme.colFocusBg : Theme.colMuted
        Txt {
            id: label
            anchors.centerIn: parent
            text: button.text
        }
        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            onClicked: button.clicked()
        }
    }

    ColumnLayout {
        id: col
        x: 1
        y: 1
        width: parent.width - 2
        spacing: 1

        Repeater {
            model: server.trackedNotifications
            Rectangle {
                id: card
                required property Notification modelData
                readonly property bool critical: modelData.urgency === NotificationUrgency.Critical
                readonly property var defaultAction: modelData.actions.find(a => a.identifier === "default") ?? null
                Layout.fillWidth: true
                implicitHeight: body.implicitHeight + 24
                color: Theme.colBg
                border.color: Theme.colCrit
                border.width: critical ? 2 : 0

                readonly property int lifeMs: nt.timeoutMs(modelData.expireTimeout, critical, nt.timeout)
                property real remaining: 1 // share of the timeout still to go, drawn as the line at the bottom

                // drives both the line and the expiry; frozen while replying
                NumberAnimation on remaining {
                    from: 1
                    to: 0
                    duration: card.lifeMs
                    running: card.lifeMs > 0
                    paused: replyWin.visible
                    onFinished: card.modelData.expire()
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    visible: card.lifeMs > 0
                    width: parent.width * card.remaining
                    height: 3
                    color: card.critical ? Theme.colCrit : Theme.colFocusFg
                }

                // below the buttons, which take their own clicks
                MouseArea {
                    anchors.fill: parent
                    onClicked: card.defaultAction ? card.defaultAction.invoke() : card.modelData.dismiss()
                }

                ColumnLayout {
                    id: body
                    x: 12
                    y: 12
                    width: parent.width - 24
                    spacing: 4

                    Txt {
                        visible: text !== ""
                        text: card.modelData.appName
                        color: Theme.colMuted
                        font.pixelSize: 16
                    }
                    Txt {
                        text: card.modelData.summary
                        color: card.critical ? Theme.colCrit : Theme.colFocusFg
                        font.bold: true
                        textFormat: Text.PlainText
                    }
                    Txt {
                        visible: text !== ""
                        text: card.modelData.body
                        textFormat: Text.StyledText
                        linkColor: Theme.colFocusFg
                        onLinkActivated: link => Qt.openUrlExternally(link)
                    }
                    Flow {
                        Layout.fillWidth: true
                        visible: card.modelData.hasInlineReply || card.modelData.actions.some(a => a.identifier !== "default")
                        spacing: 8
                        Repeater {
                            model: card.modelData.actions
                            Btn {
                                required property NotificationAction modelData
                                visible: modelData.identifier !== "default"
                                text: modelData.text
                                onClicked: modelData.invoke()
                            }
                        }
                        Btn {
                            id: replyBtn
                            visible: card.modelData.hasInlineReply
                            text: card.modelData.inlineReplyPlaceholder || "Reply"
                            onClicked: replyWin.visible = true
                        }
                    }
                }

                // the panel can't get the keyboard (xmonad doesn't focus unmanaged windows), so the reply is typed
                // in a normal window xmonad manages and focuses; xmonad.hs floats it by this title
                FloatingWindow {
                    id: replyWin
                    title: "quickshell-reply"
                    visible: false
                    implicitWidth: 800
                    implicitHeight: field.implicitHeight + 2
                    color: Theme.colMuted

                    TextField {
                        id: field
                        x: 1
                        y: 1
                        width: parent.width - 2
                        focus: true
                        placeholderText: "reply to " + card.modelData.summary + " (Enter sends, Esc cancels)"
                        placeholderTextColor: Theme.colMuted
                        color: Theme.colFg
                        font.family: "Terminus"
                        font.pixelSize: 24
                        background: Rectangle {
                            color: Theme.colBg
                        }
                        Keys.onEscapePressed: replyWin.visible = false
                        onAccepted: if (text) {
                            replyWin.visible = false;
                            card.modelData.sendInlineReply(text);
                        }
                    }
                }
            }
        }
    }
}
