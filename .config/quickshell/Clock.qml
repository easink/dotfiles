import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// clock bar item, click for calendar and uptime; settings in Config.clock
BarText {
    id: clockText
    required property var bar // for calLocale, isoWeek, fmtDuration
    text: Qt.formatDateTime(clock.date, "dd-MM-yyyy HH:mm:ss")

    TapHandler {
        onTapped: calPopup.visible = !calPopup.visible
    }

    SystemClock {
        id: clock
        enabled: Config.clock.enable
        precision: SystemClock.Seconds
    }

    FileView {
        id: uptimeFile
        path: "/proc/uptime"
    }

    PopupFrame {
        id: calPopup
        property int month
        property int year

        function shift(n) {
            const d = new Date(year, month + n, 1);
            month = d.getMonth();
            year = d.getFullYear();
        }
        function reset() {
            month = clock.date.getMonth();
            year = clock.date.getFullYear();
        }

        anchor.item: clockText
        implicitWidth: calCol.implicitWidth + 24
        implicitHeight: calCol.implicitHeight + 24
        onVisibleChanged: if (visible) {
            reset();
            uptimeFile.reload();
        }

        ColumnLayout {
            id: calCol
            x: 11
            y: 11
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                BarText {
                    text: "‹"
                    TapHandler {
                        onTapped: calPopup.shift(-1)
                    }
                }
                BarText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: clockText.bar.calLocale.standaloneMonthName(calPopup.month) + " " + calPopup.year + " · v." + clockText.bar.isoWeek(clock.date)
                    TapHandler {
                        onTapped: calPopup.reset()
                    }
                }
                BarText {
                    text: "›"
                    TapHandler {
                        onTapped: calPopup.shift(1)
                    }
                }
            }

            GridLayout {
                columns: 2
                columnSpacing: 8
                rowSpacing: 0

                Item {}
                DayOfWeekRow {
                    locale: clockText.bar.calLocale
                    padding: 0
                    spacing: 0
                    delegate: BarText {
                        required property string shortName
                        width: 44
                        horizontalAlignment: Text.AlignHCenter
                        text: shortName.slice(0, 2)
                        color: Theme.colMuted
                    }
                }

                WeekNumberColumn {
                    month: calPopup.month
                    year: calPopup.year
                    locale: clockText.bar.calLocale
                    padding: 0
                    spacing: 0
                    delegate: BarText {
                        required property int weekNumber
                        height: 32
                        verticalAlignment: Text.AlignVCenter
                        text: weekNumber
                        color: Theme.colMuted
                    }
                }
                MonthGrid {
                    month: calPopup.month
                    year: calPopup.year
                    locale: clockText.bar.calLocale
                    padding: 0
                    spacing: 0
                    delegate: Rectangle {
                        required property var model
                        implicitWidth: 44
                        implicitHeight: 32
                        color: model.today ? Theme.colFocusBg : "transparent"
                        BarText {
                            anchors.centerIn: parent
                            text: model.day
                            color: model.today ? Theme.colFocusFg : model.month === calPopup.month ? Theme.colFg : Theme.colMuted
                        }
                    }
                    WheelHandler {
                        onWheel: e => calPopup.shift(e.angleDelta.y > 0 ? -1 : 1)
                    }
                }
            }

            HLine {}
            InfoRows {
                rows: [["uptime", clockText.bar.fmtDuration(parseFloat(uptimeFile.text()))]]
            }
        }
    }
}
