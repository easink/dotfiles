import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

// CPU bar item, temperature only when hot, click for details; settings in Config.cpu
RowLayout {
    id: cpuWidget
    required property var bar // cpu data and helpers
    readonly property int pct: Math.round(bar.cpu * 100)
    readonly property int sev: bar.severity(pct, Config.cpu.levels)
    property var freq: ({
            avg: 0,
            max: 0,
            governor: ""
        }) // GHz
    property var topProcs: [] // [[pct, name]]

    function meminfo(key) {
        return parseInt((meminfoFile.text().match(new RegExp("^" + key + ":\\s+(\\d+)", "m")) ?? [])[1] ?? 0) / 1048576; // GiB
    }

    spacing: 8

    BarIcon {
        name: "power-profile-performance-symbolic" // Adwaita has no cpu icon
        color: cpuWidget.bar.sevColor(cpuWidget.sev, Theme.colFg)
    }
    BarText {
        visible: cpuWidget.bar.inRange(cpuWidget.pct, Config.cpu.pct)
        text: cpuWidget.pct + "%"
        color: cpuWidget.bar.sevColor(cpuWidget.sev, Theme.colFg)
    }
    Gauge {
        visible: Config.cpu.meter
        value: cpuWidget.bar.cpu
        fill: cpuWidget.bar.sevColor(cpuWidget.sev, Theme.colFocusFg)
    }
    BarText {
        visible: cpuWidget.bar.tempMax > 0 && cpuWidget.bar.temp >= cpuWidget.bar.tempMax
        text: Math.round(cpuWidget.bar.temp / 1000) + "°C"
        color: cpuWidget.bar.tempColor
    }
    TapHandler {
        onTapped: cpuPopup.visible = !cpuPopup.visible
    }

    FileView {
        id: cpuinfoFile
        path: "/proc/cpuinfo"
    }
    FileView {
        id: loadavgFile
        path: "/proc/loadavg"
    }
    FileView {
        id: meminfoFile
        path: "/proc/meminfo"
    }
    Process {
        id: freqProc
        command: ["sh", "-c", "cat /sys/devices/system/cpu/cpu*/cpufreq/scaling_cur_freq /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                const khz = l.slice(0, -1).map(Number);
                cpuWidget.freq = {
                    avg: khz.reduce((a, b) => a + b, 0) / khz.length / 1e6,
                    max: Math.max(...khz) / 1e6,
                    governor: l[l.length - 1]
                };
            }
        }
    }
    // top's 2nd sample is current usage; ps would give lifetime averages
    Process {
        id: topProc
        command: ["sh", "-c", "top -b -n 2 -d 1 -o %CPU -w 200 | awk '/^top -/{n++} n==2 && /^ *[0-9]/' | head -5"]
        stdout: StdioCollector {
            onStreamFinished: cpuWidget.topProcs = text.trim().split("\n").filter(l => l).map(l => {
                const f = l.trim().split(/\s+/);
                return [f[8] + "%", f.slice(11).join(" ").replace(/^\.(.+)-wrap.*$/, "$1")]; // nix ".foo-wrapped" -> "foo"
            })
        }
    }
    Timer {
        interval: 2000
        running: cpuPopup.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            loadavgFile.reload();
            meminfoFile.reload();
            freqProc.running = true;
            topProc.running = true;
        }
    }

    PopupFrame {
        id: cpuPopup
        anchor.item: cpuWidget
        implicitWidth: 640
        implicitHeight: cpuCol.implicitHeight + 24

        ColumnLayout {
            id: cpuCol
            anchors.fill: parent
            anchors.margins: 11
            spacing: 8

            RowLayout {
                BarText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: (cpuinfoFile.text().match(/model name\s*:\s*(.*)/)?.[1] ?? "cpu").replace(/\((TM|R)\)/g, "")
                }
                BarText {
                    text: cpuWidget.pct + "%"
                }
            }
            LineGraph {
                lines: [[cpuWidget.bar.cpuHist, Theme.colFocusFg]]
                max: 1
            }
            GridLayout {
                Layout.fillWidth: true
                columns: 7
                columnSpacing: 8
                rowSpacing: 8
                Repeater {
                    model: cpuWidget.bar.cores
                    Gauge {
                        required property real modelData
                        Layout.fillWidth: true
                        value: modelData
                    }
                }
            }
            HLine {}
            InfoRows {
                rows: [["load", loadavgFile.text().split(" ").slice(0, 3).join("  ")], ["clock", cpuWidget.freq.governor ? cpuWidget.freq.avg.toFixed(1) + " GHz avg · " + cpuWidget.freq.max.toFixed(1) + " max  (" + cpuWidget.freq.governor + ")" : ""]]
            }
            RowLayout {
                spacing: 16
                BarText {
                    Layout.preferredWidth: 150
                    text: "temp"
                    color: Theme.colMuted
                }
                BarText {
                    text: Math.round(cpuWidget.bar.temp / 1000) + "°C"
                    color: cpuWidget.bar.tempColor
                }
            }
            HLine {}
            Repeater {
                model: [["memory", cpuWidget.meminfo("MemTotal") - cpuWidget.meminfo("MemAvailable"), cpuWidget.meminfo("MemTotal")], ["swap", cpuWidget.meminfo("SwapTotal") - cpuWidget.meminfo("SwapFree"), cpuWidget.meminfo("SwapTotal")]].filter(m => m[2] > 0)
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
                rows: cpuWidget.topProcs
            }
        }
    }
}
