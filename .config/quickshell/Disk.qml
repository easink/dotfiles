import QtQuick
import QtQuick.Layouts

// root filesystem usage bar item; settings in Config.disk
RowLayout {
    id: diskWidget
    required property var bar // disk data and helpers
    readonly property int pct: Math.round(bar.disk * 100)
    readonly property int sev: bar.severity(pct, Config.disk.levels)
    spacing: 8

    BarIcon {
        name: "drive-harddisk-symbolic"
        color: diskWidget.bar.sevColor(diskWidget.sev, Theme.colFg)
    }
    BarText {
        visible: diskWidget.bar.inRange(diskWidget.pct, Config.disk.pct)
        text: diskWidget.pct + "%"
        color: diskWidget.bar.sevColor(diskWidget.sev, Theme.colFg)
    }
    Gauge {
        visible: Config.disk.meter
        value: diskWidget.bar.disk
        fill: diskWidget.bar.sevColor(diskWidget.sev, Theme.colFocusFg)
    }
}
