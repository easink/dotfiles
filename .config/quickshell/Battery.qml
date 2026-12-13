import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import QtQuick.Layouts

// battery bar item, click for details; settings in Config.bat
RowLayout {
    id: batWidget
    required property var bar // battery data and helpers
    spacing: 8

    BarIcon {
        name: batWidget.bar.batIcon(batWidget.bar.batPerc, UPower.onBattery, batWidget.bar.battery.state === UPowerDeviceState.Charging)
        color: batWidget.bar.sevColor(batWidget.bar.batSev, Theme.colFg)
    }
    BarText {
        visible: batWidget.bar.inRange(batWidget.bar.batPerc, Config.bat.pct) || (!UPower.onBattery && batWidget.bar.batPerc < 100)
        text: batWidget.bar.batPerc + "%"
        color: batWidget.bar.sevColor(batWidget.bar.batSev, Theme.colFg)
    }
    Gauge {
        visible: Config.bat.meter && UPower.onBattery
        value: batWidget.bar.batPerc / 100
        fill: batWidget.bar.batColor
    }
    TapHandler {
        onTapped: batPopup.visible = !batPopup.visible
    }

    // UPower doesn't expose charge cycles
    FileView {
        id: cyclesFile
        path: batWidget.bar.bat0 ? "/sys/class/power_supply/" + batWidget.bar.bat0.nativePath + "/cycle_count" : ""
    }

    PopupFrame {
        id: batPopup
        readonly property var battery: batWidget.bar.battery
        readonly property var bat0: batWidget.bar.bat0
        anchor.item: batWidget
        implicitWidth: 640
        implicitHeight: batCol.implicitHeight + 24
        onVisibleChanged: if (visible)
            cyclesFile.reload()

        ColumnLayout {
            id: batCol
            anchors.fill: parent
            anchors.margins: 11
            spacing: 8

            RowLayout {
                BarText {
                    Layout.fillWidth: true
                    text: UPowerDeviceState.toString(batPopup.battery.state).toLowerCase()
                }
                BarText {
                    text: batWidget.bar.batPerc + "%"
                    color: batWidget.bar.batColor
                }
            }
            Gauge {
                Layout.fillWidth: true
                implicitHeight: 12
                value: batWidget.bar.batPerc / 100
                fill: batWidget.bar.batColor
            }
            InfoRows {
                rows: [["time left", batPopup.battery.state === UPowerDeviceState.Discharging && batPopup.battery.timeToEmpty ? batWidget.bar.fmtDuration(batPopup.battery.timeToEmpty) : ""], ["until full", batPopup.battery.state === UPowerDeviceState.Charging && batPopup.battery.timeToFull ? batWidget.bar.fmtDuration(batPopup.battery.timeToFull) : ""]]
            }
            HLine {}
            InfoRows {
                rows: [["rate", batPopup.battery.changeRate.toFixed(1) + " W"], ["energy", batPopup.battery.energy.toFixed(1) + " / " + batPopup.battery.energyCapacity.toFixed(1) + " Wh"]]
            }
            HLine {}
            InfoRows {
                // design capacity isn't exposed, but health = capacity / design
                rows: batPopup.bat0 ? [["health", batPopup.bat0.healthPercentage.toFixed(1) + "% of design (" + (batPopup.bat0.energyCapacity * 100 / batPopup.bat0.healthPercentage).toFixed(1) + " Wh)"], ["cycles", cyclesFile.text().trim()], ["model", batPopup.bat0.model]] : []
            }
            HLine {}
            LineGraph {
                lines: [[batWidget.bar.batHist, batWidget.bar.batColor]]
                max: 100
                slots: 480
            }
            BarText {
                text: "last " + batWidget.bar.fmtDuration(480 * Config.bat.interval)
                color: Theme.colMuted
            }
        }
    }
}
