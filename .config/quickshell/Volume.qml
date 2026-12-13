import Quickshell.Services.Pipewire
import QtQuick
import QtQuick.Layouts

// default sink volume bar item, scroll to change, click to mute; settings in Config.vol
RowLayout {
    id: volWidget
    required property var bar // for severity, sevColor, inRange, volIcon
    readonly property var sink: Pipewire.defaultAudioSink?.audio ?? null
    readonly property int pct: Math.round((sink?.volume ?? 0) * 100)
    readonly property int sev: bar.severity(pct, Config.vol.levels)
    spacing: 8

    PwObjectTracker {
        objects: Config.vol.enable ? [Pipewire.defaultAudioSink] : []
    }

    BarIcon {
        name: volWidget.bar.volIcon(volWidget.sink?.volume ?? 0, volWidget.sink?.muted ?? false)
        color: volWidget.sink?.muted ? Theme.colWarn : volWidget.bar.sevColor(volWidget.sev, Theme.colFg)
    }
    BarText {
        visible: volWidget.bar.inRange(volWidget.pct, Config.vol.pct)
        text: volWidget.pct + "%"
        color: volWidget.sink?.muted ? Theme.colWarn : volWidget.bar.sevColor(volWidget.sev, Theme.colFg)
    }
    Gauge {
        visible: Config.vol.meter
        value: volWidget.sink?.volume ?? 0
        fill: volWidget.sink?.muted ? Theme.colFg : volWidget.bar.sevColor(volWidget.sev, Theme.colFocusFg)
    }
    TapHandler {
        onTapped: if (volWidget.sink)
            volWidget.sink.muted = !volWidget.sink.muted
    }
    WheelHandler {
        onWheel: wheel => {
            if (volWidget.sink)
                volWidget.sink.volume = Math.max(0, Math.min(1, volWidget.sink.volume + (wheel.angleDelta.y > 0 ? 0.05 : -0.05)));
        }
    }
}
