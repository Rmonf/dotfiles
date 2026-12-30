pragma Singleton

import QtQuick
import Quickshell
import "../config"

Singleton {
    id: root

    readonly property int maxVisible: 3
    readonly property int defaultDurationMs: HostConfig.osdDurationMs
    readonly property int mediaDurationMs: Math.round(HostConfig.osdDurationMs * 1.3)
    readonly property int privacyDurationMs: Math.round(HostConfig.osdDurationMs * 1.4)
    readonly property int exitAnimMs: 120
    readonly property int deviceSettleMs: 500     // a new default device restores its own volume; not a user change

    // Live ListModels split by bar side: right-side controls/toggles/privacy + left-side media
    ListModel {
        id: osdModel
    }
    ListModel {
        id: leftOsdModel
    }
    readonly property alias model: osdModel
    readonly property alias leftModel: leftOsdModel
    readonly property bool hasItems: osdModel.count > 0
    readonly property bool hasLeftItems: leftOsdModel.count > 0
    readonly property int totalCount: osdModel.count + leftOsdModel.count

    // Every pill has the same height, so the stack follows from the row count.
    // NotificationToastOverlay places its toasts below stackHeight.
    readonly property int pillHeight: 56
    readonly property int pillGap: 8
    readonly property real stackHeight: hasItems ? osdModel.count * (pillHeight + pillGap) - pillGap : 0

    property var _timings: ({})   // key -> { expiresAt, removeAt, closing }
    property bool _armed: false

    // Audio and media need a baseline: their OSDs combine several signals and must ignore device and player changes
    property var _lastSink: null
    property var _lastSource: null
    property real _sinkSettledAt: 0
    property real _sourceSettledAt: 0
    property int _lastVol: -1
    property bool _lastMuted: false
    property int _lastMicVol: -1
    property bool _lastMicMuted: false
    property var _lastPlayer: null
    property var _shownPlayer: null               // player the visible media pill belongs to
    property string _lastMediaTitle: ""
    property bool _lastMediaPlaying: false

    function _snapshotBaseline(): void {
        _lastSink = AudioService.defaultSink;
        _lastSource = AudioService.defaultSource;
        _lastVol = AudioService.volumePercent;
        _lastMuted = AudioService.muted;
        _lastMicVol = AudioService.micPercent;
        _lastMicMuted = AudioService.micMuted;
        _lastPlayer = MediaService.activePlayer;
        _lastMediaTitle = MediaService.title;
        _lastMediaPlaying = MediaService.isPlaying;
    }

    // Startup grace period so initial service probes never flash boot OSDs
    Timer {
        id: armTimer
        interval: 1500
        repeat: false
        running: true
        onTriggered: {
            root._snapshotBaseline();
            root._armed = true;
        }
    }

    // Coalesce bursty MPRIS property updates (title + artist + artUrl + playbackState)
    Timer {
        id: mediaDebounce
        interval: 130
        repeat: false
        onTriggered: root._emitMediaOsd()
    }

    // Single shared lifecycle timer: drives both exit start and post-animation prune (0 timers at idle)
    Timer {
        id: lifecycleTimer
        repeat: false
        onTriggered: root._tickLifecycle()
    }

    function _findIndex(model, key: string): int {
        for (let i = 0; i < model.count; i++) {
            if (model.get(i).osdKey === key) return i;
        }
        return -1;
    }

    function _scheduleLifecycle(): void {
        let nextDue = Infinity;
        for (const key in _timings) {
            const meta = _timings[key];
            nextDue = Math.min(nextDue, meta.closing ? meta.removeAt : meta.expiresAt);
        }
        if (nextDue === Infinity) {
            lifecycleTimer.stop();
            return;
        }
        lifecycleTimer.interval = Math.max(25, nextDue - Date.now());
        lifecycleTimer.restart();
    }

    function _tickLifecycle(): void {
        const now = Date.now();
        for (const model of [osdModel, leftOsdModel]) {
            for (let i = model.count - 1; i >= 0; i--) {
                const key = model.get(i).osdKey;
                const meta = _timings[key];
                if (meta.closing) {
                    if (now >= meta.removeAt) {
                        delete _timings[key];
                        model.remove(i, 1);
                    }
                } else if (now >= meta.expiresAt) {
                    meta.closing = true;
                    meta.removeAt = now + exitAnimMs;
                    model.setProperty(i, "closing", true);
                }
            }
        }
        _scheduleLifecycle();
    }

    function show(payload: var): void {
        if (!payload || typeof payload !== "object") return;
        const key = String(payload.key || "generic");
        const kind = String(payload.kind || "toggle");
        const targetModel = kind === "media" ? leftOsdModel : osdModel;
        const now = Date.now();
        const duration = Math.max(600, Math.min(6000, Number(payload.durationMs || defaultDurationMs)));

        const row = {
            osdKey: key,
            kind: kind,                                    // "meter" | "toggle" | "media" | "privacy"
            icon: String(payload.icon || "info"),
            title: String(payload.title || ""),
            subtitle: String(payload.subtitle || ""),
            valueText: String(payload.valueText || ""),
            progress: (payload.progress !== undefined && payload.progress !== null)
                ? Math.max(0.0, Math.min(1.0, Number(payload.progress)))
                : -1.0,
            active: payload.active !== undefined ? Boolean(payload.active) : true,
            tone: String(payload.tone || "accent"),        // "accent" | "media" | "danger" | "muted"
            artUrl: String(payload.artUrl || ""),
            closing: false
        };

        const prevMeta = _timings[key];
        const isExistingMeter = (kind === "meter") && prevMeta && !prevMeta.closing && _findIndex(targetModel, key) >= 0;

        if (kind === "meter") {
            const baseDrainMs = Math.max(200, duration - 600);
            const holdMs = duration - baseDrainMs;
            if (isExistingMeter) {
                const curP = Math.max(0.08, Math.min(1.0, progressFor(key, now)));
                const remDrainMs = Math.max(350, Math.round(curP * baseDrainMs));
                _timings[key] = {
                    expiresAt: now + holdMs + remDrainMs,
                    drainStartAt: now + holdMs,
                    drainDurationMs: remDrainMs,
                    startProgress: curP,
                    removeAt: 0,
                    closing: false
                };
            } else {
                _timings[key] = {
                    expiresAt: now + duration,
                    drainStartAt: now + holdMs,
                    drainDurationMs: baseDrainMs,
                    startProgress: 1.0,
                    removeAt: 0,
                    closing: false
                };
            }
        } else {
            _timings[key] = {
                expiresAt: now + duration,
                drainStartAt: now,
                drainDurationMs: Math.max(200, duration),
                startProgress: 1.0,
                removeAt: 0,
                closing: false
            };
        }

        const idx = _findIndex(targetModel, key);
        if (idx >= 0) {
            targetModel.set(idx, row);
        } else {
            while (targetModel.count >= maxVisible) {
                // Prefer a row that is already leaving over the oldest live one
                let drop = 0;
                for (let i = 0; i < targetModel.count; i++) {
                    if (targetModel.get(i).closing) {
                        drop = i;
                        break;
                    }
                }
                delete _timings[targetModel.get(drop).osdKey];
                targetModel.remove(drop, 1);
            }
            targetModel.append(row);
        }

        _scheduleLifecycle();
    }

    function clear(): void {
        lifecycleTimer.stop();
        _timings = ({});
        osdModel.clear();
        leftOsdModel.clear();
    }

    function progressFor(key: string, nowMs: real): real {
        const meta = _timings[key];
        if (!meta || meta.closing || !meta.drainDurationMs) return 0.0;
        const startP = meta.startProgress !== undefined ? meta.startProgress : 1.0;
        const now = nowMs > 0 ? nowMs : Date.now();
        if (now <= meta.drainStartAt) return startP;
        const left = Math.max(0, meta.expiresAt - now);
        return Math.max(0.0, Math.min(startP, startP * (left / meta.drainDurationMs)));
    }

    // === Payloads, shared by the watchers and showTest() ===

    function _showVolume(): void {
        const vol = AudioService.volumePercent;
        const muted = AudioService.muted;
        show({
            key: "volume",
            kind: "meter",
            icon: AudioService.volumeIcon,
            title: muted ? "Volume Muted" : "Volume",
            valueText: muted ? "Mute" : (vol + "%"),
            progress: muted ? 0.0 : Math.min(1.0, AudioService.volume),
            active: !muted && vol > 0,
            tone: muted ? "muted" : "accent"
        });
    }

    function _showMic(muted: bool): void {
        const vol = AudioService.micPercent;
        show({
            key: "mic",
            kind: "meter",
            icon: muted ? "mic_off" : "mic",
            title: muted ? "Mic Muted" : "Microphone",
            valueText: muted ? "Mute" : (vol + "%"),
            progress: muted ? 0.0 : Math.min(1.0, AudioService.micVolume),
            active: !muted && vol > 0,
            tone: muted ? "danger" : "accent"
        });
    }

    function _showBrightness(): void {
        show({
            key: "brightness",
            kind: "meter",
            icon: BrightnessService.brightnessIcon,
            title: "Brightness",
            valueText: BrightnessService.percent + "%",
            progress: BrightnessService.level
        });
    }

    function _showToggle(name: string, on: bool, icon: string, title: string, subtitle: string): void {
        show({
            key: "toggle:" + name,
            kind: "toggle",
            icon: icon,
            title: title,
            subtitle: subtitle,
            valueText: on ? "On" : "Off",
            active: on,
            tone: on ? "accent" : "muted"
        });
    }

    function _showNightLight(on: bool): void {
        _showToggle("nightlight", on, on ? "nightlight" : "light_mode", "Night Light",
            on ? (NightLightService.temperature + "K") : "Standard");
    }

    function _showCaffeine(on: bool): void {
        _showToggle("caffeine", on, on ? "coffee" : "coffee_maker", "Caffeine",
            on ? "Preventing idle & sleep" : "Normal sleep restored");
    }

    function _showDnd(on: bool): void {
        _showToggle("dnd", on, on ? "do_not_disturb_on" : "notifications", "Do Not Disturb",
            on ? "Only critical alerts pop up" : "Notifications active");
    }

    function _showMedia(title: string, subtitle: string, active: bool): void {
        const playing = MediaService.isPlaying;
        show({
            key: "media",
            kind: "media",
            icon: playing ? "play_arrow" : "pause",
            title: title,
            subtitle: subtitle,
            valueText: playing ? "Playing" : "Paused",
            artUrl: MediaService.artUrl,
            active: active,
            tone: "media",
            durationMs: mediaDurationMs
        });
    }

    function _showPrivacy(name: string, label: string, icon: string, on: bool, apps: var): void {
        show({
            key: "privacy:" + name,
            kind: "privacy",
            icon: icon,
            title: on ? (label + " Active") : (label + " Stopped"),
            subtitle: on ? (apps.length > 0 ? apps.join(", ") : "In use") : "Capture ended",
            valueText: on ? "Live" : "Off",
            active: on,
            tone: on ? "danger" : "muted",
            durationMs: on ? privacyDurationMs : defaultDurationMs
        });
    }

    // === Reactive Service Watchers ===

    // Changes during startup, or made in the popover that already shows the value, need no OSD
    function _wants(popover: string): bool {
        return _armed && HostConfig.activePopover !== popover;
    }

    function _emitVolumeOsd(): void {
        const vol = AudioService.volumePercent;
        const muted = AudioService.muted;
        const sink = AudioService.defaultSink;
        // Another device, or one whose volumes are not loaded yet or already gone
        if (sink !== _lastSink || !sink?.audio?.volumes.length) {
            _lastSink = sink;
            _sinkSettledAt = Date.now() + deviceSettleMs;
        }
        if (vol === _lastVol && muted === _lastMuted) return;
        _lastVol = vol;
        _lastMuted = muted;

        if (!_wants("audio") || !AudioService.ready || Date.now() < _sinkSettledAt) return;
        _showVolume();
    }

    function _emitMicOsd(): void {
        const vol = AudioService.micPercent;
        const muted = AudioService.micMuted;
        const source = AudioService.defaultSource;
        if (source !== _lastSource || !source?.audio?.volumes.length) {
            _lastSource = source;
            _sourceSettledAt = Date.now() + deviceSettleMs;
        }
        if (vol === _lastMicVol && muted === _lastMicMuted) return;
        _lastMicVol = vol;
        _lastMicMuted = muted;

        if (!_wants("audio") || !AudioService.defaultSource || Date.now() < _sourceSettledAt) return;
        _showMic(muted);
    }

    Connections {
        target: AudioService
        function onDefaultSinkChanged() { root._emitVolumeOsd(); }
        function onDefaultSourceChanged() { root._emitMicOsd(); }
        function onVolumePercentChanged() { root._emitVolumeOsd(); }
        function onMutedChanged() { root._emitVolumeOsd(); }
        function onMicPercentChanged() { root._emitMicOsd(); }
        function onMicMutedChanged() { root._emitMicOsd(); }
    }

    // These signals fire only when the value really changes, so no baseline is needed
    Connections {
        target: BrightnessService
        function onPercentChanged() {
            if (root._wants("brightness") && HostConfig.showBrightness) root._showBrightness();
        }
    }

    Connections {
        target: NightLightService
        function onEnabledChanged() {
            if (root._armed) root._showNightLight(NightLightService.enabled);
        }
        function onTemperatureChanged() {
            if (!root._armed || !NightLightService.enabled) return;
            if (HostConfig.homeVisible && HostConfig.homeSection === "home") return;

            const temp = NightLightService.temperature;
            const span = Math.max(1, NightLightService.maxTemp - NightLightService.minTemp);
            root.show({
                key: "toggle:nightlight",
                kind: "meter",
                icon: "nightlight",
                title: "Night Light",
                valueText: temp + "K",
                progress: (NightLightService.maxTemp - temp) / span
            });
        }
    }

    Connections {
        target: CaffeineService
        function onActiveChanged() {
            if (root._armed) root._showCaffeine(CaffeineService.active);
        }
    }

    Connections {
        target: NotificationStore
        function onDndChanged() {
            if (root._wants("notifications")) root._showDnd(NotificationStore.dnd);
        }
    }

    Connections {
        target: NetworkService
        function onWifiEnabledChanged() {
            if (!root._wants("network") || !NetworkService.hasWifiHardware) return;
            const on = NetworkService.wifiEnabled;
            root._showToggle("wifi", on, on ? "wifi" : "wifi_off", "Wi-Fi",
                on ? "Wireless radio enabled" : "Wireless radio disabled");
        }
    }

    Connections {
        target: PrivacyService
        function onMicActiveChanged() {
            const on = PrivacyService.micActive;
            if (root._wants("privacy")) root._showPrivacy("mic", "Microphone", on ? "mic" : "mic_off", on, PrivacyService.micApps);
        }
        function onCameraActiveChanged() {
            const on = PrivacyService.cameraActive;
            if (root._wants("privacy")) root._showPrivacy("camera", "Camera", on ? "videocam" : "videocam_off", on, PrivacyService.camApps);
        }
        function onScreenShareActiveChanged() {
            const on = PrivacyService.screenShareActive;
            if (root._wants("privacy")) root._showPrivacy("screen", "Screen Share", on ? "screen_share" : "stop_screen_share", on, PrivacyService.screenApps);
        }
    }

    function _emitMediaOsd(): void {
        const title = MediaService.title;
        const playing = MediaService.isPlaying;
        const player = MediaService.activePlayer;
        const subtitle = MediaService.artist.length > 0
            ? MediaService.artist
            : (playing ? "Now Playing" : "Paused");

        // Another player became active, or a paused one is still loading its first track
        const switched = player !== _lastPlayer;
        const loading = !_lastMediaPlaying && _lastMediaTitle.length === 0;
        _lastPlayer = player;

        if (title === _lastMediaTitle && playing === _lastMediaPlaying) {
            // Artist arrived after the pill was shown
            const idx = _findIndex(leftOsdModel, "media");
            if (idx >= 0 && player && player === _shownPlayer) {
                leftOsdModel.setProperty(idx, "subtitle", subtitle);
            }
            return;
        }
        _lastMediaTitle = title;
        _lastMediaPlaying = playing;

        if (!_wants("media") || !MediaService.hasPlayer) return;
        if (!playing && (switched || loading)) return;
        if (HostConfig.homeVisible && HostConfig.homeSection === "media") return;

        _shownPlayer = player;
        _showMedia(title.length > 0 ? title : MediaService.identity, subtitle, playing);
    }

    Connections {
        target: MediaService
        function onActivePlayerChanged() { if (root._armed) mediaDebounce.restart(); }
        function onArtistChanged() { if (root._armed) mediaDebounce.restart(); }
        function onTitleChanged() { if (root._armed) mediaDebounce.restart(); }
        function onIsPlayingChanged() { if (root._armed) mediaDebounce.restart(); }
        function onArtUrlChanged() {
            const idx = root._findIndex(leftOsdModel, "media");
            if (idx >= 0 && MediaService.activePlayer === root._shownPlayer) {
                leftOsdModel.setProperty(idx, "artUrl", MediaService.artUrl);
            }
        }
    }

    // === IPC Test Presets ===
    function showTest(preset: string): string {
        const p = (preset || "volume").toLowerCase().trim();
        switch (p) {
        case "volume": _showVolume(); break;
        case "mic": _showMic(true); break;
        case "brightness": _showBrightness(); break;
        case "nightlight": _showNightLight(true); break;
        case "caffeine": _showCaffeine(true); break;
        case "dnd": _showDnd(true); break;
        case "media": _showMedia(MediaService.title || "Midnight City", MediaService.artist || "M83", true); break;
        case "privacy": _showPrivacy("mic", "Microphone", "mic", true, ["Discord"]); break;
        case "stack": showTest("volume"); showTest("media"); showTest("privacy"); break;
        default: return "unknown:" + p;
        }
        return "osd:" + p;
    }
}
