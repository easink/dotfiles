import Quickshell.Io
import QtQuick
import QtQuick.Layouts

// memory bar item, click for details; settings in Config.mem
RowLayout {
    id: memWidget
    required property var bar // helpers
    property var info: ({
            total: 0,
            avail: 0,
            swapTotal: 0,
            swapFree: 0
        }) // GiB
    readonly property real used: info.total ? 1 - info.avail / info.total : 0 // 0..1
    readonly property int pct: Math.round(used * 100)
    readonly property int sev: bar.severity(pct, Config.mem.levels)
    property var hist: [] // last 60 used values, Config.mem.interval apart
    property var topMem: [] // [[size, name]]
    spacing: 8

    BarIcon {
        name: "media-flash-symbolic" // Adwaita has no memory icon
        color: memWidget.bar.sevColor(memWidget.sev, Theme.colFg)
    }
    BarText {
        visible: memWidget.bar.inRange(memWidget.pct, Config.mem.pct)
        text: memWidget.pct + "%"
        color: memWidget.bar.sevColor(memWidget.sev, Theme.colFg)
    }
    Gauge {
        visible: Config.mem.meter
        value: memWidget.used
        fill: memWidget.bar.sevColor(memWidget.sev, Theme.colFocusFg)
    }
    TapHandler {
        onTapped: memPopup.visible = !memPopup.visible
    }

    FileView {
        id: meminfoFile
        path: "/proc/meminfo"
        onLoaded: {
            const gib = key => parseInt((text().match(new RegExp("^" + key + ":\\s+(\\d+)", "m")) ?? [])[1] ?? 0) / 1048576;
            memWidget.info = {
                total: gib("MemTotal"),
                avail: gib("MemAvailable"),
                swapTotal: gib("SwapTotal"),
                swapFree: gib("SwapFree")
            };
            memWidget.hist = memWidget.hist.concat([memWidget.used]).slice(-60);
        }
    }
    Timer {
        interval: Config.mem.interval * 1000
        running: Config.mem.enable
        repeat: true
        triggeredOnStart: true
        onTriggered: meminfoFile.reload()
    }
    Process {
        id: memProc
        command: ["ps", "-eo", "rss,comm", "--sort=-rss", "--no-headers"]
        stdout: StdioCollector {
            onStreamFinished: memWidget.topMem = text.trim().split("\n").slice(0, 5).map(l => {
                const f = l.trim().split(/\s+/);
                const kb = Number(f[0]);
                return [kb >= 1048576 ? (kb / 1048576).toFixed(1) + "G" : Math.round(kb / 1024) + "M", f.slice(1).join(" ").replace(/^\.(.+)-wrap.*$/, "$1")]; // nix ".foo-wrapped" -> "foo"
            })
        }
    }
    Timer {
        interval: 2000
        running: memPopup.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: memProc.running = true
    }

    PopupFrame {
        id: memPopup
        anchor.item: memWidget
        implicitWidth: 640
        implicitHeight: memCol.implicitHeight + 24

        ColumnLayout {
            id: memCol
            anchors.fill: parent
            anchors.margins: 11
            spacing: 8

            RowLayout {
                BarText {
                    Layout.fillWidth: true
                    text: "memory"
                }
                BarText {
                    text: memWidget.pct + "%"
                    color: memWidget.bar.sevColor(memWidget.sev, Theme.colFg)
                }
            }
            LineGraph {
                lines: [[memWidget.hist, memWidget.bar.sevColor(memWidget.sev, Theme.colFocusFg)]]
                max: 1
            }
            Repeater {
                model: [["memory", memWidget.info.total - memWidget.info.avail, memWidget.info.total], ["swap", memWidget.info.swapTotal - memWidget.info.swapFree, memWidget.info.swapTotal]].filter(m => m[2] > 0)
                RowLayout {
                    required property var modelData
                    spacing: 16
                    BarText {
                        Layout.preferredWidth: 150
                        text: modelData[0]
                        color: Theme.colMuted
                    }
                    Gauge {
                        implicitWidth: 120
                        value: modelData[1] / modelData[2]
                    }
                    BarText {
                        text: modelData[1].toFixed(1) + " / " + modelData[2].toFixed(1) + " GiB"
                    }
                }
            }
            HLine {}
            InfoRows {
                rows: memWidget.topMem
            }
            BarText {
                text: "last " + memWidget.bar.fmtDuration(60 * Config.mem.interval)
                color: Theme.colMuted
            }
        }
    }
}
