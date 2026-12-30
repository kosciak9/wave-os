pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    id: root

    NotificationService {
        id: notifications
        // Toasts lie above fullscreen windows, so the Moonlight client would see them.
        silenced: stream.active
    }

    BatteryService {
        id: battery
        notificationService: notifications
    }

    Tailscale {
        id: tailscale
    }

    WaveUpdate {
        id: waveUpdate
    }

    readonly property bool opencodeFocused: {
        const window = ToplevelManager.activeToplevel
        return window !== null && String(window.appId).toLowerCase() === "me.alergeek.avcode"
    }

    onOpencodeFocusedChanged: {
        if (!opencodeFocused) return
        // The desktop app does not withdraw its notifications when you open the session. They carry the
        // desktop entry me.alergeek.avcode; without it appKey falls back to the app name AVCode.
        notifications.clearApp("me.alergeek.avcode")
        notifications.clearApp("avcode")
    }

    readonly property bool slackFocused: {
        const window = ToplevelManager.activeToplevel
        const appId = window ? String(window.appId).toLowerCase() : ""
        return appId === "slack" || appId === "com.slack.slack"
    }

    onSlackFocusedChanged: {
        if (!slackFocused) return
        // Slack does not reliably withdraw notifications after messages are read.
        notifications.clearApp("slack")
        notifications.clearApp("com.slack.slack")
    }

    Caffeinate {
        id: caffeinate
    }

    LidOverride {
        id: lidOverride
    }

    Stream {
        id: stream
    }

    WatchService {
        id: watch
    }

    Weather {
        id: weather
    }

    readonly property var primaryScreen: {
        const screens = Quickshell.screens
        let first = null
        let builtIn = null

        for (let index = 0; index < screens.length; index++) {
            const candidate = screens[index]
            const name = candidate.name || ""
            if (first === null)
                first = candidate
            if (name.startsWith("eDP") || name.startsWith("LVDS")) {
                builtIn = candidate
                break
            }
        }

        return builtIn || first
    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            Bar {
                primary: modelData === root.primaryScreen
                notificationService: notifications
                batteryService: battery
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Component {
            HotCorner {}
        }
    }

    Blackout {}

    Keybinds {
        fallbackScreen: root.primaryScreen
    }

    NotificationToasts {
        targetScreen: root.primaryScreen
        service: notifications
    }

    ControlCenter {
        targetScreen: Quickshell.screens.indexOf(notifications.centerScreen) >= 0 ? notifications.centerScreen : root.primaryScreen
        service: notifications
        caffeinateService: caffeinate
        lidOverrideService: lidOverride
        streamService: stream
        watchService: watch
        weatherService: weather
        batteryService: battery
        tailscaleService: tailscale
        updateService: waveUpdate
    }

    Osd {
        targetScreen: root.primaryScreen
    }
}
