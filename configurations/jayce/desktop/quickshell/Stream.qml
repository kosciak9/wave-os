pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Mirrors `wave stream`. The units are rarely used, so a slow poll follows
// them instead of a bus subscription; a command refreshes the state at once.
Scope {
    id: root

    readonly property var modes: [
        { id: "1080p", name: "Docked", detail: "1920x1080" },
        { id: "720p", name: "Handheld", detail: "1280x720" }
    ]

    property bool known: false
    property string unitState: ""
    // The running mode, or the one a click on the tile starts when it is off.
    property string mode: "1080p"
    property bool commandPending: false
    property string commandError: ""
    readonly property bool active: unitState === "active"
    readonly property bool pending: commandPending || unitState === "activating" || unitState === "deactivating"
    readonly property string error: commandError || (unitState === "failed" ? "Stream host failed. Click to retry." : "")

    function toggle(): void {
        run(active ? ["off"] : ["on", mode])
    }

    function select(id: string): void {
        run(["on", id])
    }

    function run(args: var): void {
        if (!known || commandPending)
            return
        commandError = ""
        commandPending = true
        command.command = ["wave", "stream"].concat(args)
        command.running = true
    }

    function refresh(): void {
        if (!query.running)
            query.running = true
    }

    Process {
        id: query
        command: ["wave", "stream", "status"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const status = JSON.parse(text)
                    root.unitState = status.state
                    if (status.mode !== null)
                        root.mode = status.mode
                    root.known = true
                } catch (error) {
                    root.known = false
                }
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
