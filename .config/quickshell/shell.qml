//@ pragma UseQApplication
//@ pragma IconTheme Adwaita
// (tray menus need QApplication and a theme that has the -symbolic icons)
//@ pragma Env QSG_RENDER_LOOP=basic
// (the threaded render loop often skips frames on X11 after resizes and re-shows: popups stayed blank or stale)
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: root

    property real cpu: 0
    property var cores: [] // per-core usage 0..1
    property var cpuLast: [] // [idle, total] per /proc/stat cpu line
    property var cpuHist: [] // last 60 totals, Config.cpu.interval apart
    readonly property color tempColor: temp >= tempCrit ? Theme.colCrit : temp >= tempMax ? Theme.colWarn : Theme.colFg
    property int temp: 0
    property int tempMax: 0
    property int tempCrit: 0
    property real disk: 0
    property var mounts: [] // [[mount point, % used]] of local block-device filesystems

    // Network: whichever interface holds the default route
    property string netDev: ""
    property string netIp: ""
    property string netGateway: ""
    property var netLink: ({}) // from `iw link`: ssid, signal (dBm), freq, rx, tx (MBit/s)
    property var netAddrs: [] // [{family, addr}] from `ip addr`
    property int netSignal: -1 // -1 = not wifi
    property real netDown: 0
    property real netUp: 0
    property var netLast: null
    property var netHist: [] // last 60 [down, up] samples, Config.net.interval apart

    readonly property var battery: UPower.displayDevice
    readonly property int batPerc: Math.round(battery.percentage * 100)
    readonly property int batSev: UPower.onBattery ? severity(batPerc, Config.bat.levels) : 0
    readonly property color batColor: sevColor(batSev, Theme.colFocusFg)
    // health and model only exist on the real battery, not on the combined displayDevice
    readonly property var bat0: UPower.devices.values.find(d => d.isLaptopBattery) ?? null
    property var batHist: [] // last 480 percentages, Config.bat.interval apart
    property var wx: null // last good open-meteo response, shared with the gkrellm panel
    readonly property var xmonad: xmonadBar // workspaces, layoutName, title

    anchors {
        top: true
        left: true
        right: true
    }
    implicitHeight: 26
    color: Theme.colBg
    // leave room for a full-height gkrellm panel
    margins.left: gkrellm.fullHeight && gkrellm.side === "left" ? gkrellm.implicitWidth : 0
    margins.right: gkrellm.fullHeight && gkrellm.side !== "left" ? gkrellm.implicitWidth : 0

    // bytes/s
    function fmtRate(b) {
        return b < 1024 ? Math.round(b) + "B" : b < 1048576 ? Math.round(b / 1024) + "K" : (b / 1048576).toFixed(1) + "M";
    }

    // command passed here, not bound: a binding on netDev may not have updated yet inside onNetDevChanged
    function refreshLink() {
        if (netDev)
            linkProc.exec(["iw", "dev", netDev, "link"]);
    }

    // `df --output=source,pcent,target` -> [[mount point, % used]], real disks only (no tmpfs, efivarfs, loop)
    function parseDf(text) {
        return text.split("\n").map(l => l.match(/^(\/dev\/\S+)\s+(\d+)%\s+(.+)$/)).filter(m => m && !m[1].startsWith("/dev/loop")).map(m => [m[3], parseInt(m[2])]);
    }

    function parseLink(text) {
        const g = re => (text.match(re) ?? [])[1] ?? "";
        return {
            ssid: g(/^\s*SSID: (.*)$/m),
            signal: g(/signal: (-?\d+)/),
            freq: g(/freq: (\d+)/),
            rx: g(/rx bitrate: ([\d.]+)/),
            tx: g(/tx bitrate: ([\d.]+)/)
        };
    }

    // /proc/stat "cpu" + "cpuN" lines -> rows [idle, total], use 0..1 since prevRows (index 0 = total)
    function cpuUsage(prevRows, statText) {
        const rows = statText.split("\n").filter(l => l.startsWith("cpu")).map(l => {
            const f = l.split(/\s+/).slice(1, 9).map(Number);
            return [f[3] + f[4], f.reduce((a, b) => a + b, 0)];
        });
        return {
            rows,
            use: rows.map(([idle, total], i) => {
                const p = prevRows[i];
                return p && total > p[1] ? 1 - (idle - p[0]) / (total - p[1]) : 0;
            })
        };
    }

    // en_GB: English names, Monday first, ISO weeks (LANG=C would start on Sunday)
    readonly property var calLocale: Qt.locale("en_GB")

    function isoWeek(d) {
        const t = new Date(Date.UTC(d.getFullYear(), d.getMonth(), d.getDate()));
        t.setUTCDate(t.getUTCDate() + 4 - (t.getUTCDay() || 7)); // Thursday of this week decides the year
        return Math.ceil(((t - Date.UTC(t.getUTCFullYear(), 0, 1)) / 864e5 + 1) / 7);
    }

    function fmtDuration(s) {
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        return (d ? d + "d " : "") + h + "h " + m + "m";
    }

    // seconds -> "m:ss"
    function fmtTime(s) {
        s = Math.max(0, Math.floor(s));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }

    // Spotify first, then the first playing one, then any; null without players
    function pickPlayer(players) {
        return players.find(p => /spotify/i.test(p.identity + " " + p.desktopEntry)) ?? players.find(p => p.isPlaying) ?? players[0] ?? null;
    }

    function band(mhz) {
        return mhz < 3000 ? "2.4 GHz" : mhz < 5925 ? "5 GHz" : "6 GHz";
    }

    // 0 normal, 1 warning, 2 critical; levels: [warning, critical], critical < warning when low is bad
    function severity(v, levels) {
        if (!levels)
            return 0;
        const s = levels[1] < levels[0] ? -1 : 1;
        return s * v >= s * levels[1] ? 2 : s * v >= s * levels[0] ? 1 : 0;
    }

    function sevColor(sev, normal) {
        return sev === 2 ? Theme.colCrit : sev === 1 ? Theme.colWarn : normal;
    }

    function inRange(v, range) {
        return !!range && v >= range[0] && v <= range[1];
    }

    // Adwaita icon names; levels in 10% steps, 100% on AC is "charged" (there is no 100-charging)
    function batIcon(perc, onBattery, charging) {
        const lvl = Math.min(100, Math.round(perc / 10) * 10);
        return "battery-level-" + lvl + (onBattery ? "" : lvl === 100 ? "-charged" : charging ? "-charging" : "-plugged-in") + "-symbolic";
    }

    function volIcon(vol, muted) {
        return "audio-volume-" + (muted || vol <= 0 ? "muted" : vol < 1 / 3 ? "low" : vol < 2 / 3 ? "medium" : vol <= 1 ? "high" : "overamplified") + "-symbolic";
    }

    // signal: -1 = wired, 0..100 = wifi; same thresholds as GNOME
    function netIcon(up, signal) {
        return !up ? "network-offline-symbolic" : signal < 0 ? "network-wired-symbolic" : "network-wireless-signal-" + (signal > 80 ? "excellent" : signal > 55 ? "good" : signal > 30 ? "ok" : signal > 5 ? "weak" : "none") + "-symbolic";
    }

    // WMO weather code -> [word, Adwaita icon]; Terminus has no emoji; Adwaita has night icons for clear and few-clouds only
    function wxKind(c, night) {
        const k = [[0, "clear", "clear"], [2, "fair", "few-clouds"], [3, "cloudy", "overcast"], [48, "fog", "fog"], [57, "drizzle", "showers-scattered"], [67, "rain", "showers"], [77, "snow", "snow"], [82, "showers", "showers-scattered"], [86, "snow", "snow"], [99, "storm", "storm"]].find(r => c <= r[0]) ?? [99, "storm", "storm"];
        return [k[1], "weather-" + k[2] + (night && c <= 2 ? "-night" : "") + "-symbolic"];
    }

    // gkrellm's weather label opens the same popup
    function toggleWx(item, edges) {
        weather.toggle(item, edges);
    }

    onNetDevChanged: {
        netLink = {};
        netAddrs = [];
        netLast = null;
        netHist = [];
        refreshLink();
    }

    Component.onCompleted: {
        console.assert(fmtRate(0) === "0B" && fmtRate(2048) === "2K" && fmtRate(1572864) === "1.5M", "fmtRate self-check failed");
        console.assert(JSON.stringify(parseDf("Filesystem Use% Mounted on\n/dev/nvme0n1p2  44% /\ntmpfs  1% /run\n/dev/loop0 100% /snap/x\n/dev/sda1  91% /mnt/my disk\n")) === '[["/",44],["/mnt/my disk",91]]', "parseDf self-check failed");
        const l = parseLink("Connected to x\n\tSSID: my net\n\tfreq: 5220.0\n\tsignal: -52 dBm\n\trx bitrate: 400.0 MBit/s VHT\n\ttx bitrate: 6.5 MBit/s");
        const c0 = cpuUsage([], "cpu  10 0 10 80 0 0 0 0\ncpu0 10 0 10 80 0 0 0 0\nintr 1");
        const c1 = cpuUsage(c0.rows, "cpu  20 0 20 160 0 0 0 0\ncpu0 60 0 10 130 0 0 0 0\nintr 2");
        console.assert(c0.rows.length === 2 && Math.abs(c1.use[0] - 0.2) < 1e-9 && c1.use[1] === 0.5, "cpuUsage self-check failed");
        console.assert(isoWeek(new Date(2026, 11, 12)) === 50 && isoWeek(new Date(2027, 0, 1)) === 53 && isoWeek(new Date(2026, 0, 1)) === 1 && isoWeek(new Date(2024, 11, 30)) === 1, "isoWeek self-check failed");
        console.assert(fmtDuration(3 * 86400 + 2 * 3600 + 5 * 60 + 7) === "3d 2h 5m" && fmtDuration(59) === "0h 0m", "fmtDuration self-check failed");
        console.assert(fmtTime(187.6) === "3:07" && fmtTime(-1) === "0:00" && fmtTime(3600) === "60:00", "fmtTime self-check failed");
        const mpv = {identity: "mpv", desktopEntry: "mpv", isPlaying: false}, ff = {identity: "Mozilla Firefox", desktopEntry: "firefox", isPlaying: true}, sp = {identity: "Spotify", desktopEntry: "spotify", isPlaying: false};
        console.assert(pickPlayer([mpv, ff, sp]) === sp && pickPlayer([mpv, ff]) === ff && pickPlayer([mpv]) === mpv && pickPlayer([]) === null, "pickPlayer self-check failed");
        console.assert(l.ssid === "my net" && l.signal === "-52" && l.freq === "5220" && l.rx === "400.0" && l.tx === "6.5" && band(5220) === "5 GHz", "parseLink self-check failed");
        console.assert(severity(50, [80, 95]) === 0 && severity(80, [80, 95]) === 1 && severity(99, [80, 95]) === 2 && severity(30, [25, 5]) === 0 && severity(25, [25, 5]) === 1 && severity(3, [25, 5]) === 2 && severity(99, null) === 0, "severity self-check failed");
        console.assert(inRange(10, [0, 25]) && !inRange(30, [0, 25]) && !inRange(10, null), "inRange self-check failed");
        console.assert(batIcon(57, true, false) === "battery-level-60-symbolic" && batIcon(42, false, true) === "battery-level-40-charging-symbolic" && batIcon(80, false, false) === "battery-level-80-plugged-in-symbolic" && batIcon(99, false, true) === "battery-level-100-charged-symbolic", "batIcon self-check failed");
        console.assert(volIcon(0.5, true) === "audio-volume-muted-symbolic" && volIcon(0, false) === "audio-volume-muted-symbolic" && volIcon(0.2, false) === "audio-volume-low-symbolic" && volIcon(1, false) === "audio-volume-high-symbolic" && volIcon(1.2, false) === "audio-volume-overamplified-symbolic", "volIcon self-check failed");
        console.assert(netIcon(false, 50) === "network-offline-symbolic" && netIcon(true, -1) === "network-wired-symbolic" && netIcon(true, 60) === "network-wireless-signal-good-symbolic" && netIcon(true, 0) === "network-wireless-signal-none-symbolic", "netIcon self-check failed");
        console.assert([0, 2, 3, 45, 55, 63, 73, 81, 86, 95].map(c => wxKind(c)[0]).join() === "clear,fair,cloudy,fog,drizzle,rain,snow,showers,snow,storm" && wxKind(73)[1] === "weather-snow-symbolic" && wxKind(1, true)[1] === "weather-few-clouds-night-symbolic" && wxKind(73, true)[1] === "weather-snow-symbolic", "wxKind self-check failed");
    }

    component Sep: Rectangle {
        implicitWidth: 3
        implicitHeight: 3
        radius: 1.5
        color: Theme.colSep
    }

    FileView {
        id: procStat
        path: "/proc/stat"
        onLoaded: {
            const u = root.cpuUsage(root.cpuLast, text());
            if (root.cpuLast.length) {
                root.cpu = u.use[0];
                root.cores = u.use.slice(1);
                root.cpuHist = root.cpuHist.concat([u.use[0]]).slice(-60);
            }
            root.cpuLast = u.rows;
        }
    }

    Process {
        id: routeProc
        command: ["ip", "-o", "-4", "route", "get", "1.1.1.1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/(?: via (\S+))? dev (\S+).* src (\S+)/);
                root.netGateway = m?.[1] ?? "";
                root.netDev = m ? m[2] : "";
                root.netIp = m ? m[3] : "";
            }
        }
    }

    FileView {
        id: procWireless
        path: "/proc/net/wireless"
        onLoaded: {
            const line = text().split("\n").find(l => l.trim().startsWith(root.netDev + ":"));
            root.netSignal = root.netDev && line ? Math.round(parseFloat(line.trim().split(/\s+/)[2]) * 100 / 70) : -1;
        }
    }

    FileView {
        id: procNetDev
        path: "/proc/net/dev"
        onLoaded: {
            const line = text().split("\n").find(l => l.trim().startsWith(root.netDev + ":"));
            if (!root.netDev || !line)
                return;
            const f = line.split(":")[1].trim().split(/\s+/).map(Number);
            const now = Date.now();
            const last = root.netLast;
            if (last) {
                const dt = (now - last.t) / 1000;
                root.netDown = (f[0] - last.rx) / dt;
                root.netUp = (f[8] - last.tx) / dt;
                root.netHist = root.netHist.concat([[root.netDown, root.netUp]]).slice(-60);
            }
            root.netLast = {
                rx: f[0],
                tx: f[8],
                t: now
            };
        }
    }

    // needs `iw` in PATH; without it the link info just stays empty
    Process {
        id: linkProc
        stdout: StdioCollector {
            onStreamFinished: root.netLink = root.parseLink(text)
        }
    }

    // hwmonN can change between boots, so look it up once; then read the files directly
    Process {
        id: hwmonProc
        property string dir: ""
        running: Config.cpu.enable
        command: ["sh", "-c", "echo /sys/devices/platform/coretemp.0/hwmon/hwmon*"]
        stdout: StdioCollector {
            onStreamFinished: hwmonProc.dir = text.trim()
        }
    }
    FileView {
        id: tempFile
        path: hwmonProc.dir ? hwmonProc.dir + "/temp1_input" : ""
        onLoaded: root.temp = parseInt(text())
    }
    FileView {
        path: hwmonProc.dir ? hwmonProc.dir + "/temp1_max" : ""
        onLoaded: root.tempMax = parseInt(text())
    }
    FileView {
        path: hwmonProc.dir ? hwmonProc.dir + "/temp1_crit" : ""
        onLoaded: root.tempCrit = parseInt(text())
    }

    Process {
        id: dfProc
        // -l: local only, and no hanging on an unreachable network mount
        command: ["df", "-l", "--output=source,pcent,target"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.mounts = root.parseDf(text);
                root.disk = (root.mounts.find(m => m[0] === "/")?.[1] ?? 0) / 100;
            }
        }
    }

    Timer {
        interval: Config.cpu.interval * 1000
        running: Config.cpu.enable
        repeat: true
        triggeredOnStart: true
        onTriggered: procStat.reload()
    }
    Timer {
        interval: Config.net.interval * 1000
        running: Config.net.enable
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            procWireless.reload();
            procNetDev.reload();
        }
    }
    // the route only changes on (dis)connect, roaming or vpn: look it up on those events instead of polling
    Process {
        running: Config.net.enable
        command: ["ip", "monitor", "address", "route"]
        onStarted: routeDebounce.restart()
        stdout: SplitParser {
            onRead: routeDebounce.restart()
        }
    }
    Timer {
        id: routeDebounce
        interval: 200 // one lookup per burst of events
        onTriggered: routeProc.running ? restart() : routeProc.running = true
    }
    Timer {
        interval: Config.cpu.tempInterval * 1000
        running: Config.cpu.enable
        repeat: true
        onTriggered: tempFile.reload()
    }
    Timer {
        interval: Config.net.linkInterval * 1000
        running: Config.net.enable
        repeat: true
        onTriggered: root.refreshLink()
    }
    Timer {
        interval: Config.disk.interval * 1000
        running: Config.disk.enable
        repeat: true
        triggeredOnStart: true
        onTriggered: dfProc.running = true
    }
    Timer {
        interval: Config.bat.interval * 1000
        running: Config.bat.enable
        repeat: true
        triggeredOnStart: true
        onTriggered: if (root.battery.ready)
            root.batHist = root.batHist.concat([root.batPerc]).slice(-480)
    }

    Process {
        id: wxProc
        command: ["curl", "-sf", "--max-time", "20", "https://api.open-meteo.com/v1/forecast?latitude=" + Config.weather.lat + "&longitude=" + Config.weather.lon + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code,is_day&hourly=temperature_2m,weather_code,is_day&forecast_hours=12&daily=temperature_2m_min,temperature_2m_max,weather_code&timezone=auto&wind_speed_unit=ms"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.wx = JSON.parse(text);
                } catch (e) {} // offline or bad reply: keep the last data
            }
        }
    }
    Timer {
        interval: Config.weather.interval * 1000
        running: Config.weather.enable || Config.gkrellm.weather
        repeat: true
        triggeredOnStart: true
        onTriggered: wxProc.running = true
    }

    Gkrellm {
        id: gkrellm
        bar: root
        side: Config.gkrellm.side
        fullHeight: Config.gkrellm.fullHeight
        implicitWidth: Config.gkrellm.width
        coreCharts: Config.gkrellm.coreCharts
        cpuText: Config.gkrellm.cpuText
        showClock: Config.gkrellm.clock
        showDate: Config.gkrellm.date
        showWeather: Config.gkrellm.weather
        chartHeight: Config.gkrellm.chartHeight
        meterHeight: Config.gkrellm.meterHeight
    }

    LazyLoader {
        active: Config.notify.enable
        Notifications {
            bar: root
            timeout: Config.notify.timeout
        }
    }

    Launcher {}

    RowLayout {
        anchors.fill: parent
        anchors.rightMargin: 8
        spacing: 8

        XMonad {
            id: xmonadBar
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        // Now playing, click for art and controls
        Media {
            id: mediaItem
            bar: root
            visible: !!player
        }
        Sep {
            visible: mediaItem.visible
        }

        // Disk, only while a local mount is at warning or above
        Disk {
            id: diskItem
            bar: root
            visible: Config.disk.enable && warn.length > 0
        }
        Sep {
            visible: diskItem.visible
        }

        // CPU, temperature only when hot, click for details
        Cpu {
            bar: root
            visible: Config.cpu.enable
        }
        Sep {
            visible: Config.cpu.enable
        }

        // Memory in use, only at warning or above
        Mem {
            id: memItem
            bar: root
            visible: Config.mem.enable && sev > 0
        }
        Sep {
            visible: memItem.visible
        }

        // Battery, click for details
        Battery {
            bar: root
            visible: Config.bat.enable
        }
        Sep {
            visible: Config.bat.enable
        }

        // Volume, scroll to change, click to mute
        Volume {
            bar: root
            visible: Config.vol.enable
        }
        Sep {
            visible: Config.vol.enable
        }

        // Network, click for details
        Network {
            bar: root
            visible: Config.net.enable
        }
        Sep {
            visible: Config.net.enable
        }

        // Weather, click for the forecast
        Weather {
            id: weather
            bar: root
            visible: Config.weather.enable
        }
        Sep {
            visible: Config.weather.enable
        }

        // Claude usage, click for all limits
        Claude {
            bar: root
            visible: Config.claude.enable
        }
        Sep {
            visible: Config.claude.enable
        }

        // Clock, click for calendar
        Clock {
            bar: root
            visible: Config.clock.enable
        }

        // Tray
        Sep {
            // without the clock, the previous item's separator already sits before the tray
            visible: Config.clock.enable && SystemTray.items.values.length > 0
        }
        Tray {
            bar: root
        }
    }
}
