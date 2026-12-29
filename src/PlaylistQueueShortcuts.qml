import QtQuick

Item {
    id: shortcutsRoot
    visible: false

    property bool shortcutsActive: false
    property bool deleteEnabled: false
    property var appSettings: null

    signal actionTriggered(string action)
    signal seekRequested(int direction)

    Shortcut {
        sequence: shortcutsRoot.appSettings ? shortcutsRoot.appSettings.musicDeleteHotkey : "Delete"
        enabled: shortcutsRoot.shortcutsActive && shortcutsRoot.deleteEnabled
        onActivated: shortcutsRoot.actionTriggered("Delete")
    }
    Shortcut {
        sequence: shortcutsRoot.appSettings ? shortcutsRoot.appSettings.musicPlayPauseHotkey : "Space"
        enabled: shortcutsRoot.shortcutsActive
        onActivated: shortcutsRoot.actionTriggered("PlayPause")
    }
    Shortcut {
        sequence: shortcutsRoot.appSettings ? shortcutsRoot.appSettings.seekForwardHotkey : "Right"
        enabled: shortcutsRoot.shortcutsActive
        onActivated: shortcutsRoot.seekRequested(1)
    }
    Shortcut {
        sequence: shortcutsRoot.appSettings ? shortcutsRoot.appSettings.seekBackwardHotkey : "Left"
        enabled: shortcutsRoot.shortcutsActive
        onActivated: shortcutsRoot.seekRequested(-1)
    }
    Shortcut {
        sequence: shortcutsRoot.appSettings ? shortcutsRoot.appSettings.musicSelectAllHotkey : "Ctrl+A"
        enabled: shortcutsRoot.shortcutsActive
        onActivated: shortcutsRoot.actionTriggered("Ctrl+A")
    }
    Shortcut {
        sequence: shortcutsRoot.appSettings ? shortcutsRoot.appSettings.musicShiftUpHotkey : "Shift+Up"
        enabled: shortcutsRoot.shortcutsActive
        onActivated: shortcutsRoot.actionTriggered("Shift+Up")
    }
    Shortcut {
        sequence: shortcutsRoot.appSettings ? shortcutsRoot.appSettings.musicShiftDownHotkey : "Shift+Down"
        enabled: shortcutsRoot.shortcutsActive
        onActivated: shortcutsRoot.actionTriggered("Shift+Down")
    }
    Shortcut {
        sequence: shortcutsRoot.appSettings ? shortcutsRoot.appSettings.musicUpHotkey : "Up"
        enabled: shortcutsRoot.shortcutsActive
        onActivated: shortcutsRoot.actionTriggered("Up")
    }
    Shortcut {
        sequence: shortcutsRoot.appSettings ? shortcutsRoot.appSettings.musicDownHotkey : "Down"
        enabled: shortcutsRoot.shortcutsActive
        onActivated: shortcutsRoot.actionTriggered("Down")
    }
}
