import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

// Claude subscription usage bar item (5h session), click for all limits; settings in Config.claude
RowLayout {
    id: cl
    required property var bar // for severity, sevColor, inRange
    property var limits: [] // last good [[name, percent, resets_at]] from the oauth/usage endpoint
    property date updated // time of that reply
    property var hist: [] // session percents of the current 5h window, Config.claude.interval apart
    property real histReset // that window's resets_at, in minutes (the API's value jitters below a second)
    readonly property int session: limits.find(l => l[0] === "session")?.[1] ?? -1
    readonly property int sev: bar.severity(session, Config.claude.levels)

    // oauth/usage reply -> [[name, percent, resets_at]]; scoped limits get the model name
    function parse(j) {
        return (j.limits ?? []).map(l => [[({
                            session: "session",
                            weekly_all: "weekly",
                            weekly_scoped: "weekly"
                        })[l.kind] ?? l.kind, l.scope?.model?.display_name].filter(s => s).join(" "), l.percent, l.resets_at]);
    }

    Component.onCompleted: {
        const p = parse({
            limits: [{
                    kind: "session",
                    percent: 11,
                    resets_at: "r1",
                    scope: null
                }, {
                    kind: "weekly_scoped",
                    percent: 0,
                    resets_at: "r2",
                    scope: {
                        model: {
                            display_name: "Opus"
                        }
                    }
                }]
        });
        console.assert(p.length === 2 && p[0].join() === "session,11,r1" && p[1].join() === "weekly Opus,0,r2" && parse({}).length === 0, "Claude parse self-check failed");
    }

    spacing: 8

    BarIcon {
        name: "starred-symbolic" // Adwaita has no Claude icon
        color: cl.session < 0 ? Theme.colMuted : cl.bar.sevColor(cl.sev, Theme.colFg)
    }
    BarText {
        visible: cl.session < 0 || cl.bar.inRange(cl.session, Config.claude.pct)
        text: cl.session < 0 ? "--" : cl.session + "%"
        color: cl.bar.sevColor(cl.sev, Theme.colFg)
    }
    Gauge {
        visible: Config.claude.meter && cl.session >= 0
        value: cl.session / 100
        fill: cl.bar.sevColor(cl.sev, Theme.colFocusFg)
    }
    TapHandler {
        onTapped: popup.visible = !popup.visible
    }

    // same endpoint Claude Code uses for /usage (undocumented); token goes in via stdin so it never shows in `ps`
    Process {
        id: proc
        command: ["sh", "-c", "jq -r '\"Authorization: Bearer \" + .claudeAiOauth.accessToken' ~/.claude/.credentials.json | curl -sf --max-time 20 -H @- -H 'anthropic-beta: oauth-2025-04-20' https://api.anthropic.com/api/oauth/usage"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    cl.limits = cl.parse(JSON.parse(text));
                    cl.updated = new Date();
                    const s = cl.limits.find(l => l[0] === "session");
                    if (s) {
                        const r = Math.round(new Date(s[2]) / 60000);
                        cl.hist = (r === cl.histReset ? cl.hist : []).concat([s[1]]).slice(-18000 / Config.claude.interval);
                        cl.histReset = r;
                    }
                } catch (e) {} // offline or expired token: keep the last data
            }
        }
    }
    Timer {
        interval: Config.claude.interval * 1000
        running: Config.claude.enable
        repeat: true
        triggeredOnStart: true
        onTriggered: proc.running = true
    }

    PopupWindow {
        id: popup
        anchor.item: cl
        anchor.edges: Edges.Bottom
        anchor.gravity: Edges.Bottom
        implicitWidth: col.implicitWidth + 24
        implicitHeight: col.implicitHeight + 24
        color: Theme.colMuted // 1px border around the inner rectangle

        Rectangle {
            anchors.fill: parent
            anchors.margins: 1
            color: Theme.colBg

            ColumnLayout {
                id: col
                x: 11
                y: 11
                spacing: 8

                LineGraph {
                    visible: cl.hist.length > 0
                    lines: [[cl.hist, cl.bar.sevColor(cl.sev, Theme.colFocusFg)]]
                    max: 100
                    slots: 18000 / Config.claude.interval
                    pad: (cl.histReset - cl.updated / 60000) * 60 / Config.claude.interval // right edge = session reset
                }
                Repeater {
                    model: cl.limits
                    RowLayout {
                        required property var modelData
                        readonly property int sev: cl.bar.severity(modelData[1], Config.claude.levels)
                        spacing: 16
                        BarText {
                            Layout.preferredWidth: 150
                            text: modelData[0]
                        }
                        Gauge {
                            implicitWidth: 120
                            value: modelData[1] / 100
                            fill: cl.bar.sevColor(parent.sev, Theme.colFocusFg)
                        }
                        BarText {
                            text: (modelData[1] + "%").padStart(4) + (modelData[2] ? "  resets " + Qt.formatDateTime(new Date(modelData[2]), "ddd HH:mm") : "")
                            color: cl.bar.sevColor(parent.sev, Theme.colFg)
                        }
                    }
                }
                BarText {
                    text: cl.limits.length ? "updated " + Qt.formatDateTime(cl.updated, "HH:mm") : "no data (offline, or run Claude Code to renew its login)"
                    color: Theme.colMuted
                }
            }
        }
    }
}
