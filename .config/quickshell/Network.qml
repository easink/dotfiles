import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

// network bar item, click for details; settings in Config.net
RowLayout {
    id: netWidget
    required property var bar // network data and helpers
    readonly property bool wifi: !!bar.netDev && bar.netSignal >= 0
    readonly property int sev: wifi ? bar.severity(bar.netSignal, Config.net.levels) : 0
    spacing: 8

    BarIcon {
        name: netWidget.bar.netIcon(!!netWidget.bar.netDev, netWidget.bar.netSignal)
        color: netWidget.bar.netDev ? netWidget.bar.sevColor(netWidget.sev, Theme.colFg) : Theme.colWarn
    }
    BarText {
        visible: Config.net.ssid && netWidget.wifi && !!netWidget.bar.netLink.ssid
        text: netWidget.bar.netLink.ssid ?? ""
    }
    BarText {
        visible: netWidget.wifi && netWidget.bar.inRange(netWidget.bar.netSignal, Config.net.pct)
        text: netWidget.bar.netSignal + "%"
        color: netWidget.bar.sevColor(netWidget.sev, Theme.colFg)
    }
    Gauge {
        visible: Config.net.meter && netWidget.wifi
        value: netWidget.bar.netSignal / 100
        fill: netWidget.bar.sevColor(netWidget.sev, Theme.colFocusFg)
    }
    TapHandler {
        onTapped: netPopup.visible = !netPopup.visible
    }

    Process {
        id: addrProc
        stdout: StdioCollector {
            onStreamFinished: netWidget.bar.netAddrs = text.split("\n").map(l => l.match(/\s(inet6?) (\S+)/)).filter(m => m).map(m => ({
                        family: m[1] === "inet" ? "ipv4" : "ipv6",
                        addr: m[2]
                    }))
        }
    }

    // the real upstream servers; /etc/resolv.conf only has the systemd-resolved stub
    FileView {
        id: resolvConf
        path: "/run/systemd/resolve/resolv.conf"
    }

    FileView {
        id: macFile
        path: netWidget.bar.netDev ? "/sys/class/net/" + netWidget.bar.netDev + "/address" : ""
    }

    Timer {
        interval: 2000
        running: netPopup.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            netWidget.bar.refreshLink();
            if (netWidget.bar.netDev)
                addrProc.exec(["ip", "-o", "addr", "show", "dev", netWidget.bar.netDev]);
        }
    }

    PopupFrame {
        id: netPopup
        readonly property var b: netWidget.bar
        anchor.item: netWidget
        implicitWidth: 640
        implicitHeight: popupCol.implicitHeight + 24

        ColumnLayout {
            id: popupCol
            anchors.fill: parent
            anchors.margins: 11
            spacing: 8

            InfoRows {
                rows: (netPopup.b.netDev ? [["device", netPopup.b.netDev], ["network", netPopup.b.netLink.ssid || (netPopup.b.netSignal >= 0 ? "wifi" : "ethernet")]] : [["status", "down"]]).concat([["signal", netPopup.b.netLink.signal ? netPopup.b.netLink.signal + " dBm  " + netPopup.b.netSignal + "%" : ""], ["band", netPopup.b.netLink.freq ? netPopup.b.band(+netPopup.b.netLink.freq) + " (" + netPopup.b.netLink.freq + " MHz)" : ""], ["bitrate", netPopup.b.netLink.rx ? "rx " + netPopup.b.netLink.rx + "  tx " + netPopup.b.netLink.tx + " MBit/s" : ""]])
            }
            HLine {}
            InfoRows {
                rows: netPopup.b.netAddrs.map(a => [a.family, a.addr]).concat([["gateway", netPopup.b.netGateway], ["dns", resolvConf.text().split("\n").filter(l => l.startsWith("nameserver")).map(l => l.split(/\s+/)[1]).join(" ")], ["mac", netPopup.b.netDev ? macFile.text().trim() : ""]])
            }
            HLine {}

            // ↓ green, ↑ orange, scaled to the peak of the last 2 min
            LineGraph {
                id: graph
                readonly property var hist: netPopup.b.netHist
                lines: [[hist.map(s => s[0]), Theme.colFocusFg], [hist.map(s => s[1]), Theme.colWarn]]
                max: Math.max(1024, ...hist.map(s => Math.max(s[0], s[1])))
            }
            BarText {
                text: "peak ↓" + netPopup.b.fmtRate(Math.max(0, ...graph.hist.map(s => s[0]))) + "  ↑" + netPopup.b.fmtRate(Math.max(0, ...graph.hist.map(s => s[1])))
            }
        }
    }
}
