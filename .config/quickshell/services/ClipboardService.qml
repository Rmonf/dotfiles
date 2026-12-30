pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    readonly property string previewDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-clip-previews"

    property var entries: []          // [{ id, preview, searchLower, isImage, thumbUrl }]
    property bool loading: false
    property bool available: true
    property bool watcherRunning: false
    property int previewVersion: 0
    property int _panels: 0           // Open launcher panels; without one, no clipboard text is kept
    property var _lines: []           // Output of the running list
    property bool _refreshQueued: false
    property var _queuedCopy: null   // { command, autoPaste } waiting for the running copy to finish
    property bool _pasteAfterCopy: false
    property real _copyRequestedAt: 0

    signal listUpdated()

    function _parseImageLine(preview: string): var {
        // cliphist binary format: [[ binary data 142 KiB png 1920x1080 ]]
        const m = preview.match(/^\[\[\s*binary data\s+([^\]]+?)\s*\]\]$/i);
        if (!m) return null;
        const inner = m[1].trim();
        const extMatch = inner.match(/\b(png|jpe?g|webp|gif|bmp)\b/i);
        if (!extMatch) return null;
        const ext = extMatch[1].toLowerCase() === "jpeg" ? "jpg" : extMatch[1].toLowerCase();
        const dimMatch = inner.match(/\b(\d+x\d+)\b/);
        const sizeMatch = inner.match(/^([0-9.]+\s*[KMG]?i?B)/i);
        const parts = [];
        if (dimMatch) parts.push(dimMatch[1]);
        if (sizeMatch) parts.push(sizeMatch[1]);
        parts.push(ext.toUpperCase());
        return {
            ext: ext,
            label: "Image · " + parts.join(" · ")
        };
    }

    Process {
        id: listProc
        command: [
            "sh", "-c",
            "if ! command -v cliphist >/dev/null 2>&1; then echo 'AVAIL|0'; exit 0; fi; "
            + "echo 'AVAIL|1'; "
            + "if pgrep -f '[w]l-paste.*cliphist' >/dev/null 2>&1; then echo 'WATCH|1'; else echo 'WATCH|0'; fi; "
            + "cliphist list 2>/dev/null | head -n 100"
        ]
        // Not a StdioCollector: it would keep the whole list until the next run
        stdout: SplitParser {
            onRead: (line) => root._lines.push(line)
        }
        onExited: {
            const lines = root._lines;
            root._lines = [];
            root.loading = false;
            if (root._panels > 0) root._parseList(lines);
            if (root._refreshQueued) {
                root._refreshQueued = false;
                root.refresh();
            }
        }
    }

    function _parseList(lines: var): void {
        const parsed = [];
        const imgJobs = [];

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            if (line === "AVAIL|0") {
                root.available = false;
                continue;
            }
            if (line === "AVAIL|1") {
                root.available = true;
                continue;
            }
            if (line === "WATCH|1") {
                root.watcherRunning = true;
                continue;
            }
            if (line === "WATCH|0") {
                root.watcherRunning = false;
                continue;
            }
            const tabIdx = line.indexOf("\t");
            if (tabIdx <= 0) continue;

            const id = line.slice(0, tabIdx).trim();
            const preview = line.slice(tabIdx + 1);
            if (id.length === 0) continue;

            const imgInfo = root._parseImageLine(preview);
            const isImg = imgInfo !== null;
            // Only the newest 16 images get a preview; later ones keep the generic image icon
            const thumbPath = (isImg && imgJobs.length < 16) ? (root.previewDir + "/" + id + "." + imgInfo.ext) : "";
            if (thumbPath.length > 0) {
                imgJobs.push(id + "\t" + thumbPath);
            }

            parsed.push({
                id: id,
                preview: isImg ? imgInfo.label : preview,
                searchLower: (isImg ? imgInfo.label : preview).toLowerCase(),
                isImage: isImg,
                thumbUrl: thumbPath.length > 0 ? ("file://" + thumbPath) : ""
            });
        }

        root.entries = parsed;
        root.listUpdated();

        if (imgJobs.length > 0 && HostConfig.launcherVisible) {
            root._extractPreviews(imgJobs);
        }
    }

    Process {
        id: previewProc
        onExited: {
            root.previewVersion += 1;
            root.listUpdated();
        }
    }

    function _extractPreviews(jobs: var): void {
        if (previewProc.running) previewProc.running = false;
        const script = "mkdir -p \"$1\" && chmod 700 \"$1\"; shift; "
            + "for spec in \"$@\"; do "
            + "  id=\"${spec%%	*}\"; out=\"${spec#*	}\"; "
            + "  [ -s \"$out\" ] || (printf '%s\\t\\n' \"$id\" | cliphist decode > \"$out\" 2>/dev/null || rm -f \"$out\"); "
            + "done";
        const cmd = ["sh", "-c", script, "--", previewDir];
        for (let i = 0; i < jobs.length; i++) {
            cmd.push(jobs[i]);
        }
        previewProc.command = cmd;
        previewProc.running = true;
    }

    // Copies run one at a time and paste only after their own copy succeeded, never on a fixed delay
    Process {
        id: copyProc
        onExited: (exitCode) => {
            if (root._queuedCopy) {
                const next = root._queuedCopy;
                root._queuedCopy = null;
                root._startCopy(next.command, next.autoPaste);
            } else if (exitCode !== 0) {
                console.warn("ClipboardService: copy failed, clipboard left unchanged");
            } else if (root._pasteAfterCopy) {
                // At least 120 ms after the request, so focus is back on the target window
                pasteDelayTimer.interval = Math.max(1, 120 - (Date.now() - root._copyRequestedAt));
                pasteDelayTimer.restart();
            }
        }
    }

    Timer {
        id: pasteDelayTimer
        repeat: false
        onTriggered: {
            // Launcher reopened during a slow copy: the keystroke would land in its search field
            if (HostConfig.launcherVisible) return;
            Quickshell.execDetached(["wtype", "-M", "ctrl", "v", "-m", "ctrl"]);
        }
    }

    Process {
        id: mutateProc
        onExited: root.refresh()
    }

    Process {
        id: cleanupProc
    }

    Process {
        id: watcherStartProc
        onExited: watcherRecheckTimer.restart()
    }

    Timer {
        id: watcherRecheckTimer
        interval: 350
        repeat: false
        onTriggered: root.refresh()
    }

    function panelOpened(): void {
        _panels += 1;
    }

    function panelClosed(): void {
        _panels -= 1;
        if (_panels > 0) return;
        entries = [];
        clearPreviewCache();
    }

    function refresh(): void {
        if (_panels === 0) return;
        if (listProc.running) {
            _refreshQueued = true;
            return;
        }
        loading = true;
        listProc.running = true;
    }

    // Entries go to cliphist by ID only: process arguments are readable by other programs
    function copyEntry(id: string, autoPaste: bool): void {
        if (!id) return;
        // Decode to a private file first: piping straight into wl-copy would empty the clipboard on failure
        _requestCopy(["sh", "-c",
            "f=$(mktemp \"${XDG_RUNTIME_DIR:-/tmp}/qs-clip-copy.XXXXXX\") || exit 1; trap 'rm -f \"$f\"' EXIT; "
            + "printf '%s\\t\\n' \"$1\" | timeout 10 cliphist decode > \"$f\" && [ -s \"$f\" ] && wl-copy < \"$f\"",
            "--", id], autoPaste);
    }

    function copyText(text: string, autoPaste: bool): void {
        if (!text || text.length === 0) return;
        _requestCopy(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "--", text], autoPaste);
    }

    function _requestCopy(command: var, autoPaste: bool): void {
        pasteDelayTimer.stop();
        _copyRequestedAt = Date.now();
        if (copyProc.running) {
            _queuedCopy = { command: command, autoPaste: autoPaste };
        } else {
            _startCopy(command, autoPaste);
        }
    }

    function _startCopy(command: var, autoPaste: bool): void {
        _pasteAfterCopy = autoPaste;
        copyProc.command = command;
        copyProc.running = true;
    }

    function deleteEntry(id: string): void {
        if (!id) return;
        if (mutateProc.running) mutateProc.running = false;
        mutateProc.command = ["sh", "-c", "printf '%s\\t\\n' \"$1\" | cliphist delete", "--", id];
        mutateProc.running = true;
    }

    function wipeAll(): void {
        if (mutateProc.running) mutateProc.running = false;
        clearPreviewCache();
        mutateProc.command = ["cliphist", "wipe"];
        mutateProc.running = true;
    }

    function clearPreviewCache(): void {
        previewProc.running = false;
        if (cleanupProc.running) return;
        cleanupProc.command = ["rm", "-rf", previewDir];
        cleanupProc.running = true;
    }

    function startWatchers(): void {
        if (watcherStartProc.running) return;
        watcherStartProc.command = [
            "sh", "-c",
            "pgrep -f '[w]l-paste.*--type text.*cliphist' >/dev/null 2>&1 || (nohup wl-paste --type text --watch cliphist -max-items 100 store >/dev/null 2>&1 </dev/null &); "
            + "pgrep -f '[w]l-paste.*--type image.*cliphist' >/dev/null 2>&1 || (nohup wl-paste --type image --watch cliphist -max-items 100 store >/dev/null 2>&1 </dev/null &); "
            + "if command -v wl-clip-persist >/dev/null 2>&1; then "
            + "  pgrep -x wl-clip-persist >/dev/null 2>&1 || (nohup wl-clip-persist --clipboard regular >/dev/null 2>&1 </dev/null &); "
            + "fi"
        ];
        watcherStartProc.running = true;
    }
}
