import Quickshell
import QtQuick
import QtQuick.Layouts

// weather bar item, click for the forecast; data is fetched by the bar (gkrellm shares it); settings in Config.weather
RowLayout {
    id: wxWidget
    required property var bar // for wx, wxKind, calLocale
    spacing: 8

    // anchored to whichever weather item was clicked; another item moves it there
    function toggle(item, edges) {
        const show = !wxPopup.visible || wxPopup.anchor.item !== item;
        wxPopup.visible = false;
        wxPopup.anchor.item = item;
        wxPopup.anchor.edges = edges;
        wxPopup.anchor.gravity = edges;
        wxPopup.visible = show;
    }

    BarIcon {
        name: wxWidget.bar.wx ? wxWidget.bar.wxKind(wxWidget.bar.wx.current.weather_code, !wxWidget.bar.wx.current.is_day)[1] : "weather-overcast-symbolic"
        color: wxWidget.bar.wx ? Theme.colFg : Theme.colMuted
    }
    BarText {
        text: wxWidget.bar.wx ? Math.round(wxWidget.bar.wx.current.temperature_2m) + "°C" : "--"
    }
    TapHandler {
        onTapped: wxWidget.toggle(wxWidget, Edges.Bottom)
    }

    // monospace font, so padStart aligns the columns
    PopupFrame {
        id: wxPopup
        readonly property var wx: wxWidget.bar.wx
        readonly property var c: wx?.current
        anchor.item: wxWidget
        implicitWidth: wxCol.implicitWidth + 24
        implicitHeight: wxCol.implicitHeight + 24

        ColumnLayout {
            id: wxCol
            x: 11
            y: 11
            spacing: 0

            RowLayout {
                readonly property var k: wxPopup.c ? wxWidget.bar.wxKind(wxPopup.c.weather_code, !wxPopup.c.is_day) : null
                BarText {
                    text: wxPopup.c ? Math.round(wxPopup.c.temperature_2m) + "°C " : "no data"
                    color: Theme.colFocusFg
                }
                BarIcon {
                    visible: !!parent.k
                    name: parent.k?.[1] ?? ""
                    color: Theme.colFocusFg
                }
                BarText {
                    text: parent.k?.[0] ?? ""
                    color: Theme.colFocusFg
                }
            }
            BarText {
                visible: !!wxPopup.c
                text: wxPopup.c ? "feels " + Math.round(wxPopup.c.apparent_temperature) + "°C · wind " + Math.round(wxPopup.c.wind_speed_10m) + " m/s · hum " + wxPopup.c.relative_humidity_2m + "%" : ""
            }
            HLine {
                Layout.topMargin: 8
                Layout.bottomMargin: 8
            }
            Repeater {
                model: wxPopup.wx?.hourly.time ?? []
                RowLayout {
                    required property string modelData
                    required property int index
                    readonly property var k: wxWidget.bar.wxKind(wxPopup.wx.hourly.weather_code[index], !wxPopup.wx.hourly.is_day?.[index])
                    BarText {
                        text: modelData.slice(11, 13) + "  " + String(Math.round(wxPopup.wx.hourly.temperature_2m[index])).padStart(3) + "° "
                    }
                    BarIcon {
                        name: parent.k[1]
                    }
                    BarText {
                        text: parent.k[0]
                    }
                }
            }
            HLine {
                Layout.topMargin: 8
                Layout.bottomMargin: 8
            }
            Repeater {
                model: wxPopup.wx?.daily.time ?? []
                RowLayout {
                    required property string modelData
                    required property int index
                    readonly property var k: wxWidget.bar.wxKind(wxPopup.wx.daily.weather_code[index])
                    BarText {
                        text: wxWidget.bar.calLocale.dayName(new Date(modelData + "T12:00").getDay(), Locale.ShortFormat) + "  " + (Math.round(wxPopup.wx.daily.temperature_2m_min[index]) + "/" + Math.round(wxPopup.wx.daily.temperature_2m_max[index])).padStart(6) + "° "
                    }
                    BarIcon {
                        name: parent.k[1]
                    }
                    BarText {
                        text: parent.k[0]
                    }
                }
            }
        }
    }
}
