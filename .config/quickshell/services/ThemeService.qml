pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    readonly property var schemes: [
        { id: "scheme-fruit-salad", label: "Fruit Salad" },
        { id: "scheme-tonal-spot",  label: "Tonal Spot" },
        { id: "scheme-vibrant",     label: "Vibrant" },
        { id: "scheme-expressive",  label: "Expressive" },
        { id: "scheme-rainbow",     label: "Rainbow" },
        { id: "scheme-fidelity",    label: "Fidelity" },
        { id: "scheme-content",     label: "Content" },
        { id: "scheme-neutral",     label: "Neutral" },
        { id: "scheme-monochrome",  label: "Monochrome" },
        { id: "scheme-smart",       label: "Smart" }
    ]

    property var sourceColors: []
    property bool busy: false
    property string _lastSourceWallpaper: ""
    property string _sourceColorsRequestPath: ""
    property string _sourceColorsForPath: ""
    property bool _applyQueued: false       // applyProc is being replaced by a newer run
    property string _wantedWallpaper: ""    // Last wallpaper requested here; Theme.wallpaper lags behind until matugen ends

    readonly property string activeSchemeLabel: {
        for (let i = 0; i < schemes.length; i++) {
            if (schemes[i].id === HostConfig.matugenScheme) return schemes[i].label;
        }
        return HostConfig.matugenScheme;
    }

    function _normalizeScheme(name: string): string {
        const raw = (name || "").toLowerCase().trim();
        for (let i = 0; i < schemes.length; i++) {
            if (schemes[i].id === raw
                || schemes[i].id === ("scheme-" + raw)
                || schemes[i].label.toLowerCase() === raw) {
                return schemes[i].id;
            }
        }
        return "";
    }

    function refreshSourceColors(wpPath: string): void {
        const target = (wpPath && wpPath.length > 0) ? wpPath : Theme.wallpaper;
        if (!target || target.length === 0 || target === _lastSourceWallpaper) return;
        _lastSourceWallpaper = target;
        _sourceColorsRequestPath = target;
        if (sourceColorsProc.running) sourceColorsProc.running = false;
        sourceColorsProc.command = ["matugen", "image", "--show-source-colors", "--dry-run", target];
        sourceColorsProc.running = true;
    }

    function _clampedSourceIndex(targetPath: string): int {
        const maxIdx = (sourceColors.length > 0 && _sourceColorsForPath === targetPath)
            ? (sourceColors.length - 1)
            : 3;    // matugen offers 4 colors at most
        return Math.max(0, Math.min(maxIdx, HostConfig.matugenSourceIndex));
    }

    function _runPending(): void {
        const target = _wantedWallpaper.length > 0 ? _wantedWallpaper : Theme.wallpaper;
        if (!target || target.length === 0) return;

        const scheme = HostConfig.matugenScheme || "scheme-fruit-salad";
        const idx = String(_clampedSourceIndex(target));
        const contrast = Number(HostConfig.matugenContrast || 0).toFixed(2);
        const matugenMode = (HostConfig.syncSystemTheme && Theme.isLight) ? "light" : "dark";
        const isMono = (scheme === "scheme-monochrome") ? "true" : "false";

        if (applyProc.running) {
            _applyQueued = true;
            applyProc.running = false;
        }
        busy = true;

        applyProc.command = [
            "sh", "-c",
            "mkdir -p \"$HOME/.local/state/quickshell\" && printf '{\"is_monochrome\": %s}\\n' \"$1\" > \"$HOME/.local/state/quickshell/matugen-meta.json\" && shift && exec matugen image \"$@\"",
            "--", isMono,
            "-t", scheme,
            "-m", matugenMode,
            "--source-color-index", idx,
            "--contrast", contrast,
            target
        ];
        applyProc.running = true;
    }

    function _launchAwww(path: string, transitionType: string, durationSec: real): void {
        if (!path || path.length === 0) return;
        const t = transitionType || HostConfig.wallpaperTransition || "grow";
        const dur = Number(durationSec > 0 ? durationSec : (HostConfig.wallpaperTransitionDuration || 1.2)).toFixed(2);
        const fps = String(WallpaperService.monitorFps || 60);
        const resize = HostConfig.wallpaperResize || "crop";

        if (awwwProc.running) {
            awwwProc.running = false;
        }

        awwwProc.command = [
            "sh", "-c",
            "awww query >/dev/null 2>&1 || exit 0; "
            + "t=\"$2\"; dur=\"$3\"; fps=\"$4\"; rsz=\"$5\"; "
            + "if [ \"$t\" = \"none\" ]; then "
            + "  exec awww img --resize \"$rsz\" --transition-type none \"$1\"; "
            + "elif [ \"$t\" = \"grow\" ] || [ \"$t\" = \"outer\" ] || [ \"$t\" = \"random\" ]; then "
            + "  pos=$(hyprctl cursorpos 2>/dev/null | tr -d ' '); "
            + "  case \"$pos\" in [0-9]*,[0-9]*) ;; *) pos=\"center\" ;; esac; "
            + "  exec awww img --resize \"$rsz\" --transition-type \"$t\" --transition-duration \"$dur\" --transition-fps \"$fps\" --transition-pos \"$pos\" --invert-y \"$1\"; "
            + "else "
            + "  exec awww img --resize \"$rsz\" --transition-type \"$t\" --transition-duration \"$dur\" --transition-fps \"$fps\" \"$1\"; "
            + "fi",
            "--", path, t, dur, fps, resize
        ];
        awwwProc.running = true;
    }

    function applyAwwwOnly(path: string, transitionType: string, durationSec: real): void {
        _launchAwww(path, transitionType, durationSec);
    }

    // Debounces rapid contrast drags or clicks so matugen runs cleanly once
    Timer {
        id: applyDebounce
        interval: 90
        repeat: false
        onTriggered: root._runPending()
    }

    function regenerate(): void {
        applyDebounce.restart();
    }

    function applyWallpaper(path: string): void {
        if (!path || path.length === 0) return;
        _launchAwww(path, HostConfig.wallpaperTransition, HostConfig.wallpaperTransitionDuration);
        _wantedWallpaper = path;
        _lastSourceWallpaper = "";
        refreshSourceColors(path);
        HostConfig.restoreWallpaperMemory(path);
        applyDebounce.stop();
        _runPending();
    }

    function setScheme(name: string): string {
        const norm = _normalizeScheme(name);
        if (norm.length === 0) return "unknown:" + name;
        HostConfig.matugenScheme = norm;
        regenerate();
        return HostConfig.matugenScheme;
    }

    function cycleScheme(step: int): string {
        const dir = (step < 0) ? -1 : 1;
        let idx = 0;
        for (let i = 0; i < schemes.length; i++) {
            if (schemes[i].id === HostConfig.matugenScheme) {
                idx = i;
                break;
            }
        }
        const nextIdx = (idx + dir + schemes.length) % schemes.length;
        HostConfig.matugenScheme = schemes[nextIdx].id;
        regenerate();
        return HostConfig.matugenScheme;
    }

    function setSourceIndex(index: int): int {
        const maxIdx = sourceColors.length > 0 ? (sourceColors.length - 1) : 3;
        const clamped = Math.max(0, Math.min(maxIdx, Math.round(Number(index))));
        if (!isNaN(clamped)) {
            HostConfig.matugenSourceIndex = clamped;
            regenerate();
        }
        return HostConfig.matugenSourceIndex;
    }

    function setContrast(val: real): real {
        const clamped = Math.max(-1.0, Math.min(1.0, Number(val)));
        if (!isNaN(clamped)) {
            HostConfig.matugenContrast = Number(clamped.toFixed(2));
            regenerate();
        }
        return HostConfig.matugenContrast;
    }

    Process {
        id: sourceColorsProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                    .map(l => l.trim())
                    .filter(l => /^#[0-9a-fA-F]{6}$/.test(l));
                if (lines.length > 0) {
                    root._sourceColorsForPath = root._sourceColorsRequestPath;
                    root.sourceColors = lines;
                    if (HostConfig.matugenSourceIndex >= lines.length) {
                        HostConfig.matugenSourceIndex = 0;
                    }
                }
            }
        }
    }

    Process {
        id: awwwProc
    }

    Process {
        id: applyProc
        // A replaced run is still followed by the new one, so only the last run counts as finished
        onExited: (code) => {
            if (root._applyQueued) {
                root._applyQueued = false;
                return;
            }
            root.busy = false;
            if (code !== 0) console.warn("ThemeService: matugen failed with exit code " + code);
            Theme.reload();
        }
    }

    // System-wide dark/light sync (GTK3/4 + gsettings + matugen -m light|dark)
    // Gated by HostConfig.syncSystemTheme (default false until Phase 6 cutover so Noctalia won't fight it)
    Process {
        id: systemThemeProc
    }

    function syncSystemAppearance(): void {
        if (!HostConfig.syncSystemTheme) return;
        const light = Theme.isLight;
        const scheme = light ? "prefer-light" : "prefer-dark";
        const gtkTheme = light ? "adw-gtk3" : "adw-gtk3-dark";
        const preferDarkInt = light ? "0" : "1";

        if (systemThemeProc.running) systemThemeProc.running = false;
        systemThemeProc.command = [
            "sh", "-c",
            "command -v gsettings >/dev/null 2>&1 && { "
            + "gsettings set org.gnome.desktop.interface color-scheme \"$1\" 2>/dev/null; "
            + "gsettings set org.gnome.desktop.interface gtk-theme \"$2\" 2>/dev/null; }; "
            + "update_ini() { "
            + "  f=\"$1\"; key=\"$2\"; val=\"$3\"; "
            + "  [ -f \"$f\" ] || return 0; "
            + "  if grep -Eq \"^[[:space:]]*${key}[[:space:]]*=\" \"$f\"; then "
            + "    sed -Ei \"s|^[[:space:]]*${key}[[:space:]]*=.*|${key} = ${val}|\" \"$f\"; "
            + "  else "
            + "    printf '\\n%s = %s\\n' \"$key\" \"$val\" >> \"$f\"; "
            + "  fi; "
            + "}; "
            + "for ini in \"$HOME/.config/gtk-3.0/settings.ini\" \"$HOME/.config/gtk-4.0/settings.ini\"; do "
            + "  update_ini \"$ini\" gtk-theme-name \"$2\"; "
            + "  update_ini \"$ini\" gtk-application-prefer-dark-theme \"$3\"; "
            + "done",
            "--", scheme, gtkTheme, preferDarkInt
        ];
        systemThemeProc.running = true;
        regenerate();
    }

    Connections {
        target: Theme
        function onWallpaperChanged() {
            if (!root.busy) root._wantedWallpaper = "";    // Changed from outside, e.g. matugen in a terminal
            HostConfig.syncActiveWallpaper(Theme.wallpaper);
            root.refreshSourceColors(Theme.wallpaper);
        }
        function onIsLightChanged() {
            root.syncSystemAppearance();
        }
    }

    Component.onCompleted: {
        if (Theme.wallpaper.length > 0) {
            HostConfig.syncActiveWallpaper(Theme.wallpaper);
            refreshSourceColors(Theme.wallpaper);
        }
    }
}
