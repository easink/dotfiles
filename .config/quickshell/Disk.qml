import QtQuick
import QtQuick.Layouts

// local mounts at warning level or above, by name; settings in Config.disk
RowLayout {
    id: diskWidget
    required property var bar // disk data and helpers
    // [[mount point, % used, severity]]
    readonly property var warn: bar.mounts.map(m => [m[0], m[1], bar.severity(m[1], Config.disk.levels)]).filter(m => m[2] > 0)
    spacing: 8

    BarIcon {
        name: "drive-harddisk-symbolic"
        color: diskWidget.bar.sevColor(Math.max(0, ...diskWidget.warn.map(m => m[2])), Theme.colFg)
    }
    Repeater {
        model: diskWidget.warn
        BarText {
            required property var modelData
            text: modelData[0] + " " + modelData[1] + "%"
            color: diskWidget.bar.sevColor(modelData[2], Theme.colFg)
        }
    }
}
