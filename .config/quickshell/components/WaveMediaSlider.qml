import QtQuick
import "../config"
import "../services"

Item {
    id: root

    property real from: 0.0
    property real to: 1.0
    property real value: 0.0
    property bool playing: false
    property bool active: true
    property color color1: Theme.primary
    property color color2: Theme.tertiary
    property color color3: Theme.secondary
    property real thumbGlow: 0.14
    property real maxWaveHeight: HostConfig.mediaWaveHeight

    signal moved(real newValue)

    readonly property real ratio: (to > from)
        ? Math.max(0, Math.min(1, (value - from) / (to - from)))
        : 0.0

    readonly property real padX: 10.0
    readonly property real trackWidth: Math.max(1, width - padX * 2)
    readonly property real baseY: height - 11.0
    readonly property int trackHeight: 6

    property real wavePhase: 0.0
    property real smoothProgress: ratio

    function _tickWave(): void {
        wavePhase = (wavePhase + 0.066) % 628.3185;
        if (!_holdThumb && Math.abs(ratio - smoothProgress) > 0.0002) {
            const next = smoothProgress + (ratio - smoothProgress) * 0.35;
            smoothProgress = Math.abs(ratio - next) < 0.0005 ? ratio : next;
        }
    }

    // Immediate response when paused; playing updates glide in lockstep at 30 Hz
    onRatioChanged: _snapThumb()

    function _snapThumb(): void {
        if (!_holdThumb && (!root.playing || !root.active)) {
            smoothProgress = ratio;
        }
    }

    // Scrubbing: the thumb follows the pointer at once, while at most 10 seeks per second go out.
    // The thumb ignores reported positions until shortly after release, because players
    // keep reporting older ones while they catch up.
    property bool _scrubbing: false
    property bool _scrubMoved: false
    property bool _seekPending: false
    property real _scrubValue: 0.0
    readonly property bool _holdThumb: _scrubbing || settleTimer.running

    on_HoldThumbChanged: _snapThumb()
    onPlayingChanged: _snapThumb()

    Timer {
        id: seekGapTimer
        interval: 110
        repeat: false
        onTriggered: {
            if (root._seekPending) root._sendSeek();
        }
    }

    Timer {
        id: settleTimer
        interval: 700
        repeat: false
    }

    function _sendSeek(): void {
        _seekPending = false;
        seekGapTimer.restart();
        root.moved(_scrubValue);
    }

    function _scrubTo(mx: real): void {
        const clamped = Math.max(0, Math.min(trackWidth, mx - padX));
        _scrubValue = from + (clamped / trackWidth) * (to - from);
        smoothProgress = clamped / trackWidth;
    }

    function _beginScrub(mx: real): void {
        if (!MediaService.canSeek) return;
        _scrubbing = true;
        settleTimer.stop();
        _scrubMoved = false;
        _scrubTo(mx);
        if (Math.abs(_scrubValue - root.value) > 0.05) _sendSeek();
    }

    function _moveScrub(mx: real): void {
        if (!_scrubbing) return;
        const before = _scrubValue;
        _scrubTo(mx);
        if (_scrubValue === before) return;
        _scrubMoved = true;
        if (seekGapTimer.running) _seekPending = true;
        else _sendSeek();
    }

    function _endScrub(): void {
        if (!_scrubbing) return;
        // After a drag the final position always goes out, unless it was just sent
        if (_seekPending || (_scrubMoved && !seekGapTimer.running)) _sendSeek();
        settleTimer.restart();
        _scrubbing = false;
    }

    // A drag never carries over to another track or player
    function _cancelScrub(): void {
        _seekPending = false;
        seekGapTimer.stop();
        settleTimer.stop();
        _scrubbing = false;
    }

    Connections {
        target: MediaService
        function onActivePlayerChanged() { root._cancelScrub(); }
    }

    Connections {
        target: MediaService.activePlayer
        function onTrackChanged() { root._cancelScrub(); }
    }

    WheelStepper { id: wheelStepper }

    // Lockstep with VisualizerService (30 Hz) when audio signal is active -> zero double-clocking
    Connections {
        target: VisualizerService
        enabled: root.active && root.playing && VisualizerService.hasSignal
        function onWavePhaseChanged() {
            root._tickWave();
        }
    }

    // Fallback 30 Hz timer ONLY during silent passages while media is playing
    Timer {
        interval: 33
        repeat: true
        running: root.active && root.playing && !VisualizerService.hasSignal
        onTriggered: root._tickWave()
    }

    implicitWidth: 260
    implicitHeight: Math.round(maxWaveHeight + 18)

    // 1. Layered silk-wave ribbons + thumb glow (16px invisible bleed so glow never clips or shifts layout)
    readonly property real shaderBleed: 16.0
    ShaderEffect {
        id: waveShader
        x: -root.shaderBleed
        y: -root.shaderBleed
        width: root.width + root.shaderBleed * 2
        height: root.height + root.shaderBleed * 2
        blending: true

        property vector2d size: Qt.vector2d(width, height)
        property color color1: root.color1
        property color color2: root.color2
        property color color3: root.color3
        property real progress: root.smoothProgress
        property real phase: root.wavePhase
        property real amplitude: root.playing ? 1.0 : 0.0
        // Flat wave = energies have no effect, so ignore them instead of repainting for other audio
        readonly property bool waveShown: root.visible && (root.playing || amplitude > 0)
        property real energyLow: waveShown ? VisualizerService.energyLow : 0.0
        property real energyMid: waveShown ? VisualizerService.energyMid : 0.0
        property real energyHigh: waveShown ? VisualizerService.energyHigh : 0.0
        property real thumbGlow: root.thumbGlow
        property real lightMode: Theme.isLight ? 1.0 : 0.0
        property real maxWaveHeight: root.maxWaveHeight

        Behavior on color1 { ColorAnimation { duration: 420 } }
        Behavior on color2 { ColorAnimation { duration: 420 } }
        Behavior on color3 { ColorAnimation { duration: 420 } }
        Behavior on amplitude { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
        Behavior on maxWaveHeight { NumberAnimation { duration: Constants.animNormal; easing.type: Easing.OutCubic } }

        fragmentShader: Qt.resolvedUrl("../shaders/mediawave.frag.qsb?v=5")
    }

    readonly property color gradientEndColor: Theme.isLight
        ? waveShader.color2
        : Theme.mixColor(waveShader.color2, "#ffffff", 0.16)
    readonly property color spotColor: Theme.mixColor(waveShader.color1, gradientEndColor, waveShader.progress)

    // 2. 6px rounded pill track (guaranteed razor-sharp rounded ends)
    Rectangle {
        id: track
        x: root.padX
        y: Math.round(root.baseY - height * 0.5)
        width: root.trackWidth
        height: root.trackHeight
        radius: height * 0.5
        color: Theme.sliderTrackFill
        clip: true

        // Played gradient fill that progressively reveals color1 -> color2 as the bar fills
        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: Math.max(0, Math.round(waveShader.progress * parent.width))
            radius: height * 0.5
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.alpha(waveShader.color1, 0.90) }
                GradientStop { position: 1.0; color: root.spotColor }
            }
        }
    }

    // 3. Bold ring thumb whose fill smoothly tracks the bar's gradient position
    Rectangle {
        id: thumb
        width: dragArea.pressed ? 20 : (dragArea.containsMouse ? 18 : 16)
        height: width
        radius: width * 0.5
        x: Math.round(root.padX + waveShader.progress * root.trackWidth - width * 0.5)
        y: Math.round(root.baseY - height * 0.5)
        color: root.spotColor
        border.width: dragArea.pressed ? 3.0 : 2.5
        border.color: Theme.isLight ? "#ffffff" : Theme.alpha("#ffffff", 0.95)

        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        onPressed: (mouse) => root._beginScrub(mouse.x)
        onPositionChanged: (mouse) => {
            if (pressed) root._moveScrub(mouse.x);
        }
        onReleased: root._endScrub()
        onCanceled: root._cancelScrub()
        onWheel: (wheel) => {
            const n = wheelStepper.steps(wheel);
            if (n === 0 || root._scrubbing) return;
            settleTimer.stop();
            const next = Math.max(root.from, Math.min(root.to, root.value + n * 5.0));
            if (Math.abs(next - root.value) > 0.05) {
                root.moved(next);
            }
        }
    }
}




