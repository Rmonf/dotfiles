import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"
import "../bar"

PanelWindow {
    id: root

    property string pendingSessionAction: ""
    property real animProgress: 0.0
    property real sidePillsAlpha: 1.0
    property real contentAlpha: 0.0
    property bool _firstFrameCommitted: false
    property var _visited: ({})

    // Fast up/down section cross-slide tuning & state
    readonly property int sectionSlideDuration: 140
    readonly property real sectionSlideDistance: 20
    property string _lastSection: HostConfig.homeSection
    property string _outgoingSection: ""
    property int _sectionDir: 1
    property int _explicitDir: 0
    property real sectionTransProgress: 1.0
    // Where the outgoing section was when the switch began (it may still have been sliding in)
    property real _outFromOpacity: 1.0
    property real _outFromY: 0
    readonly property real _outOpacity: _outFromOpacity * (1.0 - sectionTransProgress)
    readonly property real _outY: Math.round(_outFromY * (1.0 - sectionTransProgress)
        - sectionTransProgress * _sectionDir * sectionSlideDistance)

    // Latched on mount (binding broken in Component.onCompleted) so PanelWindow gets exact
    // Wayland anchors/margins on frame 0 and changing barMode mid-close never jumps:
    // "island"   : top-anchored Dynamic Island morph from the center bar island
    // "dropdown" : tight 6px-gap Liquid Glass drop-down beneath the centered top bar
    // "floating" : centered scale+fade fallback when the bar is hidden
    property string openStyle: !HostConfig.barVisible
        ? "floating"
        : (HostConfig.barMode === "islands" ? "island" : "dropdown")
    readonly property bool isIslandMode: openStyle === "island"
    readonly property bool isDropdownMode: openStyle === "dropdown"

    readonly property string activeSection: HostConfig.homeSection

    function _markVisited(sectionId: string): void {
        if (sectionId && !_visited[sectionId]) {
            const next = Object.assign({}, _visited);
            next[sectionId] = true;
            _visited = next;
        }
    }

    onActiveSectionChanged: {
        _markVisited(activeSection);
        const prev = _lastSection;
        _lastSection = activeSection;

        if (!root._firstFrameCommitted || !prev || prev === activeSection) {
            _explicitDir = 0;
            return;
        }

        let dir = _explicitDir;
        _explicitDir = 0;
        if (dir === 0) {
            const oldIdx = sectionOrder.indexOf(prev);
            const newIdx = sectionOrder.indexOf(activeSection);
            dir = (newIdx >= oldIdx) ? 1 : -1;
        }

        _outFromOpacity = sectionTransProgress;
        _outFromY = (1.0 - sectionTransProgress) * _sectionDir * sectionSlideDistance;
        _sectionDir = dir;
        _outgoingSection = prev;
        sectionTransProgress = 0.0;
        sectionTransAnim.restart();
        sectionFlickable.contentY = 0;
        keyCatcher.forceActiveFocus();
    }
    readonly property int panelWidth: HostConfig.homeWidth
    readonly property int panelHeight: HostConfig.homeHeight
    readonly property int barHeight: 34         // Same as barHeight and topMargin in Bar.qml
    readonly property int barTopMargin: 6
    readonly property int dropdownGap: 6
    readonly property real shadowSpread: isIslandMode ? 6 : (isDropdownMode ? 8 : 14)
    readonly property int outerPadding: 16
    readonly property int railWidth: 56
    readonly property int railGap: 14
    // In islands mode the header stops short of the workspace dots, which stay centered on the panel
    readonly property int workspacesClearance: 62
    readonly property int headerMaxWidth: isIslandMode
        ? Math.max(120, Math.floor(panelWidth * 0.5 - (outerPadding + railWidth + railGap) - workspacesClearance))
        : 10000
    readonly property real pillWidth: Math.min(panelWidth, Math.max(140, HostConfig.barCenterWidth))
    readonly property real pillRadius: Math.min(HostConfig.glassCornerRadius, barHeight * 0.5)
    readonly property real barBevel: Math.min(HostConfig.glassBevelWidth, 12)

    readonly property var primarySections: [
        { id: "home",          title: "Home",               icon: "dashboard" },
        { id: "media",         title: "Media",              icon: MediaService.isPlaying ? "graphic_eq" : "music_note" },
        { id: "wifi",          title: "Network & Wi-Fi",    icon: NetworkService.networkIcon },
        { id: "audio",         title: "Volume & Audio",     icon: AudioService.volumeIcon },
        { id: "notifications", title: "Notifications",      icon: NotificationStore.bellIcon },
        { id: "stats",         title: "System Monitoring",  icon: "monitoring" },
        { id: "weather",       title: "Weather",            icon: WeatherService.ready ? WeatherService.conditionIcon : "partly_cloudy_day" },
        { id: "calendar",      title: "Calendar",           icon: "calendar_month" }
    ]

    readonly property var sectionOrder: [
        "home", "media", "wifi", "audio", "notifications", "stats", "weather", "calendar", "wallpaper"
    ]

    readonly property string activeSectionTitle: {
        if (activeSection === "wallpaper") return "Wallpapers & Theme";
        for (let i = 0; i < primarySections.length; i++) {
            if (primarySections[i].id === activeSection) return primarySections[i].title;
        }
        return "Home";
    }

    readonly property string activeSectionIcon: {
        if (activeSection === "wallpaper") return "wallpaper";
        for (let i = 0; i < primarySections.length; i++) {
            if (primarySections[i].id === activeSection) return primarySections[i].icon;
        }
        return "dashboard";
    }

    color: "transparent"
    implicitWidth: panelWidth + shadowSpread * 2
    implicitHeight: panelHeight + shadowSpread * 2

    anchors {
        top: isIslandMode || isDropdownMode
    }

    margins {
        top: isDropdownMode ? Math.max(0, barHeight + barTopMargin + dropdownGap - shadowSpread) : 0
    }

    WlrLayershell.namespace: Constants.glassNamespacePrefix + "home"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: HostConfig.homeVisible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    NumberAnimation {
        id: sectionTransAnim
        target: root
        property: "sectionTransProgress"
        from: 0.0
        to: 1.0
        duration: root.sectionSlideDuration
        easing.type: Easing.OutCubic
        onFinished: root._outgoingSection = ""
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation {
            target: root
            property: "animProgress"
            to: 1.0
            duration: root.isIslandMode ? 175 : (root.isDropdownMode ? 150 : 120)
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "sidePillsAlpha"
            to: 0.0
            duration: 140
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            PauseAnimation { duration: root.isIslandMode ? 65 : 0 }
            NumberAnimation {
                target: root
                property: "contentAlpha"
                to: 1.0
                duration: root.isIslandMode ? 110 : 100
                easing.type: Easing.OutCubic
            }
        }
    }

    ParallelAnimation {
        id: closeAnim
        onFinished: {
            if (!HostConfig.homeVisible) {
                HostConfig.homeCloseFinished();
            }
        }
        NumberAnimation {
            target: root
            property: "contentAlpha"
            to: 0.0
            duration: root.isIslandMode ? 95 : 140
            easing.type: Easing.OutQuad
        }
        SequentialAnimation {
            PauseAnimation { duration: root.isIslandMode ? 30 : 0 }
            NumberAnimation {
                target: root
                property: "animProgress"
                to: 0.0
                duration: root.isIslandMode ? 175 : (root.isDropdownMode ? 150 : 120)
                easing.type: Easing.OutCubic
            }
        }
        SequentialAnimation {
            PauseAnimation { duration: root.isIslandMode ? 135 : 0 }
            NumberAnimation {
                target: root
                property: "sidePillsAlpha"
                to: 1.0
                duration: root.isIslandMode ? 100 : 0
                easing.type: Easing.OutCubic
            }
        }
    }

    function _beginOpen(): void {
        if (_firstFrameCommitted) return;
        _firstFrameCommitted = true;
        firstFrameFallback.stop();
        if (!HostConfig.homeVisible) return;
        if (isIslandMode) {
            HostConfig.homeIslandMorphed = true;
        }
        openAnim.restart();
        keyCatcher.forceActiveFocus();
    }

    // Wait for HomePanel's first actual Wayland frame swap before hiding islandCenterWin
    // so the center island + workspaces NEVER disappear for even 1 frame during handoff.
    Connections {
        target: keyCatcher.Window.window
        enabled: !root._firstFrameCommitted
        function onFrameSwapped() {
            root._beginOpen();
        }
    }

    Timer {
        id: firstFrameFallback
        interval: 35
        repeat: false
        running: true
        onTriggered: root._beginOpen()
    }

    Connections {
        target: HostConfig
        function onHomeVisibleChanged() {
            if (HostConfig.homeVisible) {
                closeAnim.stop();
                if (root._firstFrameCommitted) {
                    if (root.isIslandMode) HostConfig.homeIslandMorphed = true;
                    openAnim.restart();
                    Qt.callLater(() => keyCatcher.forceActiveFocus());
                }
            } else {
                openAnim.stop();
                closeAnim.restart();
            }
        }
    }

    Component.onCompleted: {
        openStyle = openStyle;
        _markVisited(activeSection);
        if (activeSection !== "stats") SystemStatsService.refreshUptime();
        if (!isIslandMode) {
            Qt.callLater(() => root._beginOpen());
        }
    }

    Component.onDestruction: {
        HostConfig.homeIslandMorphed = false;
    }

    HyprlandFocusGrab {
        active: HostConfig.homeVisible && root._firstFrameCommitted
        windows: [root]
        onCleared: {
            if (HostConfig.homeVisible && root._firstFrameCommitted) {
                HostConfig.setHomeVisible(false);
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "workspace" || event.name === "workspacev2") {
                HostConfig.setHomeVisible(false);
            }
        }
    }

    Timer {
        id: sessionConfirmTimer
        interval: 4000
        repeat: false
        onTriggered: root.pendingSessionAction = ""
    }

    function selectSection(sectionId: string): void {
        pendingSessionAction = "";
        HostConfig.setHomeSection(sectionId);
        sectionFlickable.contentY = 0;
        keyCatcher.forceActiveFocus();
    }

    function stepSection(delta: int): void {
        const list = sectionOrder;
        const idx = list.indexOf(activeSection);
        const current = idx >= 0 ? idx : 0;
        const nextIdx = (current + delta + list.length) % list.length;
        _explicitDir = delta >= 0 ? 1 : -1;
        selectSection(list[nextIdx]);
    }

    function triggerSession(actionId: string, destructive: bool): void {
        if (destructive && pendingSessionAction !== actionId) {
            pendingSessionAction = actionId;
            sessionConfirmTimer.restart();
            return;
        }
        pendingSessionAction = "";
        sessionConfirmTimer.stop();
        HostConfig.setHomeVisible(false);

        if (actionId === "lock") PowerService.lock();
        else if (actionId === "suspend") PowerService.suspend();
        else if (actionId === "logout") PowerService.logout();
        else if (actionId === "reboot") PowerService.reboot();
        else if (actionId === "poweroff") PowerService.poweroff();
    }

    function handleEscape(): void {
        if (pendingSessionAction.length > 0) {
            pendingSessionAction = "";
            return;
        }
        HostConfig.setHomeVisible(false);
    }

    Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.handleEscape()
        Keys.onUpPressed: (event) => {
            root.stepSection(-1);
            event.accepted = true;
        }
        Keys.onDownPressed: (event) => {
            root.stepSection(1);
            event.accepted = true;
        }

        // Single unified Liquid Glass container holding the sidebar rail + dedicated section view
        GlassSurface {
            id: shellContainer
            animatingGeometry: root.animProgress > 0.001 && root.animProgress < 0.999
            shadowSpread: root.shadowSpread
            elevated: true

            // Keep width same parity as root.width (even) so symmetric center expansion never jitters 1px
            readonly property real _rawIslandW: (root.pillWidth + (root.panelWidth - root.pillWidth) * root.animProgress) + root.shadowSpread * 2
            width: root.isIslandMode
                ? Math.min(root.width, Math.round(_rawIslandW * 0.5) * 2)
                : root.width
            height: root.isIslandMode
                ? Math.round((root.barHeight + (root.panelHeight - root.barHeight) * root.animProgress) + root.shadowSpread * 2)
                : root.height
            x: root.isIslandMode ? ((root.width - width) * 0.5) : 0
            y: root.isDropdownMode ? -Math.round((1.0 - root.animProgress) * 18) : 0

            radius: root.isIslandMode
                ? (root.pillRadius + (HostConfig.glassCornerRadius - root.pillRadius) * root.animProgress)
                : HostConfig.glassCornerRadius
            bevelOffset: root.isIslandMode
                ? (root.barBevel - HostConfig.glassBevelWidth) * (1.0 - root.animProgress)
                : 0.0

            opacity: root.isIslandMode
                ? 1.0
                : (root.isDropdownMode ? Math.min(1.0, root.animProgress * 2.2) : root.animProgress)
            scale: root.isIslandMode
                ? 1.0
                : (root.isDropdownMode
                    ? (0.972 + 0.028 * root.animProgress)
                    : (0.965 + 0.035 * root.animProgress))
            transformOrigin: root.isDropdownMode ? Item.Top : Item.Center

            // Fixed-size content container (clips during animation so layouts NEVER reflow mid-morph)
            Item {
                id: contentClip
                anchors.fill: parent
                clip: root.isIslandMode && root.animProgress < 0.999

                RowLayout {
                    width: root.panelWidth - root.outerPadding * 2
                    height: root.panelHeight - root.outerPadding * 2
                    x: Math.round((contentClip.width - width) * 0.5)
                    y: root.isIslandMode
                        ? (root.outerPadding - Math.round((1.0 - root.contentAlpha) * 8))
                        : root.outerPadding
                    spacing: root.railGap
                    scale: root.isIslandMode ? (0.975 + 0.025 * root.contentAlpha) : 1.0
                    transformOrigin: Item.Top
                    opacity: root.isIslandMode ? root.contentAlpha : 1.0

                // === Left Sidebar Navigation Rail ===
                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: root.railWidth
                    radius: 18
                    color: Theme.glassWellFill

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.topMargin: 8
                        anchors.bottomMargin: 8
                        spacing: 6

                        Item {
                            id: primaryNavArea
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            readonly property int btnCount: root.primarySections.length
                            readonly property real btnSize: btnCount > 0
                                ? Math.min(42, Math.max(28, Math.floor((height - (btnCount - 1) * 2) / btnCount)))
                                : 42
                            readonly property real stepY: btnCount > 1
                                ? Math.max(btnSize + 2, (height - btnSize) / (btnCount - 1))
                                : 0

                            Repeater {
                                model: ScriptModel { values: root.primarySections; objectProp: "id" }

                                delegate: HomeRailButton {
                                    required property var modelData
                                    required property int index
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    y: Math.round(index * primaryNavArea.stepY)
                                    width: primaryNavArea.btnSize
                                    height: primaryNavArea.btnSize
                                    icon: modelData.icon
                                    selected: root.activeSection === modelData.id
                                    badgeDot: (modelData.id === "media" && MediaService.isPlaying)
                                        || (modelData.id === "notifications" && (NotificationStore.dnd || NotificationStore.unreadCount > 0))
                                    badgeColor: modelData.id === "media"
                                        ? MediaService.coverPrimary
                                        : ((modelData.id === "notifications" && (!NotificationStore.dnd || NotificationStore.hasCriticalUnread))
                                            ? (NotificationStore.highestUnreadUrgency === "critical"
                                                ? Theme.error
                                                : (NotificationStore.highestUnreadUrgency === "low"
                                                    ? Theme.textOnSurfaceVariant
                                                    : Theme.primary))
                                            : Theme.primary)
                                    onClicked: root.selectSection(modelData.id)
                                }
                            }
                        }

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: 24
                            implicitHeight: 1
                            color: Theme.alpha(Theme.textOnSurface, 0.12)
                        }

                        HomeRailButton {
                            icon: "wallpaper"
                            selected: root.activeSection === "wallpaper"
                            onClicked: root.selectSection("wallpaper")
                        }

                        HomeRailButton {
                            icon: "tune"
                            selected: false
                            onClicked: {
                                HostConfig.setHomeVisible(false);
                                HostConfig.playgroundVisible = true;
                            }
                        }
                    }
                }

                // === Right Dedicated Content Pane ===
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Constants.spaceMd

                    // Clean Top Header Bar
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Constants.spaceSm

                        // Home header: Clock + Date (capped left of the centered Workspaces pill in islands mode)
                        RowLayout {
                            visible: root.activeSection === "home"
                            Layout.fillWidth: true
                            Layout.maximumWidth: root.headerMaxWidth
                            spacing: root.isIslandMode ? Constants.spaceSm : Constants.spaceMd

                            Text {
                                text: TimeService.timeShort
                                color: Theme.textOnSurface
                                font.family: HostConfig.fontFor("clock", Constants.fontSans)
                                font.pixelSize: Constants.fontSizeXl + 2
                                font.weight: Font.DemiBold
                                font.features: ({ "tnum": 1 })
                            }

                            Text {
                                text: TimeService.fullDate
                                color: Theme.textOnSurfaceVariant
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeSm
                                font.weight: Font.Medium
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        // Dedicated section header: Icon + Section Title
                        RowLayout {
                            visible: root.activeSection !== "home"
                            Layout.fillWidth: true
                            Layout.maximumWidth: root.headerMaxWidth
                            spacing: Constants.spaceSm

                            Icon {
                                icon: root.activeSectionIcon
                                size: 20
                                filled: true
                                color: Theme.primary
                            }

                            Text {
                                text: root.activeSectionTitle
                                color: Theme.textOnSurface
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeLg
                                font.weight: Font.DemiBold
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                        }

                        Item {
                            visible: root.isIslandMode
                            Layout.fillWidth: true
                        }

                        // Confirmation pill for destructive session actions
                        Rectangle {
                            visible: root.pendingSessionAction.length > 0
                            implicitWidth: confirmLbl.implicitWidth + 14
                            implicitHeight: 28
                            radius: 14
                            color: Theme.alpha(Theme.error, Theme.isLight ? 0.22 : 0.28)

                            Text {
                                id: confirmLbl
                                anchors.centerIn: parent
                                text: "Confirm " + root.pendingSessionAction + "?"
                                color: Theme.error
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeXs
                                font.weight: Font.DemiBold
                            }
                        }

                        // Compact Session Actions + Close
                        RowLayout {
                            spacing: 6

                            Repeater {
                                model: [
                                    { id: "lock",     icon: "lock",               destructive: false, accent: Theme.primary },
                                    { id: "suspend",  icon: "bedtime",            destructive: false, accent: Theme.tertiary },
                                    { id: "logout",   icon: "logout",             destructive: true,  accent: Theme.secondary },
                                    { id: "reboot",   icon: "restart_alt",        destructive: true,  accent: "#f59e0b" },
                                    { id: "poweroff", icon: "power_settings_new", destructive: true,  accent: Theme.error }
                                ]

                                delegate: Item {
                                    id: sessBtn
                                    required property var modelData
                                    readonly property bool isConfirming: root.pendingSessionAction === modelData.id
                                    readonly property bool isHovered: sessMouse.containsMouse

                                    width: 32
                                    height: 32

                                    scale: sessMouse.pressed ? 0.93 : 1.0
                                    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 16
                                        color: sessBtn.isConfirming
                                            ? sessBtn.modelData.accent
                                            : (sessBtn.isHovered
                                                ? Theme.alpha(sessBtn.modelData.accent, Theme.isLight ? 0.24 : 0.28)
                                                : Theme.glassControlFill)

                                        Behavior on color { ColorAnimation { duration: Constants.animFast } }
                                    }

                                    Icon {
                                        anchors.centerIn: parent
                                        icon: sessBtn.isConfirming ? "warning" : sessBtn.modelData.icon
                                        size: 16
                                        filled: sessBtn.isConfirming || sessBtn.isHovered
                                        color: sessBtn.isConfirming
                                            ? "#ffffff"
                                            : (sessBtn.isHovered || sessBtn.modelData.id === "poweroff"
                                                ? sessBtn.modelData.accent
                                                : Theme.textOnSurfaceVariant)
                                    }

                                    MouseArea {
                                        id: sessMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.triggerSession(sessBtn.modelData.id, sessBtn.modelData.destructive)
                                    }
                                }
                            }

                            Rectangle {
                                implicitWidth: 1
                                implicitHeight: 18
                                color: Theme.alpha(Theme.textOnSurface, 0.12)
                            }

                            GlassButton {
                                icon: "close"
                                iconOnly: true
                                iconSize: 16
                                implicitWidth: 32
                                implicitHeight: 32
                                onClicked: HostConfig.setHomeVisible(false)
                            }
                        }
                    }

                    // Dedicated Section Viewport with GPU-antialiased rounded clipping
                    ClippingRectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 20
                        color: "transparent"

                        Flickable {
                            id: sectionFlickable
                            anchors.fill: parent
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            contentWidth: width
                            contentHeight: Math.max(height, sectionStack.implicitHeight)

                        Item {
                            id: sectionStack
                            width: sectionFlickable.width
                            readonly property Item activeItem: {
                                // itemAt() is not tracked by bindings, count is
                                const index = Math.max(0, root.sectionOrder.indexOf(root.activeSection));
                                const loader = (sectionLoaders.count > 0 ? sectionLoaders.itemAt(index) : null) as Loader;
                                return loader ? loader.item : null;
                            }
                            readonly property var sectionComponents: ({
                                home: overviewComp, media: mediaComp, wifi: wifiComp, audio: audioComp, notifications: notifComp,
                                stats: statsComp, weather: weatherComp, calendar: calendarComp, wallpaper: wallpaperComp
                            })
                            implicitHeight: activeItem ? activeItem.implicitHeight : 0
                            height: Math.max(sectionFlickable.height, implicitHeight)

                            // Lazy-load each section on first visit, then keep alive while HomePanel
                            // is open (toggling visible + pausing active shaders/scans). Closing
                            // HomePanel destroys everything via shell.qml's LazyLoader.
                            Repeater {
                                id: sectionLoaders
                                model: root.sectionOrder

                                delegate: Loader {
                                    id: slot
                                    required property string modelData
                                    readonly property bool current: root.activeSection === slot.modelData
                                    readonly property bool outgoing: !slot.current && root._outgoingSection === slot.modelData

                                    anchors.fill: parent
                                    active: Boolean(root._visited[slot.modelData])
                                    visible: slot.current || slot.outgoing
                                    enabled: slot.current
                                    z: slot.current ? 2 : 1
                                    opacity: slot.current ? root.sectionTransProgress : (slot.outgoing ? root._outOpacity : 0.0)
                                    transform: Translate {
                                        y: slot.current
                                            ? Math.round((1.0 - root.sectionTransProgress) * root._sectionDir * root.sectionSlideDistance)
                                            : (slot.outgoing ? root._outY : 0)
                                    }
                                    sourceComponent: sectionStack.sectionComponents[slot.modelData]
                                }
                            }

                            Component {
                                id: overviewComp
                                HomeOverviewSection {
                                    panelActive: HostConfig.homeVisible && root.activeSection === "home"
                                    onOpenSectionRequested: (sec) => root.selectSection(sec)
                                }
                            }

                            Component {
                                id: mediaComp
                                HomeMediaCard {
                                    panelActive: HostConfig.homeVisible && root.activeSection === "media"
                                }
                            }

                            Component {
                                id: wifiComp
                                HomeWifiView {
                                    active: root.activeSection === "wifi"
                                    onRestoreFocusRequested: keyCatcher.forceActiveFocus()
                                }
                            }

                            Component {
                                id: audioComp
                                HomeAudioSection {}
                            }

                            Component {
                                id: notifComp
                                HomeNotificationsCard {}
                            }

                            Component {
                                id: statsComp
                                HomeStatsCard {}
                            }

                            Component {
                                id: weatherComp
                                HomeWeatherCard {}
                            }

                            Component {
                                id: calendarComp
                                HomeCalendarCard {
                                    active: HostConfig.homeVisible && root.activeSection === "calendar"
                                    onRestoreFocusRequested: keyCatcher.forceActiveFocus()
                                }
                            }

                            Component {
                                id: wallpaperComp
                                HomeWallpaperView {
                                    active: root.activeSection === "wallpaper"
                                }
                            }
                        }
                    }
                    }
                }
            }
            }
        }

        // Islands mode crown: stays 100% stationary in place (0px X/Y motion) at the exact
        // center-island pixel while the panel expands around it.
        Loader {
            active: root.isIslandMode
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.shadowSpread
            height: root.barHeight
            z: 5
            opacity: root.pendingSessionAction.length > 0 ? 0.0 : 1.0

            Behavior on opacity {
                NumberAnimation { duration: Constants.animFast; easing.type: Easing.OutCubic }
            }

            sourceComponent: Component {
                Item {
                    implicitWidth: morphBarCenter.implicitWidth
                    height: root.barHeight

                    BarCenter {
                        id: morphBarCenter
                        anchors.centerIn: parent
                        sidePillsOpacity: root.sidePillsAlpha
                    }
                }
            }
        }
    }
}
