pragma Singleton
import Quickshell

// Settings, used as Config.<section>.<key> in shell.qml and Gkrellm.qml.
// A misspelled key reads as undefined (= off/none), without an error.
Singleton {
    // Bar items:
    //   enable:   item on/off; off also stops reading its data and hides it in gkrellm
    //   meter:    meter next to the icon (battery, volume and wifi icons already show the level)
    //   pct:      percentage next to the icon while the value is in [min, max]; [0, 100] = always, null = never
    //   levels:   [warning, critical] %, colors icon, percentage and meter; critical below warning = low is bad; null = none
    //   interval: seconds between measurements; graphs keep a fixed number of samples, so this also sets their time span
    // shown only while a local mount is at warning level or above, listed by name; levels null = never shown
    readonly property var disk: ({
            enable: true,
            levels: [80, 95],
            interval: 60
        })
    // tempInterval: seconds between temperature readings
    readonly property var cpu: ({
            enable: true,
            meter: true,
            pct: null,
            levels: null,
            interval: 1,
            tempInterval: 5
        })
    // memory in use (total minus available), shown only at warning level or above, click for details; levels null = never shown
    // interval also sets the popup graph's span (60 samples)
    readonly property var mem: ({
            enable: true,
            levels: [80, 95],
            interval: 5
        })
    // pct also shown while charging, levels only on battery
    // interval: seconds between battery graph samples (480 samples); the level itself updates on change
    readonly property var bat: ({
            enable: true,
            meter: false,
            pct: [0, 25],
            levels: [25, 5],
            interval: 60
        })
    // volume updates on change, no interval
    readonly property var vol: ({
            enable: true,
            meter: true,
            pct: null,
            levels: null
        })
    // ssid: wifi network name; meter, pct and levels: wifi signal, e.g. levels: [30, 10]
    // interval: traffic, route and signal; linkInterval: network name and bitrates
    readonly property var net: ({
            enable: true,
            ssid: false,
            meter: false,
            pct: null,
            levels: null,
            interval: 1,
            linkInterval: 30
        })
    // now playing: Spotify if it runs, else the playing (or any) MPRIS player; hidden without players, click for controls
    // maxWidth: pixels of "Artist – Title" in the bar before it is cut off
    readonly property var media: ({
            enable: true,
            maxWidth: 400
        })
    readonly property var clock: ({
            enable: true
        })
    // top bar item (the panel one is gkrellm.weather), click for the forecast; lat/lon: location (Stockholm), interval: seconds between fetches from open-meteo.com
    readonly property var weather: ({
            enable: true,
            lat: 59.33,
            lon: 18.07,
            interval: 900
        })
    // Claude subscription usage (5h session limit), click for all limits; uses Claude Code's login in ~/.claude/.credentials.json
    // the token is only renewed by Claude Code, so after ~8h without using it the numbers go stale
    readonly property var claude: ({
            enable: true,
            meter: true,
            pct: [50, 100],
            levels: [75, 90],
            interval: 300
        })

    // notification popups under the bar, on the side away from gkrellm
    //   enable:  off = no notification daemon here, dunst takes over (started by D-Bus on the next notification)
    //   timeout: seconds, when the sender doesn't set one; critical ones stay until clicked
    readonly property var notify: ({
            enable: true,
            timeout: 10
        })

    // GKrellM-style panel at the screen edge
    //   side:       "right" or "left"
    //   fullHeight: from the screen top, the bar ends at the panel
    //   coreCharts: false = a grid of thin meters
    //   cpuText:    text on the cpu and core charts
    //   clock/date/weather: show them under the host name (weather settings: see weather above)
    //   interval:   seconds between its own readings (load, memory, disk i/o)
    readonly property var gkrellm: ({
            side: "left",
            fullHeight: false,
            width: 100,
            coreCharts: true,
            cpuText: false,
            clock: false,
            date: false,
            weather: false,
            chartHeight: 64,
            meterHeight: 6,
            interval: 2
        })
}
