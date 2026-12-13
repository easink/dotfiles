pragma Singleton
import Quickshell
import QtQuick

// Tango, same as xmonad.hs / dmenu; used as Theme.<color> in all files
Singleton {
    readonly property color colBg: "#2e3436"
    readonly property color colFg: "#babdb6"
    readonly property color colFocusBg: "#414141"
    readonly property color colFocusFg: "#73d216"
    readonly property color colUrgent: "#f57900"
    readonly property color colMuted: "#555753"
    readonly property color colWarn: "#ff9800"
    readonly property color colCrit: "#ff4747"
    readonly property color colSep: "#86AA3F"
}
