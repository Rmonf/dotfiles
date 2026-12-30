pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Hardware auto-detection flags (populated at startup)
    property bool detectedBattery: false
    property bool detectedBacklight: false
    property bool ready: false

    // Temporary in-memory runtime/dev state (not written to disk)
    property bool laptopPreviewMode: false
    property bool playgroundVisible: false
    property bool homeVisible: false
    property bool homeIslandMorphed: false    // True while HomePanel covers & morphs out of the center island
    property real barCenterWidth: 237         // Live visible width of islandCenterWin's glass pill
    property string homeSection: "home"       // "home" | "media" | "wifi" | "audio" | "notifications" | "stats" | "weather" | "calendar" | "wallpaper"

    property bool launcherVisible: false
    property string launcherMode: "apps"      // "apps" | "calc" | "emoji" | "clipboard" | "wallpaper" | "commands"

    signal homeCloseFinished()
    signal launcherCloseFinished()
    property bool barVisible: true
    property string activePopover: ""
    property string popoverAlign: ""          // "left" | "center" | "right" (empty = use popover default)

    property bool _applyingPreset: false

    // Per-wallpaper remembered choices (persisted in ~/.local/state/quickshell/wallpaper-memory.json)
    property string activeWallpaper: ""
    property var wallpaperMemory: ({})
    property bool _memoryLoaded: false
    property bool _memoryFileMissing: false
    property bool _restoringWallpaperMemory: false

    // Built-in Liquid Glass presets for instant 1-click A/B comparison
    readonly property var builtinPresets: [
        {
            name: "Discrete",
            tintAlpha: 0.48,
            specular: 0.52,
            bevelWidth: 14.0,
            dispersion: 0.24,
            rimThickness: 0.72,
            pointerGlow: 0.35
        },
        {
            name: "Quiet",
            tintAlpha: 0.36,
            specular: 0.34,
            bevelWidth: 11.0,
            dispersion: 0.16,
            rimThickness: 0.60,
            pointerGlow: 0.20
        },
        {
            name: "Clear",
            tintAlpha: 0.18,
            specular: 0.78,
            bevelWidth: 18.0,
            dispersion: 0.32,
            rimThickness: 0.85,
            pointerGlow: 0.70
        }
    ]

    // User-saved custom presets persisted in ~/.local/state/quickshell/presets.json
    property var customPresets: []
    readonly property var allPresets: builtinPresets.concat(customPresets.filter(p => _isValidPreset(p)))

    // Effective visibility computed from host.json ("auto" | "show" | "hide") + detection
    readonly property bool showBattery: laptopPreviewMode
        || adapter.battery === "show"
        || (adapter.battery === "auto" && detectedBattery)

    readonly property bool showBrightness: laptopPreviewMode
        || adapter.brightness === "show"
        || (adapter.brightness === "auto" && detectedBacklight)

    // Convenience accessors to persisted adapter properties
    property alias barMode: adapter.barMode
    property alias barFont: adapter.barFont
    property alias widgetFonts: adapter.widgetFonts
    property alias mediaBadgeMode: adapter.mediaBadgeMode
    property alias visualizerStyle: adapter.visualizerStyle
    property alias barWaveScale: adapter.barWaveScale
    property alias barVizWidth: adapter.barVizWidth
    property alias miniVizWidth: adapter.miniVizWidth
    property alias mediaWaveHeight: adapter.mediaWaveHeight
    property alias matugenScheme: adapter.matugenScheme
    property alias matugenSourceIndex: adapter.matugenSourceIndex
    property alias matugenContrast: adapter.matugenContrast
    property alias appearanceMode: adapter.appearanceMode
    property alias enableNotificationServer: adapter.enableNotificationServer
    property alias syncSystemTheme: adapter.syncSystemTheme
    property alias activePreset: adapter.activePreset
    property alias glassTintAlpha: adapter.glassTintAlpha
    property alias glassSpecular: adapter.glassSpecular
    property alias glassDispersion: adapter.glassDispersion
    property alias glassBevelWidth: adapter.glassBevelWidth
    property alias glassRimThickness: adapter.glassRimThickness
    property alias glassPointerGlow: adapter.glassPointerGlow
    property alias glassCornerRadius: adapter.glassCornerRadius
    property alias nightLightTemp: adapter.nightLightTemp
    property alias homeBannerOffset: adapter.homeBannerOffset
    property alias homeWidth: adapter.homeWidth
    property alias homeHeight: adapter.homeHeight
    property alias wallpaperTransition: adapter.wallpaperTransition
    property alias wallpaperTransitionDuration: adapter.wallpaperTransitionDuration
    property alias wallpaperResize: adapter.wallpaperResize
    // Lists loaded from host.json arrive as Qt sequences, which fail Array.isArray(); always hand out a JS array
    readonly property var hiddenCalendars: (adapter.hiddenCalendars && typeof adapter.hiddenCalendars === "object")
        ? Array.from(adapter.hiddenCalendars)
        : []
    property alias calendarShowAgenda: adapter.calendarShowAgenda
    property alias launcherLayout: adapter.launcherLayout
    property alias launcherCalcPad: adapter.launcherCalcPad
    property alias launcherEmojiCategories: adapter.launcherEmojiCategories
    property alias osdWidth: adapter.osdWidth
    property alias osdDurationMs: adapter.osdDurationMs

    StateGuard {
        id: hostGuard
        path: Constants.hostConfigPath
        onSaveAllowed: saveTimer.restart()
    }

    StateGuard {
        id: memoryGuard
        path: Constants.wallpaperMemoryPath
        onSaveAllowed: memorySaveTimer.restart()
    }

    StateGuard {
        id: presetsGuard
        path: Constants.stateDir + "/presets.json"
        onSaveAllowed: root._savePresets()
    }

    // Parsed state file, or null when it is not JSON of the expected shape
    function _parseState(raw: string, wantArray: bool): var {
        try {
            const parsed = JSON.parse(raw);
            if (parsed && typeof parsed === "object" && Array.isArray(parsed) === wantArray) return parsed;
        } catch (e) {}
        return null;
    }

    // Debounce disk writes so batch preset changes and slider drags flush once atomically
    Timer {
        id: saveTimer
        interval: 90
        repeat: false
        onTriggered: {
            if (mkdirState.running) {
                saveTimer.restart();
                return;
            }
            if (!hostGuard.canSave()) return;
            hostFile.writeAdapter();
        }
    }

    // Safety net so UI never stays gated if host.json emits neither loaded nor loadFailed
    Timer {
        id: readyFallbackTimer
        interval: 500
        repeat: false
        running: true
        onTriggered: root.ready = true
    }

    function scheduleSave(): void {
        saveTimer.restart();
    }

    // Ensure state directory exists before first write
    Process {
        id: mkdirState
        command: ["mkdir", "-p", Constants.stateDir]
        running: true
    }

    // Lightweight one-shot hardware detection for battery + backlight
    Process {
        id: detectHardware
        running: true
        command: ["sh", "-c", "b=0; l=0; ls /sys/class/power_supply/BAT* >/dev/null 2>&1 && b=1; ls /sys/class/backlight/* >/dev/null 2>&1 && l=1; echo \"$b $l\""]
        stdout: SplitParser {
            onRead: (data) => {
                const parts = data.trim().split(/\s+/);
                if (parts.length >= 2) {
                    root.detectedBattery = parts[0] === "1";
                    root.detectedBacklight = parts[1] === "1";
                }
            }
        }
    }

    FileView {
        id: hostFile
        path: Constants.hostConfigPath
        watchChanges: true
        atomicWrites: true

        onLoaded: {
            // JsonAdapter also rejects invalid UTF-8, which text() turns into U+FFFD
            const raw = text();
            hostGuard.settle(root._parseState(raw, false) && raw.indexOf("\ufffd") < 0 ? "ok" : "bad");
            readyFallbackTimer.stop();
            root.ready = true;
            root._maybeSeedInitialWallpaper();
        }
        // Also fires for our own saves; reading the same content back changes nothing
        onFileChanged: if (!saveTimer.running) reload()
        onAdapterUpdated: {
            if (!root._applyingPreset) {
                root.scheduleSave();
            }
        }
        onLoadFailed: (error) => {
            readyFallbackTimer.stop();
            root.ready = true;
            hostGuard.settle(error === FileViewError.FileNotFound ? "ok" : "unreadable");
            if (error === FileViewError.FileNotFound) {
                root.scheduleSave();
            }
            root._maybeSeedInitialWallpaper();
        }

        adapter: JsonAdapter {
            id: adapter
            property string barMode: "centered"       // "centered" | "islands"
            property string barFont: "Adwaita Sans"   // Default font family for the top bar
            property var widgetFonts: ({})            // Optional per-widget font overrides (e.g. { "clock": "Adwaita Mono" })
            property string mediaBadgeMode: "art"     // "art" | "bars" | "art+bars"
            property string visualizerStyle: "bars"   // "bars" | "wave"
            property real barWaveScale: 1.0           // Bar continuous-wave height multiplier (0.25..1.5)
            property int barVizWidth: 56              // Large standalone bar visualizer content width (32..140 px)
            property int miniVizWidth: 26             // Small embedded media-pill visualizer width (14..72 px)
            property real mediaWaveHeight: 22.0       // Peak silk-wave height in Media popover (8..36 px)
            property string matugenScheme: "scheme-fruit-salad"
            property int matugenSourceIndex: 0        // 0..4 extracted wallpaper seed color
            property real matugenContrast: 0.0        // -1.0 .. 1.0
            property string appearanceMode: "dark"    // "dark" | "light"
            property string battery: "auto"           // "auto" | "show" | "hide"
            property string brightness: "auto"        // "auto" | "show" | "hide"
            property bool enableNotificationServer: true
            property bool syncSystemTheme: true
            property string activePreset: "Discrete"
            // Liquid Glass optical settings
            property real glassTintAlpha: 0.48
            property real glassSpecular: 0.52
            property real glassDispersion: 0.24
            property real glassBevelWidth: 14.0
            property real glassRimThickness: 0.72
            property real glassPointerGlow: 0.35
            property int glassCornerRadius: 24
            property int nightLightTemp: 4000
            property real homeBannerOffset: 0.5
            property int homeWidth: 700
            property int homeHeight: 564
            property string wallpaperTransition: "grow"       // "grow" | "fade" | "wipe" | "wave" | "outer" | "any" | "random" | "none"
            property real wallpaperTransitionDuration: 1.2    // 0.2 .. 3.0 seconds
            property string wallpaperResize: "crop"           // "crop" | "fit" | "stretch"
            property var hiddenCalendars: []                  // Hidden Google Calendar keys ("email::calendarId")
            property bool calendarShowAgenda: true            // Show/hide left agenda pane in HomeCalendarCard
            property string launcherLayout: "list"            // "list" | "grid"
            property bool launcherCalcPad: false              // Show scientific keypad in Calc mode
            property bool launcherEmojiCategories: true       // Show horizontal emoji category bar in Emoji mode
            property int osdWidth: 268                        // Top-right OSD pill width (160..340 px)
            property int osdDurationMs: 1800                  // Default OSD display duration (600..5000 ms)

            onMatugenSchemeChanged: root.recordActiveWallpaperMemory()
            onMatugenSourceIndexChanged: root.recordActiveWallpaperMemory()
            onMatugenContrastChanged: root.recordActiveWallpaperMemory()
            onHomeBannerOffsetChanged: root.recordActiveWallpaperMemory()
            onAppearanceModeChanged: root.recordActiveWallpaperMemory()
            onActivePresetChanged: root.recordActiveWallpaperMemory()
        }
    }

    Timer {
        id: memorySaveTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (mkdirState.running) {
                memorySaveTimer.restart();
                return;
            }
            if (!memoryGuard.canSave()) return;
            wallpaperMemoryFile.setText(JSON.stringify(root.wallpaperMemory, null, 2));
        }
    }

    FileView {
        id: wallpaperMemoryFile
        path: Constants.wallpaperMemoryPath
        watchChanges: true
        atomicWrites: true
        onFileChanged: if (!memorySaveTimer.running) reload()
        onLoaded: {
            const parsed = root._parseState(text(), false);
            // A change made while the file was being read is newer than the file
            if (parsed && !(root._memoryLoaded && memorySaveTimer.running)) root.wallpaperMemory = parsed;
            memoryGuard.settle(parsed ? "ok" : "bad");
            root._memoryLoaded = true;
            root._memoryFileMissing = false;
        }
        onLoadFailed: (error) => {
            root._memoryLoaded = true;
            memoryGuard.settle(error === FileViewError.FileNotFound ? "ok" : "unreadable");
            if (error === FileViewError.FileNotFound) {
                root._memoryFileMissing = true;
                root._maybeSeedInitialWallpaper();
            }
        }
    }

    function wallpaperKey(path: string): string {
        if (!path || path.length === 0) return "";
        const baseDir = Constants.wallpaperDir.endsWith("/")
            ? Constants.wallpaperDir
            : (Constants.wallpaperDir + "/");
        if (path.startsWith(baseDir)) {
            return path.slice(baseDir.length);
        }
        return path;
    }

    function _buildWallpaperMemoryEntry(): var {
        const entry = {
            matugenScheme: adapter.matugenScheme,
            matugenSourceIndex: adapter.matugenSourceIndex,
            matugenContrast: Number(Number(adapter.matugenContrast).toFixed(2)),
            homeBannerOffset: Number(Number(adapter.homeBannerOffset).toFixed(3)),
            appearanceMode: adapter.appearanceMode,
            activePreset: adapter.activePreset
        };
        if (adapter.activePreset === "Modified") {
            entry.glass = {
                tintAlpha: Number(Number(adapter.glassTintAlpha).toFixed(2)),
                specular: Number(Number(adapter.glassSpecular).toFixed(2)),
                bevelWidth: Math.round(adapter.glassBevelWidth),
                dispersion: Number(Number(adapter.glassDispersion).toFixed(2)),
                rimThickness: Number(Number(adapter.glassRimThickness).toFixed(2)),
                pointerGlow: Number(Number(adapter.glassPointerGlow).toFixed(2))
            };
        }
        return entry;
    }

    function _maybeSeedInitialWallpaper(): void {
        if (!ready || !_memoryLoaded || !_memoryFileMissing) return;
        if (activeWallpaper.length === 0) return;
        if (wallpaperMemory && Object.keys(wallpaperMemory).length > 0) return;
        recordWallpaperMemory(activeWallpaper);
    }

    function syncActiveWallpaper(path: string): void {
        if (!path || path.length === 0) return;
        if (activeWallpaper !== path) {
            activeWallpaper = path;
        }
        _maybeSeedInitialWallpaper();
    }

    function recordWallpaperMemory(path: string): void {
        if (!ready || !_memoryLoaded || _restoringWallpaperMemory || _applyingPreset) return;
        const target = (path && path.length > 0) ? path : activeWallpaper;
        const key = wallpaperKey(target);
        if (key.length === 0) return;

        const next = Object.assign({}, (wallpaperMemory && typeof wallpaperMemory === "object") ? wallpaperMemory : {});
        next[key] = _buildWallpaperMemoryEntry();
        wallpaperMemory = next;
        _memoryFileMissing = false;
        memorySaveTimer.restart();
    }

    function recordActiveWallpaperMemory(): void {
        recordWallpaperMemory(activeWallpaper);
    }

    function hasWallpaperMemory(path: string): bool {
        const key = wallpaperKey(path);
        return key.length > 0
            && wallpaperMemory !== null
            && typeof wallpaperMemory === "object"
            && Object.prototype.hasOwnProperty.call(wallpaperMemory, key);
    }

    function forgetWallpaperMemory(path: string): bool {
        const target = (path && path.length > 0) ? path : activeWallpaper;
        const key = wallpaperKey(target);
        if (key.length === 0 || !hasWallpaperMemory(target)) return false;

        const next = Object.assign({}, wallpaperMemory);
        delete next[key];
        wallpaperMemory = next;
        memorySaveTimer.restart();
        return true;
    }

    function _applyPresetValuesOnly(name: string): bool {
        const list = allPresets;
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (p.name.toLowerCase() === name.toLowerCase()) {
                adapter.activePreset = p.name;
                adapter.glassTintAlpha = p.tintAlpha;
                adapter.glassSpecular = p.specular;
                adapter.glassBevelWidth = p.bevelWidth;
                adapter.glassDispersion = p.dispersion;
                adapter.glassRimThickness = p.rimThickness;
                adapter.glassPointerGlow = p.pointerGlow;
                return true;
            }
        }
        return false;
    }

    function restoreWallpaperMemory(path: string): bool {
        if (!path || path.length === 0) return false;
        activeWallpaper = path;

        const key = wallpaperKey(path);
        const entry = (wallpaperMemory && typeof wallpaperMemory === "object" && Object.prototype.hasOwnProperty.call(wallpaperMemory, key))
            ? wallpaperMemory[key]
            : null;

        const known = Boolean(entry) && typeof entry === "object";

        _restoringWallpaperMemory = true;
        _applyingPreset = true;
        try {
            if (known) {
                if (typeof entry.matugenScheme === "string" && entry.matugenScheme.length > 0) {
                    adapter.matugenScheme = entry.matugenScheme;
                }
                if (typeof entry.matugenSourceIndex === "number" && !isNaN(entry.matugenSourceIndex)) {
                    adapter.matugenSourceIndex = Math.max(0, Math.min(4, Math.round(entry.matugenSourceIndex)));
                }
                if (typeof entry.matugenContrast === "number" && !isNaN(entry.matugenContrast)) {
                    adapter.matugenContrast = Math.max(-1.0, Math.min(1.0, Number(entry.matugenContrast.toFixed(2))));
                }
                if (typeof entry.homeBannerOffset === "number" && !isNaN(entry.homeBannerOffset)) {
                    adapter.homeBannerOffset = Math.max(0.0, Math.min(1.0, Number(entry.homeBannerOffset.toFixed(3))));
                }
                if (entry.appearanceMode === "light" || entry.appearanceMode === "dark") {
                    adapter.appearanceMode = entry.appearanceMode;
                }
                if (entry.activePreset === "Modified" && entry.glass && typeof entry.glass === "object") {
                    adapter.activePreset = "Modified";
                    if (typeof entry.glass.tintAlpha === "number") adapter.glassTintAlpha = entry.glass.tintAlpha;
                    if (typeof entry.glass.specular === "number") adapter.glassSpecular = entry.glass.specular;
                    if (typeof entry.glass.bevelWidth === "number") adapter.glassBevelWidth = entry.glass.bevelWidth;
                    if (typeof entry.glass.dispersion === "number") adapter.glassDispersion = entry.glass.dispersion;
                    if (typeof entry.glass.rimThickness === "number") adapter.glassRimThickness = entry.glass.rimThickness;
                    if (typeof entry.glass.pointerGlow === "number") adapter.glassPointerGlow = entry.glass.pointerGlow;
                } else if (typeof entry.activePreset === "string" && entry.activePreset.length > 0) {
                    if (!_applyPresetValuesOnly(entry.activePreset)) {
                        _applyPresetValuesOnly(defaultPresetForMode(adapter.appearanceMode));
                    }
                }
            } else {
                // Unseen wallpaper: reset scheme to fruit-salad and seed swatch to 0; carry over contrast, banner framing, appearanceMode, and activePreset
                adapter.matugenScheme = "scheme-fruit-salad";
                adapter.matugenSourceIndex = 0;
            }
        } finally {
            _applyingPreset = false;
            _restoringWallpaperMemory = false;
        }

        scheduleSave();
        if (!known) recordWallpaperMemory(path);   // Remember the look it had when first applied
        return entry !== null;
    }

    FileView {
        id: presetsFile
        path: Constants.stateDir + "/presets.json"
        watchChanges: true
        atomicWrites: true
        onFileChanged: reload()
        onLoaded: {
            const parsed = root._parseState(text(), true);
            if (parsed) root.customPresets = parsed;
            presetsGuard.settle(parsed ? "ok" : "bad");
        }
        onLoadFailed: (error) => presetsGuard.settle(error === FileViewError.FileNotFound ? "ok" : "unreadable")
    }

    function _savePresets(): void {
        if (presetsGuard.canSave()) presetsFile.setText(JSON.stringify(customPresets, null, 2));
    }

    // Incomplete hand-edited presets stay in presets.json but are not offered
    function _isValidPreset(p: var): bool {
        return Boolean(p) && typeof p.name === "string" && p.name.length > 0
            && [p.tintAlpha, p.specular, p.bevelWidth, p.dispersion, p.rimThickness, p.pointerGlow].every(v => typeof v === "number");
    }

    function applyPreset(name: string): bool {
        let ok = false;
        _applyingPreset = true;
        try {
            ok = _applyPresetValuesOnly(name);
        } finally {
            _applyingPreset = false;
        }
        if (ok) {
            scheduleSave();
            recordActiveWallpaperMemory();
        }
        return ok;
    }

    function saveCustomPreset(presetName: string): void {
        const name = (presetName && presetName.trim().length > 0) ? presetName.trim() : "Custom";
        const entry = {
            name: name,
            tintAlpha: Number(glassTintAlpha.toFixed(2)),
            specular: Number(glassSpecular.toFixed(2)),
            bevelWidth: Math.round(glassBevelWidth),
            dispersion: Number(glassDispersion.toFixed(2)),
            rimThickness: Number(glassRimThickness.toFixed(2)),
            pointerGlow: Number(glassPointerGlow.toFixed(2))
        };
        const next = customPresets.filter(p => !p || p.name !== name);
        next.push(entry);
        customPresets = next;
        adapter.activePreset = name;
        _savePresets();
        scheduleSave();
        recordActiveWallpaperMemory();
    }

    function markCustomModified(): void {
        if (adapter.activePreset !== "Modified") {
            adapter.activePreset = "Modified";
        }
        recordActiveWallpaperMemory();
    }

    function toggleBarMode(): void {
        barMode = (barMode === "centered") ? "islands" : "centered";
    }

    // The cleaned-up input when it is one of the valid names, otherwise the fallback
    function _choice(input: string, valid: var, fallback: string): string {
        const name = (input || "").toLowerCase().trim();
        return valid.indexOf(name) >= 0 ? name : fallback;
    }

    function setMediaBadgeMode(mode: string): string {
        adapter.mediaBadgeMode = _choice(mode, ["art", "bars", "art+bars"], adapter.mediaBadgeMode);
        return adapter.mediaBadgeMode;
    }

    function cycleMediaBadgeMode(): string {
        const order = ["art", "bars", "art+bars"];
        const idx = order.indexOf(adapter.mediaBadgeMode);
        adapter.mediaBadgeMode = order[(idx + 1) % order.length];
        return adapter.mediaBadgeMode;
    }

    function setVisualizerStyle(style: string): string {
        adapter.visualizerStyle = _choice(style, ["bars", "wave"], adapter.visualizerStyle);
        return adapter.visualizerStyle;
    }

    function toggleVisualizerStyle(): string {
        adapter.visualizerStyle = (adapter.visualizerStyle === "bars") ? "wave" : "bars";
        return adapter.visualizerStyle;
    }

    function setBarWaveScale(scale: real): real {
        if (!isNaN(scale)) adapter.barWaveScale = Number(Math.max(0.25, Math.min(1.5, scale)).toFixed(2));
        return adapter.barWaveScale;
    }

    function setBarVizWidth(px: int): int {
        adapter.barVizWidth = Math.max(32, Math.min(140, px));
        return adapter.barVizWidth;
    }

    function setMiniVizWidth(px: int): int {
        adapter.miniVizWidth = Math.max(14, Math.min(72, px));
        return adapter.miniVizWidth;
    }

    function setMediaWaveHeight(px: real): real {
        if (!isNaN(px)) adapter.mediaWaveHeight = Math.round(Math.max(8, Math.min(36, px)));
        return adapter.mediaWaveHeight;
    }

    function setBarFont(fontName: string): string {
        const cleaned = (fontName || "").trim();
        if (cleaned.length > 0) {
            adapter.barFont = cleaned;
        }
        return adapter.barFont;
    }

    function fontFor(widgetId: string, fallbackFont: string): string {
        const map = adapter.widgetFonts;
        if (widgetId && map && typeof map === "object") {
            const override = map[widgetId];
            if (typeof override === "string" && override.trim().length > 0) {
                return override.trim();
            }
        }
        if (fallbackFont && fallbackFont.trim().length > 0) {
            return fallbackFont.trim();
        }
        return adapter.barFont;
    }

    function setWidgetFont(widgetId: string, fontName: string): string {
        const id = (widgetId || "").trim();
        if (id.length === 0) return "";
        const next = Object.assign({}, (adapter.widgetFonts && typeof adapter.widgetFonts === "object") ? adapter.widgetFonts : {});
        const cleaned = (fontName || "").trim();
        if (cleaned.length === 0 || cleaned.toLowerCase() === "default" || cleaned.toLowerCase() === "inherit") {
            delete next[id];
        } else {
            next[id] = cleaned;
        }
        adapter.widgetFonts = next;
        scheduleSave();
        return fontFor(id, "");
    }

    function toggleBar(): void {
        barVisible = !barVisible;
        if (!barVisible) {
            closePopovers();
        }
    }

    function toggleHome(): bool {
        if (homeVisible) {
            homeVisible = false;
        } else {
            closePopovers();
            launcherVisible = false;
            homeSection = "home";
            homeVisible = true;
        }
        return homeVisible;
    }

    function setHomeVisible(visible: bool): void {
        if (visible) {
            closePopovers();
            launcherVisible = false;
        }
        homeVisible = visible;
    }

    readonly property var _launcherModes: ["apps", "calc", "emoji", "clipboard", "wallpaper", "commands"]
    readonly property var _popoverNames: ["media", "audio", "network", "session", "brightness", "battery", "notifications", "privacy"]

    function setLauncherMode(mode: string): string {
        launcherMode = _choice(mode, _launcherModes, launcherMode);
        return launcherMode;
    }

    function toggleLauncher(): bool {
        if (launcherVisible) {
            launcherVisible = false;
        } else {
            closePopovers();
            homeVisible = false;
            launcherMode = "apps";
            launcherVisible = true;
        }
        return launcherVisible;
    }

    function openLauncher(mode: string): bool {
        closePopovers();
        homeVisible = false;
        launcherMode = _choice(mode, _launcherModes, "apps");
        launcherVisible = true;
        return launcherVisible;
    }

    function setLauncherVisible(visible: bool): void {
        if (visible) {
            closePopovers();
            homeVisible = false;
        }
        launcherVisible = visible;
    }

    function toggleLauncherLayout(): string {
        adapter.launcherLayout = (adapter.launcherLayout === "grid") ? "list" : "grid";
        return adapter.launcherLayout;
    }

    function toggleLauncherCalcPad(): bool {
        adapter.launcherCalcPad = !adapter.launcherCalcPad;
        return adapter.launcherCalcPad;
    }

    function toggleLauncherEmojiCategories(): bool {
        adapter.launcherEmojiCategories = !adapter.launcherEmojiCategories;
        return adapter.launcherEmojiCategories;
    }

    function setHomeSection(section: string): string {
        homeSection = _choice(section, ["home", "media", "wifi", "audio", "notifications", "stats", "weather", "calendar", "wallpaper"], homeSection);
        return homeSection;
    }

    function toggleHiddenCalendar(calKey: string): bool {
        const k = (calKey || "").trim();
        if (k.length === 0) return false;
        const cur = hiddenCalendars.slice();
        const idx = cur.indexOf(k);
        let nowHidden = false;
        if (idx >= 0) {
            cur.splice(idx, 1);
        } else {
            cur.push(k);
            nowHidden = true;
        }
        adapter.hiddenCalendars = cur;
        scheduleSave();
        return nowHidden;
    }

    function setHomeWidth(px: int): int {
        adapter.homeWidth = Math.max(580, Math.min(960, px));
        return adapter.homeWidth;
    }

    function setHomeHeight(px: int): int {
        adapter.homeHeight = Math.max(460, Math.min(760, px));
        return adapter.homeHeight;
    }

    function setWallpaperTransition(type: string): string {
        adapter.wallpaperTransition = _choice(type, ["grow", "fade", "wipe", "wave", "outer", "any", "random", "none"], adapter.wallpaperTransition);
        return adapter.wallpaperTransition;
    }

    function setWallpaperTransitionDuration(sec: real): real {
        if (!isNaN(sec)) adapter.wallpaperTransitionDuration = Number(Math.max(0.2, Math.min(3.0, sec)).toFixed(1));
        return adapter.wallpaperTransitionDuration;
    }

    function togglePopover(name: string, align: string): void {
        if (activePopover === name) {
            activePopover = "";
            return;
        }
        homeVisible = false;
        launcherVisible = false;
        popoverAlign = (align === "left" || align === "center" || align === "right") ? align : "";
        activePopover = name;
    }

    function openPopover(name: string, align: string): void {
        if (_popoverNames.indexOf(name) < 0) return;
        homeVisible = false;
        launcherVisible = false;
        popoverAlign = (align === "left" || align === "center" || align === "right") ? align : "";
        activePopover = name;
    }

    function closePopovers(): void {
        activePopover = "";
    }

    function defaultPresetForMode(mode: string): string {
        return mode === "light" ? "Clear" : "Discrete";
    }

    function setAppearance(mode: string): bool {
        const m = (mode || "").toLowerCase().trim();
        const normalized = (m === "light") ? "light" : (m === "dark" || m === "neutral" ? "dark" : "");
        if (normalized.length > 0) {
            const changed = (adapter.appearanceMode !== normalized);
            adapter.appearanceMode = normalized;
            if (changed) {
                applyPreset(defaultPresetForMode(normalized));
            }
            return true;
        }
        return false;
    }

    function cycleAppearance(): string {
        const next = (adapter.appearanceMode === "light") ? "dark" : "light";
        setAppearance(next);
        return adapter.appearanceMode;
    }

    function resetGlassDefaults(): void {
        applyPreset(defaultPresetForMode(adapter.appearanceMode));
    }

    function setOsdWidth(px: int): int {
        adapter.osdWidth = Math.max(160, Math.min(340, px));
        return adapter.osdWidth;
    }

    function setOsdDuration(ms: int): int {
        adapter.osdDurationMs = Math.max(600, Math.min(5000, ms));
        return adapter.osdDurationMs;
    }
}
