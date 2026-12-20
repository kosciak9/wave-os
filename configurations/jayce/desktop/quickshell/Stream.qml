pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Mirrors wave-stream.service. The unit is rarely used, so a slow poll follows
// it instead of a bus subscription; a toggle refreshes the state at once.
Scope {
    id: root

    property bool known: false
    property string unitState: ""
    property bool commandPending: false
    property string commandError: ""
    readonly property bool active: unitState === "active"
    readonly property bool pending: commandPending || unitState === "activating" || unitState === "deactivating"
    readonly property string error: commandError || (unitState === "failed" ? "Stream host failed. Click to retry." : "")

    function toggle(): void {
        if (!known || pending)
            return
        commandError = ""
        commandPending = true
        command.command = ["systemctl", "--user", active ? "stop" : "start", "wave-stream.service"]
        command.running = true
    }

    function refresh(): void {
        if (!query.running)
            query.running = true
    }

    Process {
        id: query
        command: ["systemctl", "--user", "show", "wave-stream.service", "--property=ActiveState", "--value"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.unitState = text.trim()
                root.known = root.unitState.length > 0
            }
        }
    }

    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: root.refresh()
    }

    Process {
        id: command
        stdout: StdioCollector {}
        stderr: StdioCollector { id: commandOutput }

        onExited: function(exitCode, exitStatus) {
            root.commandPending = false
            if (exitStatus !== 0 || exitCode !== 0)
                root.commandError = commandOutput.text.trim() || "Could not switch the stream host. Click to retry."
            root.refresh()
        }
    }
}
