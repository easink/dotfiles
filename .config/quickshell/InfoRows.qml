import QtQuick
import QtQuick.Layouts

ColumnLayout {
    property var rows // [[label, value]], rows with an empty value are hidden
    spacing: 0
    Repeater {
        model: parent.rows.filter(r => r[1])
        RowLayout {
            required property var modelData
            spacing: 16
            BarText {
                Layout.preferredWidth: 150
                text: modelData[0]
                color: Theme.colMuted
            }
            BarText {
                text: modelData[1]
            }
        }
    }
}
