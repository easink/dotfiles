import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts

// GKrellM-style monitor column at the left or right screen edge; cpu, net, temp, fs and battery come from the bar (hidden when Config.<item>.enable is off)
PanelWindow {
    id: gk
    required property var bar
    property string side: "right" // or "left"
    property bool fullHeight: false // true: from the screen top; the bar then ends at the panel (see shell.qml margins)
    property bool coreCharts: true // false: a grid of thin meters instead
    property bool cpuText: true // text on the cpu and core charts
    property bool showClock: true
    property bool showDate: true
    property bool showWeather: true
    property int chartHeight: 40
    property int meterHeight: 6
    // GKrellM BlueSteel theme (~/.gkrellm2/themes/BlueSteel/gkrellmrc) on urxvt backgrounds (Solarized, ~/.Xdefaults)
    property color colBg: "#002b36"
    property color colFg: "#9c9bb5"
    property color colLabel: "#ffffff"
    property color colHost: "#99e38e"
    property color colChartText: "#efd097"
    property color colDim: "#073642" // chart background, meter track, lines
    property color colMeter: "#93dbff"
    property color chartIn: "#268bd2" // urxvt blue (color4)
    property color chartOut: "#00b084"

    property var coreHist: [] // per core: last 60 values, Config.cpu.interval apart
    property string host: ""
    property string procs: ""
    property var loadHist: [] // last 60 1-min loads, Config.gkrellm.interval apart
    property var diskLast: null
    property var diskHist: [] // last 60 [read, write] bytes/s, Config.gkrellm.interval apart

    anchors {
        top: true
        bottom: true
        left: side === "left"
        right: side !== "left"
    }
    margins.top: fullHeight ? 0 : bar.implicitHeight
    // own layer, otherwise quickshell shrinks the bar (created later) to make room for this panel
    aboveWindows: false
    implicitWidth: 150
    color: gk.colBg

    Connections {
        target: gk.bar
        function onCoresChanged() {
            gk.coreHist = gk.bar.cores.map((v, i) => (gk.coreHist[i] ?? []).concat([v]).slice(-60));
        }
    }

    // /proc/diskstats -> [bytes read, bytes written], whole disks only (no partitions, loop, dm)
    function diskIo(text) {
        return text.split("\n").map(l => l.trim().split(/\s+/)).filter(f => /^(nvme\d+n\d+|sd[a-z]+|vd[a-z]+|mmcblk\d+)$/.test(f[2])).reduce(([r, w], f) => [r + f[5] * 512, w + f[9] * 512], [0, 0]);
    }

    function meminfo(key) {
        return parseInt((meminfoFile.text().match(new RegExp("^" + key + ":\\s+(\\d+)", "m")) ?? [])[1] ?? 0) / 1048576; // GiB
    }

    Component.onCompleted: {
        console.assert(side === "left" || side === "right", "Gkrellm side must be \"left\" or \"right\", got \"" + side + "\"; using right");
        const d = diskIo("259 0 nvme0n1 1 0 10 0 1 0 20 0\n259 1 nvme0n1p1 1 0 99 0 1 0 99 0\n7 0 loop0 1 0 99 0 0 0 99 0");
        console.assert(d[0] === 5120 && d[1] === 10240, "diskIo self-check failed");
    }

    // capped at the column width: wider text would widen the whole layout and push it off-centre
    component Txt: Text {
        Layout.maximumWidth: gk.width - 12 // the column's margins
        elide: Text.ElideRight
        color: gk.colFg
        font.family: "Terminus"
        font.pixelSize: 16
    }

    // label left, value right
    component Row2: RowLayout {
        property string label
        property string value
        property color valueColor: gk.colFg
        Layout.fillWidth: true
        Txt {
            Layout.fillWidth: true
            text: parent.label
            color: gk.colLabel
        }
        Txt {
            text: parent.value
            color: parent.valueColor
        }
    }

    component Meter: Rectangle {
        property real value // 0..1
        property color fill: gk.colMeter
        Layout.fillWidth: true
        implicitHeight: gk.meterHeight
        color: gk.colDim
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, parent.value))
            height: parent.height
            color: parent.fill
        }
    }

    // lines: [[values, color]], 60 slots right-aligned, scaled 0..max, label above the chart
    component Chart: ColumnLayout {
        property var lines: []
        property real max: 1
        property string label
        Layout.fillWidth: true
        spacing: 0
        onLinesChanged: canvas.requestPaint()
        Txt {
            visible: !!parent.label
            text: parent.label
            color: gk.colChartText
            font.pixelSize: 14
        }
        Canvas {
            id: canvas
            Layout.fillWidth: true
            implicitHeight: gk.chartHeight
            onPaint: {
                const ctx = getContext("2d");
                const lines = parent.lines, max = parent.max;
                ctx.reset();
                ctx.fillStyle = gk.colDim;
                ctx.fillRect(0, 0, width, height);
                ctx.lineWidth = 1.5;
                const trace = values => {
                    ctx.beginPath();
                    values.forEach((v, j) => {
                        const x = width * (j + 60 - values.length) / 59;
                        const y = height - 1 - (height - 2) * Math.min(v, max) / max;
                        j ? ctx.lineTo(x, y) : ctx.moveTo(x, y);
                    });
                };
                // opaque fills in the exact bar colours, then all lines on top so a covered series stays visible
                for (const [values, col] of lines) {
                    if (!values.length)
                        continue;
                    trace(values);
                    ctx.lineTo(width, height);
                    ctx.lineTo(width * (60 - values.length) / 59, height);
                    ctx.fillStyle = col;
                    ctx.fill();
                }
                for (const [values, col] of lines) {
                    trace(values);
                    ctx.strokeStyle = col;
                    ctx.stroke();
                }
            }
        }
    }

    component HLine: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: gk.colDim
    }

    Process {
        command: ["uname", "-n"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: gk.host = text.trim()
        }
    }
    FileView {
        id: diskstatsFile
        path: "/proc/diskstats"
        onLoaded: {
            const now = Date.now();
            const [r, w] = gk.diskIo(text());
            if (gk.diskLast) {
                const dt = (now - gk.diskLast.t) / 1000;
                gk.diskHist = gk.diskHist.concat([[(r - gk.diskLast.r) / dt, (w - gk.diskLast.w) / dt]]).slice(-60);
            }
            gk.diskLast = {
                r,
                w,
                t: now
            };
        }
    }
    FileView {
        id: loadavgFile
        path: "/proc/loadavg"
        onLoaded: {
            const f = text().split(" ");
            gk.procs = f[3].split("/")[1];
            gk.loadHist = gk.loadHist.concat([parseFloat(f[0])]).slice(-60);
        }
    }
    FileView {
        id: meminfoFile
        path: "/proc/meminfo"
    }
    Timer {
        interval: Config.gkrellm.interval * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            diskstatsFile.reload();
            loadavgFile.reload();
            meminfoFile.reload();
        }
    }
    SystemClock {
        id: clock
        enabled: gk.showClock || gk.showDate
        precision: SystemClock.Minutes
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 6
        spacing: 6

        // host + clock
        Txt {
            Layout.alignment: Qt.AlignHCenter
            text: gk.host
            color: gk.colHost
        }
        Txt {
            visible: gk.showClock
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: Theme.colFocusFg
            font.pixelSize: 32
        }
        Txt {
            visible: gk.showDate
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatDateTime(clock.date, "ddd d MMM")
        }
        Txt {
            id: wxLabel
            visible: gk.showWeather
            Layout.alignment: Qt.AlignHCenter
            text: gk.bar.wx ? Math.round(gk.bar.wx.current.temperature_2m) + "°C " + gk.bar.wxKind(gk.bar.wx.current.weather_code)[0] : "weather --"
            TapHandler {
                onTapped: gk.bar.toggleWx(wxLabel, gk.side === "left" ? Edges.Right : Edges.Left)
            }
        }
        HLine {}

        // cpu: total chart + a chart or meter per core
        Chart {
            visible: Config.cpu.enable
            lines: [[gk.bar.cpuHist, gk.chartIn]]
            label: gk.cpuText ? "cpu " + Math.round(gk.bar.cpu * 100) + "%" : ""
        }
        Repeater {
            model: gk.coreCharts && Config.cpu.enable ? gk.coreHist.length : 0 // a count, so charts aren't recreated every update
            Chart {
                required property int index
                readonly property var hist: gk.coreHist[index] ?? []
                lines: [[hist, gk.chartIn]]
                label: gk.cpuText ? "c" + index + " " + Math.round((hist[hist.length - 1] ?? 0) * 100) + "%" : ""
            }
        }
        GridLayout {
            visible: !gk.coreCharts && Config.cpu.enable
            Layout.fillWidth: true
            columns: 7
            columnSpacing: 4
            rowSpacing: 4
            Repeater {
                model: gk.bar.cores
                Meter {
                    required property real modelData
                    value: modelData
                }
            }
        }

        Chart {
            lines: [[gk.loadHist, gk.chartIn]]
            max: Math.max(1, ...gk.loadHist)
            label: "load " + (gk.loadHist[gk.loadHist.length - 1] ?? 0).toFixed(2) + " · " + gk.procs
        }

        Row2 {
            visible: Config.cpu.enable
            label: "temp"
            value: Math.round(gk.bar.temp / 1000) + "°C"
            valueColor: gk.bar.tempColor === Theme.colFg ? gk.colFg : gk.bar.tempColor
        }
        Meter {
            visible: Config.cpu.enable
            value: gk.bar.tempCrit ? gk.bar.temp / gk.bar.tempCrit : 0
            fill: gk.bar.tempColor === Theme.colFg ? gk.colMeter : gk.bar.tempColor
        }
        HLine {}

        // read blue, write teal
        Chart {
            readonly property var last: gk.diskHist[gk.diskHist.length - 1] ?? [0, 0]
            lines: [[gk.diskHist.map(s => s[0]), gk.chartIn], [gk.diskHist.map(s => s[1]), gk.chartOut]]
            max: Math.max(1048576, ...gk.diskHist.map(s => Math.max(s[0], s[1])))
            label: "r " + gk.bar.fmtRate(last[0]) + " w " + gk.bar.fmtRate(last[1])
        }

        // down blue, up teal
        Txt {
            visible: Config.net.enable
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: gk.bar.netLink.ssid || gk.bar.netDev || "down"
            color: gk.colLabel
        }
        Chart {
            visible: Config.net.enable
            lines: [[gk.bar.netHist.map(s => s[0]), gk.chartIn], [gk.bar.netHist.map(s => s[1]), gk.chartOut]]
            max: Math.max(1024, ...gk.bar.netHist.map(s => Math.max(s[0], s[1])))
            label: "↓" + gk.bar.fmtRate(gk.bar.netDown) + " ↑" + gk.bar.fmtRate(gk.bar.netUp)
        }
        HLine {}

        Row2 {
            label: "mem"
            value: (gk.meminfo("MemTotal") - gk.meminfo("MemAvailable")).toFixed(1) + "/" + gk.meminfo("MemTotal").toFixed(0) + "G"
        }
        Meter {
            value: 1 - gk.meminfo("MemAvailable") / gk.meminfo("MemTotal")
        }
        Row2 {
            visible: Config.disk.enable
            label: "fs /"
            value: Math.round(gk.bar.disk * 100) + "%"
        }
        Meter {
            visible: Config.disk.enable
            value: gk.bar.disk
        }
        HLine {
            visible: Config.bat.enable
        }

        Row2 {
            visible: Config.bat.enable
            readonly property var b: gk.bar.battery
            readonly property real secs: b.state === UPowerDeviceState.Discharging ? b.timeToEmpty : b.state === UPowerDeviceState.Charging ? b.timeToFull : 0
            label: UPower.onBattery ? "bat" : "ac"
            value: gk.bar.batPerc + "%" + (secs ? " " + gk.bar.fmtDuration(secs) : "")
            valueColor: gk.bar.batColor === Theme.colFocusFg ? gk.colFg : gk.bar.batColor
        }
        Meter {
            visible: Config.bat.enable
            value: gk.bar.batPerc / 100
            fill: gk.bar.batColor === Theme.colFocusFg ? gk.colMeter : gk.bar.batColor
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
