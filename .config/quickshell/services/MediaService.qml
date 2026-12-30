pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "../config"

Singleton {
    id: root

    property string _preferredDbusName: ""
    property bool _picked: false        // The user clicked it; otherwise it is the last one that started playing

    readonly property var players: Mpris.players ? Mpris.players.values : []

    readonly property var activePlayer: {
        const list = players;
        if (!list || list.length === 0) return null;

        let preferred = null;
        for (let i = 0; i < list.length && _preferredDbusName.length > 0; i++) {
            if (list[i] && list[i].dbusName === _preferredDbusName) preferred = list[i];
        }

        // 1. A clicked player stays until a different one starts playing (see _playerStarted)
        if (preferred && (_picked || preferred.playbackState === MprisPlaybackState.Playing)) return preferred;

        // 2. Prefer a currently playing player
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].playbackState === MprisPlaybackState.Playing) {
                return list[i];
            }
        }
        // 3. Keep the preferred player if still registered
        if (preferred) return preferred;

        // 4. Prefer a paused player with track metadata
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].trackTitle && list[i].trackTitle.length > 0) {
                return list[i];
            }
        }
        return list[0];
    }

    // Handed over to a player that was already playing: from now on it is the last one
    onActivePlayerChanged: {
        syncPosition();
        Qt.callLater(() => { if (activePlayer && isPlaying) _playerStarted(activePlayer); });
    }

    onPlayersChanged: {
        for (let i = 0; i < players.length; i++) {
            if (players[i] && players[i].dbusName === _preferredDbusName) return;
        }
        _preferredDbusName = "";
        _picked = false;
    }

    // The last player to start stays active when paused, instead of jumping to another paused one.
    // playerctld only repeats what another player does, so it never counts.
    function _playerStarted(player): void {
        if (player.dbusName === _preferredDbusName) return;
        if (player.dbusName === "org.mpris.MediaPlayer2.playerctld") return;
        _preferredDbusName = player.dbusName;
        _picked = false;
    }

    Variants {
        model: root.players

        Connections {
            id: watcher
            required property var modelData
            target: modelData
            function onPlaybackStateChanged() {
                if (watcher.modelData.playbackState === MprisPlaybackState.Playing) root._playerStarted(watcher.modelData);
            }
            Component.onCompleted: watcher.onPlaybackStateChanged()    // Opened already playing
        }
    }

    readonly property bool hasPlayer: activePlayer !== null
    readonly property bool isPlaying: activePlayer ? activePlayer.playbackState === MprisPlaybackState.Playing : false
    readonly property string title: (activePlayer && activePlayer.trackTitle) ? activePlayer.trackTitle : ""
    readonly property string artist: (activePlayer && activePlayer.trackArtist) ? activePlayer.trackArtist : ""
    readonly property string album: (activePlayer && activePlayer.trackAlbum) ? activePlayer.trackAlbum : ""
    readonly property string artUrl: (activePlayer && activePlayer.trackArtUrl) ? activePlayer.trackArtUrl : ""
    readonly property string identity: (activePlayer && activePlayer.identity) ? activePlayer.identity : "Media"

    readonly property bool canNext: activePlayer ? Boolean(activePlayer.canGoNext) : false
    readonly property bool canPrevious: activePlayer ? Boolean(activePlayer.canGoPrevious) : false
    readonly property bool canSeek: activePlayer ? Boolean(activePlayer.canSeek && activePlayer.positionSupported && activePlayer.length > 0) : false

    property real position: 0
    readonly property real length: (activePlayer && activePlayer.length > 0) ? activePlayer.length : 0

    // Album-cover extracted wave accents (adaptive pixel-histogram extractor; falls back to Theme)
    property bool hasCoverColors: false
    property string _coverMode: "multi"          // "mono" | "accent" | "single" | "multi"
    property color _rawCoverPrimary: Theme.primary
    property color _rawCoverSecondary: Theme.secondary
    property color _rawCoverTertiary: Theme.tertiary
    property string _lastExtractedArt: ""
    property bool _colorsStale: false            // colorProc is still on a cover that is no longer shown

    function _polishColor(baseCol: color, lightL: real, darkL: real, isNeutralTone: bool): color {
        const h = baseCol.hslHue < 0 ? 0.60 : baseCol.hslHue;
        if (isNeutralTone) {
            const s = Math.max(0.0, Math.min(0.14, baseCol.hslSaturation));
            const l = Theme.isLight ? lightL : darkL;
            return Qt.hsla(h, s, l, 1.0);
        }
        const s = Math.max(0.56, Math.min(0.86, baseCol.hslSaturation * 1.04 + 0.14));
        const l = Theme.isLight ? lightL : darkL;
        return Qt.hsla(h, s, l, 1.0);
    }

    readonly property color coverPrimary: {
        if (!hasCoverColors) return Theme.primary;
        if (_coverMode === "mono") return _polishColor(_rawCoverPrimary, 0.30, 0.84, true);
        return _polishColor(_rawCoverPrimary, 0.50, 0.62, false);
    }
    readonly property color coverTertiary: {
        if (!hasCoverColors) return Theme.tertiary;
        if (_coverMode === "mono") return _polishColor(_rawCoverTertiary, 0.56, 0.54, true);
        if (_coverMode === "accent") return _polishColor(_rawCoverTertiary, 0.44, 0.72, true);
        return _polishColor(_rawCoverTertiary, 0.55, 0.67, false);
    }
    readonly property color coverSecondary: {
        if (!hasCoverColors) return Theme.secondary;
        if (_coverMode === "mono") return _polishColor(_rawCoverSecondary, 0.44, 0.68, true);
        if (_coverMode === "accent") return _polishColor(_rawCoverSecondary, 0.48, 0.66, false);
        return _polishColor(_rawCoverSecondary, 0.58, 0.69, false);
    }

    readonly property string barLabel: {
        if (!hasPlayer) return "No Media";
        if (title.length > 0) return title;
        if (artist.length > 0) return artist;
        return identity;
    }

    onArtUrlChanged: _extractCoverColors()

    function _extractCoverColors(): void {
        const url = (artUrl || "").trim();
        if (url.length > 0 && url === _lastExtractedArt) return;
        _lastExtractedArt = url;

        if (colorProc.running) {
            _colorsStale = true;
            colorProc.running = false;
        }

        let source = "";
        if (url.startsWith("file://")) {
            source = url.slice(7);
            try { source = decodeURIComponent(source); } catch (e) {}
        } else if (url.startsWith("http://") || url.startsWith("https://")) {
            source = url;
        }
        if (source.length === 0) {
            hasCoverColors = false;
            return;
        }
        colorProc.command = ["python3", Quickshell.shellPath("scripts/cover-palette.py"), source];
        colorProc.running = true;
    }

    Process {
        id: colorProc
        stdout: StdioCollector { id: colorOut }
        onExited: {
            if (root._colorsStale) {
                root._colorsStale = false;
                return;
            }
            let data = null;
            try { data = JSON.parse(colorOut.text); } catch (e) {}
            if (!data || !data.p || !data.t || !data.s) {
                root.hasCoverColors = false;
                return;
            }
            root._coverMode = data.mode || "multi";
            root._rawCoverPrimary = Qt.color(data.p);
            root._rawCoverTertiary = Qt.color(data.t);
            root._rawCoverSecondary = Qt.color(data.s);
            root.hasCoverColors = true;
        }
    }

    // The view that shows the position right now, "" if none
    readonly property string _positionView: HostConfig.activePopover === "media" ? "popover"
        : (HostConfig.homeVisible && (HostConfig.homeSection === "home" || HostConfig.homeSection === "media")) ? HostConfig.homeSection
        : ""
    on_PositionViewChanged: if (_positionView.length > 0) syncPosition()

    Timer {
        id: positionTimer
        interval: 1000
        repeat: true
        running: root._positionView.length > 0 && root.isPlaying && root.length > 0
        onTriggered: {
            if (root.activePlayer && root.activePlayer.positionSupported) {
                root.position = root.activePlayer.position;
            }
        }
    }

    Connections {
        target: root.activePlayer
        function onPositionChanged() {
            if (root.activePlayer) root.position = root.activePlayer.position;
        }
        function onTrackChanged() {
            if (root.activePlayer) root.position = root.activePlayer.position || 0;
        }
    }

    Component.onCompleted: _extractCoverColors()

    function syncPosition(): void {
        if (activePlayer && activePlayer.positionSupported) {
            position = activePlayer.position || 0;
        } else {
            position = 0;
        }
    }

    function formatTime(seconds: real): string {
        if (!seconds || seconds < 0 || isNaN(seconds)) return "0:00";
        const total = Math.floor(seconds);
        const mins = Math.floor(total / 60);
        const secs = total % 60;
        return mins + ":" + (secs < 10 ? "0" + secs : secs);
    }

    function selectPlayer(player): void {
        if (player) {
            _preferredDbusName = player.dbusName || "";
            _picked = true;
            syncPosition();
        }
    }

    function playPause(): void {
        if (!activePlayer) return;
        if (activePlayer.canTogglePlaying) {
            activePlayer.togglePlaying();
        } else if (isPlaying && activePlayer.canPause) {
            activePlayer.pause();
        } else if (!isPlaying && activePlayer.canPlay) {
            activePlayer.play();
        }
    }

    function next(): void {
        if (activePlayer && activePlayer.canGoNext) {
            activePlayer.next();
        }
    }

    function previous(): void {
        if (activePlayer && activePlayer.canGoPrevious) {
            activePlayer.previous();
        }
    }

    function seekTo(seconds: real): void {
        if (!activePlayer || !canSeek) return;
        activePlayer.position = Math.max(0, Math.min(length, seconds));
        position = activePlayer.position;
    }
}
