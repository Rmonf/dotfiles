pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    readonly property var transitions: [
        { id: "grow",   label: "Grow" },
        { id: "fade",   label: "Fade" },
        { id: "wipe",   label: "Wipe" },
        { id: "wave",   label: "Wave" },
        { id: "outer",  label: "Outer" },
        { id: "any",    label: "Any" },
        { id: "random", label: "Random" },
        { id: "none",   label: "None" }
    ]

    property var wallpapers: []         // [{ path, name, fileUrl }]
    property bool scanning: false
    property bool awwwRunning: false
    property string awwwCurrentPath: ""
    property int monitorFps: 60
    property bool _autoSyncedBlank: false
    property string _scanKey: ""        // Path, date and size of every file in `wallpapers`

    readonly property string currentPath: awwwCurrentPath.length > 0 ? awwwCurrentPath : Theme.wallpaper
    readonly property bool busy: ThemeService.busy

    function _fileName(fullPath: string): string {
        if (!fullPath) return "";
        const slash = fullPath.lastIndexOf("/");
        const base = slash >= 0 ? fullPath.slice(slash + 1) : fullPath;
        const dot = base.lastIndexOf(".");
        return dot > 0 ? base.slice(0, dot) : base;
    }

    // encodeURI would leave "#" and "?" as they are, which cuts the path short
    function fileUrl(path: string): string {
        return "file://" + path.split("/").map(encodeURIComponent).join("/");
    }

    // One-shot monitor refresh rate detection (portable across 165 Hz desktop & 60 Hz laptops)
    Process {
        id: fpsProc
        command: [
            "sh", "-c",
            "hyprctl monitors -j 2>/dev/null | sed -n 's/.*\"refreshRate\"[[:space:]]*:[[:space:]]*\\([0-9.]*\\).*/\\1/p' | awk 'BEGIN{m=0} {v=int($1+0.5); if(v>m) m=v} END{if(m>=30 && m<=240) print m; else print 60}'"
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const v = parseInt(text.trim(), 10);
                if (!isNaN(v) && v >= 30 && v <= 240) {
                    root.monitorFps = v;
                }
            }
        }
    }

    Process {
        id: scanProc
        command: [
            "sh", "-c",
            "if q=$(awww query 2>/dev/null); then "
            + "  echo 'AWWW|1'; "
            + "  img=$(printf '%s\\n' \"$q\" | sed -n 's/.*currently displaying: image: //p' | head -n1); "
            + "  printf 'AWWW_IMG|%s\\n' \"$img\"; "
            + "else "
            + "  echo 'AWWW|0'; "
            + "fi; "
            + "find -L \"$1\" -maxdepth 2 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) -printf '%T@:%s|%p\\n' 2>/dev/null | sort -t '|' -k 2",
            "--", Constants.wallpaperDir
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                const found = [];
                const files = [];
                let sawAwww = false;
                let awwwImg = "";
                for (let i = 0; i < lines.length; i++) {
                    const l = lines[i].trim();
                    if (l.length === 0) continue;
                    if (l === "AWWW|1") {
                        sawAwww = true;
                        continue;
                    }
                    if (l === "AWWW|0") {
                        sawAwww = false;
                        continue;
                    }
                    if (l.startsWith("AWWW_IMG|")) {
                        awwwImg = l.slice(9).trim();
                        continue;
                    }
                    const cut = l.indexOf("|");
                    const path = l.slice(cut + 1);
                    files.push(l);
                    found.push({
                        path: path,
                        name: root._fileName(path),
                        fileUrl: root.fileUrl(path) + "#" + l.slice(0, cut)    // New URL, or Image would keep showing a replaced file
                    });
                }
                root.awwwRunning = sawAwww;
                if (awwwImg.length > 0) {
                    root.awwwCurrentPath = awwwImg;
                    if (HostConfig.activeWallpaper.length === 0) {
                        HostConfig.syncActiveWallpaper(awwwImg);
                    }
                }
                // A new array rebuilds every tile, so only assign it when some file changed
                const key = files.join("\n");
                if (key !== root._scanKey) {
                    root._scanKey = key;
                    root.wallpapers = found;
                }
                root.scanning = false;

                // If awww-daemon just started blank (color: 000000), populate it with Theme.wallpaper once
                if (sawAwww && awwwImg.length === 0 && !root._autoSyncedBlank) {
                    const fallback = Theme.wallpaper.length > 0
                        ? Theme.wallpaper
                        : (found.length > 0 ? found[0].path : "");
                    if (fallback.length > 0) {
                        root._autoSyncedBlank = true;
                        root.awwwCurrentPath = fallback;
                        ThemeService.applyAwwwOnly(fallback, "fade", 0.6);
                    }
                }
            }
        }
        onExited: root.scanning = false
    }

    Process {
        id: startDaemonProc
        command: ["sh", "-c", "awww query >/dev/null 2>&1 || (nohup awww-daemon >/dev/null 2>&1 </dev/null &)"]
        onExited: daemonCheckTimer.restart()
    }

    Timer {
        id: daemonCheckTimer
        interval: 450
        repeat: false
        onTriggered: root.refresh()
    }

    function startDaemon(): void {
        if (!startDaemonProc.running) {
            startDaemonProc.running = true;
        }
    }

    function refresh(): void {
        if (scanProc.running) return;
        scanning = true;
        scanProc.running = true;
    }

    function apply(path: string): void {
        if (!path || path.length === 0) return;
        awwwCurrentPath = path;
        ThemeService.applyWallpaper(path);
    }

    function cycle(step: int): void {
        if (wallpapers.length === 0) return;
        let idx = -1;
        for (let i = 0; i < wallpapers.length; i++) {
            if (wallpapers[i].path === currentPath) {
                idx = i;
                break;
            }
        }
        const dir = (step < 0) ? -1 : 1;
        const nextIdx = (idx < 0) ? 0 : ((idx + dir + wallpapers.length) % wallpapers.length);
        apply(wallpapers[nextIdx].path);
    }

    function shuffle(): void {
        if (wallpapers.length === 0) return;
        if (wallpapers.length === 1) {
            apply(wallpapers[0].path);
            return;
        }
        const others = wallpapers.filter(w => w.path !== currentPath);
        const pick = others[Math.floor(Math.random() * others.length)];
        apply(pick.path);
    }

    Component.onCompleted: refresh()
}
