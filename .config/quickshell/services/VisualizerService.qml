pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../config"

Singleton {
    id: root

    readonly property int bandCount: 14
    property bool active: HostConfig.barVisible || HostConfig.homeVisible
    property var smoothBands: _zeroBands()
    property bool hasSignal: false

    // Pre-computed, EMA-smoothed 8-band shader uniforms + 3-band energies + wave phase
    // Updated at 30 Hz ONLY while audio is active (or decaying to 0), avoiding 165 Hz FrameAnimations.
    property vector4d bandsA: Qt.vector4d(0, 0, 0, 0)
    property vector4d bandsB: Qt.vector4d(0, 0, 0, 0)
    property real energyLow: 0.20
    property real energyMid: 0.20
    property real energyHigh: 0.18
    property real wavePhase: 0.0

    property bool _wasZero: true
    property var _ema14: _zeroBands()
    property real _agcEnv: 0.15
    property string _activeSource: "auto"
    // cavaProc.running is only ever changed through its binding: an assignment would remove it
    property bool _cavaHeld: false      // Stopped for a moment: stream switch or crash
    property bool _cavaStopping: false  // The next exit is one we asked for
    property int _cavaCrashes: 0        // In a row, without a frame in between

    // Keep PipeWire node properties live in-process (zero subprocess polling)
    PwObjectTracker {
        objects: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []
    }

    function _cleanToken(s: string): string {
        if (!s) return "";
        return String(s).toLowerCase().trim().replace(/\.desktop$/, "").replace(/[^a-z0-9]+/g, "");
    }

    // Match MediaService.activePlayer to its PipeWire playback stream (object.serial)
    // so Discord/WEBRTC voice streams never enter cava while a media player is active.
    readonly property string targetSource: {
        const player = MediaService.activePlayer;
        const nodes = (Pipewire.ready && Pipewire.nodes && Pipewire.nodes.values)
            ? Pipewire.nodes.values
            : [];
        if (!player || nodes.length === 0) return "auto";

        const dbus = String(player.dbusName || "");
        const pidMatch = dbus.match(/instance[_-]?(\d+)/i);
        const dbusPid = pidMatch ? pidMatch[1] : "";

        let dbusApp = "";
        if (dbus.startsWith("org.mpris.MediaPlayer2.")) {
            dbusApp = dbus.slice("org.mpris.MediaPlayer2.".length).split(".")[0];
        }

        const rawTokens = [player.identity, player.desktopEntry, dbusApp];
        const tokens = [];
        for (let i = 0; i < rawTokens.length; i++) {
            const raw = String(rawTokens[i] || "").toLowerCase().trim();
            if (raw.length >= 2) {
                const base = raw.replace(/(-stable|-bin|-beta|-nightly|-esr|\.desktop)$/g, "").trim();
                const cleaned = _cleanToken(base);
                if (cleaned.length >= 2 && tokens.indexOf(cleaned) < 0) {
                    tokens.push(cleaned);
                }
                const firstWord = _cleanToken(base.split(/\s+/)[0]);
                if (firstWord.length >= 3 && tokens.indexOf(firstWord) < 0) {
                    tokens.push(firstWord);
                }
            }
        }
        if (tokens.length === 0 && dbusPid.length === 0) return "auto";

        let bestSerial = "";
        let bestScore = -1;
        let bestSerialNum = -1;

        for (let i = 0; i < nodes.length; i++) {
            const n = nodes[i];
            if (!n || !n.ready || !n.isStream) continue;
            const props = n.properties;
            if (!props) continue;
            if (props["media.class"] !== "Stream/Output/Audio") continue;

            const serial = props["object.serial"];
            if (serial === undefined || serial === null || String(serial).length === 0) continue;

            const appName = _cleanToken(props["application.name"] || "");
            const nodeName = _cleanToken(n.name || props["node.name"] || "");
            const binary = _cleanToken(String(props["application.process.binary"] || "").replace(/-bin$/, ""));
            const appId = _cleanToken(props["application.id"] || "");
            const pid = String(props["application.process.id"] || "");

            // Never lock onto voice-chat streams unless explicitly matched by PID
            if (appName === "webrtcvoiceengine" || nodeName === "webrtcvoiceengine") continue;

            let score = 0;
            if (dbusPid.length > 0 && pid === dbusPid) {
                score = 100;
            } else {
                const candidates = [appName, nodeName, binary, appId];
                for (let t = 0; t < tokens.length; t++) {
                    const tok = tokens[t];
                    for (let c = 0; c < candidates.length; c++) {
                        const cand = candidates[c];
                        if (cand.length < 2) continue;
                        if (cand === tok) {
                            score = Math.max(score, 85);
                        } else if (tok.length >= 3 && cand.length >= 3 && (cand.indexOf(tok) >= 0 || tok.indexOf(cand) >= 0)) {
                            score = Math.max(score, 60);
                        }
                    }
                }
            }

            if (score <= 0) continue;
            if (String(props["pulse.corked"]) !== "true") score += 10;

            const serialNum = Number(serial) || 0;
            if (score > bestScore || (score === bestScore && serialNum > bestSerialNum)) {
                bestScore = score;
                bestSerialNum = serialNum;
                bestSerial = String(serial);
            }
        }

        return bestSerial.length > 0 ? bestSerial : "auto";
    }

    onTargetSourceChanged: {
        if (targetSource !== _activeSource) {
            sourceSwitchTimer.restart();
        } else {
            sourceSwitchTimer.stop();
        }
    }

    Component.onCompleted: {
        _activeSource = targetSource;
    }

    function _zeroBands(): var {
        const arr = [];
        for (let i = 0; i < bandCount; i++) arr.push(0);
        return arr;
    }

    function _resetOutputs(): void {
        _ema14 = _zeroBands();
        _agcEnv = 0.15;
        smoothBands = _zeroBands();
        bandsA = Qt.vector4d(0, 0, 0, 0);
        bandsB = Qt.vector4d(0, 0, 0, 0);
        energyLow = 0.20;
        energyMid = 0.20;
        energyHigh = 0.18;
        hasSignal = false;
        _wasZero = true;
    }

    function _stepSmooth(raw14, dtSec: real): bool {
        // Exponential smoothing tuned for ~30 Hz (equivalent to ~65ms attack / smooth release)
        const alphaUp = 0.55;
        const alphaDown = 0.34;
        let maxSmoothed = 0.0;
        const next14 = new Array(bandCount);

        for (let i = 0; i < bandCount; i++) {
            const target = raw14 ? raw14[i] : 0.0;
            const prev = _ema14[i];
            const a = target > prev ? alphaUp : alphaDown;
            const v = prev + (target - prev) * a;
            const clean = v < 0.002 ? 0.0 : v;
            next14[i] = clean;
            if (clean > maxSmoothed) maxSmoothed = clean;
        }
        _ema14 = next14;

        // Downsample 14 -> 8 shader slots once for all visualizers
        const next8 = new Array(8);
        for (let slot = 0; slot < 8; slot++) {
            const start = Math.floor(slot * bandCount / 8);
            const end = Math.max(start + 1, Math.floor((slot + 1) * bandCount / 8));
            let sum = 0.0;
            for (let j = start; j < end; j++) sum += next14[j];
            next8[slot] = sum / (end - start);
        }

        // 3-band energies for WaveMediaSlider
        let sumL = 0.0, sumM = 0.0, sumH = 0.0;
        for (let i = 0; i < 4; i++) sumL += next14[i];
        for (let i = 4; i < 9; i++) sumM += next14[i];
        for (let i = 9; i < 14; i++) sumH += next14[i];
        const tLow = Math.max(0.15, Math.min(1.0, sumL / 4.0));
        const tMid = Math.max(0.15, Math.min(1.0, sumM / 5.0));
        const tHigh = Math.max(0.15, Math.min(1.0, sumH / 5.0));

        smoothBands = next14;
        bandsA = Qt.vector4d(next8[0], next8[1], next8[2], next8[3]);
        bandsB = Qt.vector4d(next8[4], next8[5], next8[6], next8[7]);
        energyLow = energyLow + (tLow - energyLow) * 0.28;
        energyMid = energyMid + (tMid - energyMid) * 0.28;
        energyHigh = energyHigh + (tHigh - energyHigh) * 0.28;
        wavePhase = (wavePhase + dtSec * 2.4) % 628.3185;

        return maxSmoothed > 0.002;
    }

    // autosens = 0 + 1000-step output lets our QML AGC recover in ~1.5s instead of cava's ~60-100s
    readonly property string _cavaConfig: [
        "[general]",
        "framerate = 30",
        "bars = " + bandCount,
        "autosens = 0",
        "sensitivity = 100",
        "sleep_timer = 2",
        "[input]",
        "method = pipewire",
        "source = " + _activeSource,
        "[output]",
        "method = raw",
        "channels = mono",
        "raw_target = /dev/stdout",
        "data_format = ascii",
        "ascii_max_range = 1000",
        "bar_delimiter = 59",
        "[smoothing]",
        "monstercat = 1",
        "waves = 0",
        "noise_reduction = 70"
    ].join("\n")

    Process {
        id: cavaProc
        running: root.active && !root._cavaHeld
        command: [
            "sh", "-c",
            "cfg=\"${XDG_RUNTIME_DIR:-/tmp}/qs-cava.conf\"; printf '%s\\n' \"$1\" > \"$cfg\" && exec cava -p \"$cfg\"",
            "--", root._cavaConfig
        ]

        stdout: SplitParser {
            onRead: (line) => {
                const raw = line.trim();
                if (raw.length === 0) return;
                root._cavaCrashes = 0;
                const parts = raw.split(";");
                const rawVals = new Array(root.bandCount);
                let rawPeak = 0.0;
                for (let i = 0; i < root.bandCount; i++) {
                    const v = i < parts.length ? parseInt(parts[i], 10) : 0;
                    const norm = isNaN(v) ? 0.0 : Math.max(0.0, Math.min(1.0, v / 1000.0));
                    rawVals[i] = norm;
                    if (norm > rawPeak) rawPeak = norm;
                }

                // Short-circuit silence: zero QML allocations/bindings/repaints when quiet
                if (rawPeak <= 0.002) {
                    if (root._wasZero) return;
                    root.hasSignal = false;
                    if (!decayTimer.running) decayTimer.start();
                    return;
                }

                // Fast adaptive gain control: tracks loud peaks smoothly and recovers in ~1.5-2s
                const envRate = rawPeak > root._agcEnv ? 0.35 : 0.045;
                root._agcEnv = Math.max(0.035, Math.min(1.0, root._agcEnv + (rawPeak - root._agcEnv) * envRate));
                const gain = 0.85 / root._agcEnv;
                const scaled = new Array(root.bandCount);
                for (let i = 0; i < root.bandCount; i++) {
                    scaled[i] = Math.min(1.0, rawVals[i] * gain);
                }

                if (decayTimer.running) decayTimer.stop();
                root._wasZero = false;
                root.hasSignal = true;
                root._stepSmooth(scaled, 1.0 / 30.0);
            }
        }

        onExited: {
            const expected = root._cavaStopping;
            root._cavaStopping = false;
            if (expected && root._cavaHeld) {
                quickRestartTimer.restart();
                return;
            }
            decayTimer.stop();
            root._resetOutputs();
            if (!expected && root.active) {
                root._cavaHeld = true;
                restartTimer.interval = Math.min(60000, 2000 * Math.pow(2, root._cavaCrashes));
                root._cavaCrashes++;
                restartTimer.restart();
            }
        }
    }

    // Debounces PipeWire stream swaps so transient stream churn never thrashes cava
    Timer {
        id: sourceSwitchTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (root.targetSource === root._activeSource) return;
            root._activeSource = root.targetSource;
            if (!root.active) return;
            if (cavaProc.running) {
                root._cavaStopping = true;
                root._cavaHeld = true;
            } else {
                quickRestartTimer.restart();
            }
        }
    }

    Timer {
        id: quickRestartTimer
        interval: 40
        repeat: false
        onTriggered: root._releaseCava()
    }

    // Smooth release to zero. Runs on its own clock because cava may enter sleep_timer mid-decay
    Timer {
        id: decayTimer
        interval: 33
        repeat: true
        running: false
        onTriggered: {
            if (!root._stepSmooth(null, 0.033)) {
                root._resetOutputs();
                stop();
            }
        }
    }

    Timer {
        id: restartTimer
        interval: 2000
        repeat: false
        onTriggered: root._releaseCava()
    }

    function _releaseCava(): void {
        quickRestartTimer.stop();
        restartTimer.stop();
        _cavaHeld = false;
    }

    onActiveChanged: {
        if (active) return;
        if (cavaProc.running) _cavaStopping = true;
        _cavaCrashes = 0;
        _releaseCava();
    }
}
