import QtQuick
import Quickshell.Io

// Keeps a save from replacing a state file whose content was never loaded. Malformed content is first
// copied to "<file>.bad" (then .bad2, .bad3...; existing copies are never touched), and a file that
// cannot be read at all is left alone.
Process {
    id: guard
    required property string path
    property string fileState: "loading"   // "loading" | "ok" | "bad" | "unreadable"
    property bool _saveWaiting: false
    property bool _badAgain: false
    signal saveAllowed()

    function settle(next: string): void {
        fileState = next;
        if (next === "bad") {
            _badAgain = running;
            console.warn("HostConfig: " + path + " is malformed; it will be copied to .bad before the next save");
        } else if (next === "unreadable") {
            console.warn("HostConfig: " + path + " cannot be read; changes will not be saved until it can");
            return;
        }
        if (_saveWaiting) {
            _saveWaiting = false;
            saveAllowed();
        }
    }

    // False means "not now": saveAllowed() follows once the file is safe to replace
    function canSave(): bool {
        if (fileState === "ok") return true;
        _saveWaiting = true;
        if (fileState === "bad") running = true;
        return false;
    }

    command: [
        "sh", "-c",
        "f=$1; [ -s \"$f\" ] || exit 0; b=$f.bad; n=1; "
        + "while [ -e \"$b\" ] || [ -L \"$b\" ]; do cmp -s \"$f\" \"$b\" && exit 0; n=$((n+1)); b=$f.bad$n; done; "
        + "cp -p \"$f\" \"$b.tmp\" && sync \"$b.tmp\" && mv -nT \"$b.tmp\" \"$b\" && cmp -s \"$f\" \"$b\" && exit 0; "
        + "rm -f \"$b.tmp\"; exit 1",
        "--", path
    ]
    onExited: (code) => {
        if (fileState !== "bad") return;
        if (_badAgain) {
            _badAgain = false;
            running = true;
        } else if (code === 0) {
            settle("ok");
        } else {
            console.warn("HostConfig: could not back up " + path + "; not saving over it");
        }
    }
}
