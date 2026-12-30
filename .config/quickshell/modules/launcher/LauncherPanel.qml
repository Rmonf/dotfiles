import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"

PanelWindow {
    id: root

    readonly property int panelWidth: 620
    readonly property int panelHeight: 444
    readonly property real shadowSpread: 14

    property real animProgress: 0.0
    property real fadeProgress: 0.0
    property bool _firstFrameCommitted: false
    property string queryText: ""
    property var results: []
    property bool _updatingRows: false
    property bool _rowsAttached: true
    // Three spatial focus zones while keeping search input active for instant typing:
    // "rail"      -> Left/Right cycles modes, Down drops into emojiCats (when visible) or results
    // "emojiCats" -> Left/Right cycles emoji categories, Up climbs to rail, Down drops into emoji grid
    // "results"   -> Up/Down/Left/Right navigates list or 2D grid, Up from top row climbs up
    property string focusZone: "rail"
    property int selectedIndex: -1
    property string pendingConfirmId: ""
    property bool wipeConfirmArmed: false
    property bool _animateEmojiBar: false
    // True only after intentional >=4px physical pointer motion; reset on any keyboard nav/input
    property bool _pointerMode: false
    property real _lastMouseX: -1
    property real _lastMouseY: -1

    function _lockKeyboardMode(): void {
        _pointerMode = false;
    }

    function _handlePointerMove(gx: real, gy: real): bool {
        if (_lastMouseX < 0 || _lastMouseY < 0) {
            _lastMouseX = gx;
            _lastMouseY = gy;
            return false;
        }
        const dx = gx - _lastMouseX;
        const dy = gy - _lastMouseY;
        if ((dx * dx + dy * dy) < 16.0) {
            return _pointerMode;
        }
        _lastMouseX = gx;
        _lastMouseY = gy;
        _pointerMode = true;
        return true;
    }

    onSelectedIndexChanged: {
        if (pendingConfirmId.length > 0) pendingConfirmId = "";
    }

    Timer {
        id: confirmResetTimer
        interval: 4000
        repeat: false
        onTriggered: root.pendingConfirmId = ""
    }

    Timer {
        id: wipeConfirmTimer
        interval: 3500
        repeat: false
        onTriggered: root.wipeConfirmArmed = false
    }

    Timer {
        id: emojiBarAnimTimer
        interval: 170
        repeat: false
        onTriggered: root._animateEmojiBar = false
    }

    // 40ms debounce for filtering larger datasets (emoji & clipboard)
    Timer {
        id: searchDebounce
        interval: 40
        repeat: false
        onTriggered: {
            const hasQuery = root.queryText.trim().length > 0;
            if (hasQuery) {
                root.refreshResults(true);
            } else {
                root.focusZone = "rail";
                root.refreshResults(false);
            }
        }
    }

    // Enter must act on the results of the text as typed, not on the previous ones
    function _flushSearch(): void {
        if (!searchDebounce.running) return;
        searchDebounce.stop();
        searchDebounce.triggered();
    }

    readonly property string activeMode: HostConfig.launcherMode
    readonly property bool isGridLayout: HostConfig.launcherLayout === "grid"
    readonly property bool useCalcPad: activeMode === "calc" && HostConfig.launcherCalcPad
    readonly property bool showEmojiCategoryBar: activeMode === "emoji" && HostConfig.launcherEmojiCategories
    readonly property bool alwaysGalleryMode: activeMode === "wallpaper" || activeMode === "emoji"
    readonly property bool supportsGridMode: activeMode === "apps"
        || activeMode === "commands"
    readonly property bool useGridView: !useCalcPad && (alwaysGalleryMode || (isGridLayout && supportsGridMode))
    readonly property bool modeToggleActive: activeMode === "calc"
        ? HostConfig.launcherCalcPad
        : (activeMode === "emoji"
            ? HostConfig.launcherEmojiCategories
            : (activeMode === "clipboard"
                ? wipeConfirmArmed
                : (activeMode === "wallpaper" ? false : isGridLayout)))
    readonly property bool modeToggleEnabled: activeMode === "calc"
        || activeMode === "emoji"
        || activeMode === "wallpaper"
        || (activeMode === "clipboard" && ClipboardService.entries.length > 0)
        || supportsGridMode
    readonly property string modeToggleIcon: activeMode === "calc"
        ? "dialpad"
        : (activeMode === "emoji"
            ? "category"
            : (activeMode === "wallpaper"
                ? "shuffle"
                : (activeMode === "clipboard"
                    ? (wipeConfirmArmed ? "warning" : "delete_sweep")
                    : "grid_view")))
    readonly property string calcLiveResult: (activeMode === "calc" && queryText.trim().length > 0 && results.length > 0 && results[0])
        ? (results[0].title || "")
        : ""
    property color activeAccent: LauncherService.modeColor(activeMode)

    Behavior on activeAccent {
        ColorAnimation { duration: 75; easing.type: Easing.OutCubic }
    }

    color: "transparent"
    implicitWidth: panelWidth + shadowSpread * 2
    implicitHeight: panelHeight + shadowSpread * 2

    WlrLayershell.namespace: Constants.glassNamespacePrefix + "launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: HostConfig.launcherVisible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    function _positionSelected(): void {
        if (selectedIndex < 0 || results.length <= 0) return;
        if (useGridView) {
            resultGrid.positionViewAtIndex(selectedIndex, GridView.Contain);
        } else {
            resultList.positionViewAtIndex(selectedIndex, ListView.Contain);
        }
    }

    // Rows are matched by id: typing moves and updates existing delegates instead of rebuilding them all
    ScriptModel {
        id: resultModel
        objectProp: "id"
        comparisonMode: ObjectComparison.Identity
    }

    function _setResults(list: var, fromTop: bool): void {
        const old = results;
        results = Array.isArray(list) ? list : [];

        // Matching is quadratic, and only the first rows have delegates to keep once the view is back at the top
        const oldTop = old.slice(0, 60);
        const top = results.slice(0, 60);
        const topIds = new Set(top.map(r => r.id));
        // With few rows in common (another mode, category or word), a rebuild is faster.
        // Repeated ids always need one: ScriptModel can crash the shell on them.
        const update = _uniqueIds(old) && _uniqueIds(results)
            && (!fromTop || oldTop.filter(r => topIds.has(r.id)).length * 2 >= top.length);

        _updatingRows = true;
        if (!update) {
            _rowsAttached = false;
            resultModel.values = [];
        } else if (fromTop) {
            resultModel.values = oldTop;
            resultModel.values = top;
        } else {
            resultModel.values = results;
        }
        // ScriptModel keeps the old data of rows it moved; assigning again updates them
        resultModel.values = results;
        _rowsAttached = true;

        if (useGridView) resultGrid.forceLayout();
        else resultList.forceLayout();
        _updatingRows = false;
    }

    function _uniqueIds(list: var): bool {
        return new Set(list.map(r => r.id)).size === list.length;
    }

    function refreshResults(focusResults: bool): void {
        _setResults(LauncherService.query(root.activeMode, root.queryText), true);
        if (focusResults && results.length > 0) {
            focusZone = "results";
            selectedIndex = 0;
        } else if (focusZone === "results" && results.length > 0) {
            selectedIndex = Math.max(0, Math.min(results.length - 1, selectedIndex < 0 ? 0 : selectedIndex));
        } else {
            selectedIndex = -1;
            if (results.length === 0 && focusZone === "results") {
                focusZone = showEmojiCategoryBar ? "emojiCats" : "rail";
            }
        }
        if (results.length > 0) {
            if (useGridView) resultGrid.positionViewAtBeginning();
            else resultList.positionViewAtBeginning();
        }
    }

    // Provider data changed under the same query: keep the selected item (or its place, if it is gone) and scroll
    function refreshData(): void {
        if (results.length === 0) {
            refreshResults(queryText.trim().length > 0);
            return;
        }

        const view = useGridView ? resultGrid : resultList;
        const scrollY = view.contentY - view.originY;
        const prevIndex = selectedIndex;
        const prevItem = prevIndex >= 0 ? results[prevIndex] : null;

        _setResults(LauncherService.query(root.activeMode, root.queryText), false);

        if (results.length === 0) {
            selectedIndex = -1;
            if (focusZone === "results") focusZone = showEmojiCategoryBar ? "emojiCats" : "rail";
            return;
        }

        view.contentY = view.originY + Math.max(0, Math.min(scrollY, view.contentHeight - view.height));

        if (focusZone !== "results") return;
        const sameItem = prevItem ? results.findIndex(r => r.id === prevItem.id) : -1;
        selectedIndex = sameItem >= 0 ? sameItem : Math.max(0, Math.min(results.length - 1, prevIndex));
        _positionSelected();
    }

    function setMode(nextMode: string, clearQuery: bool): void {
        _lockKeyboardMode();
        if (clearQuery) {
            queryText = "";
            searchBar.setTextSilently("");
        }
        // onLauncherModeChanged refreshes the results, so only do it here when the mode stays the same
        const prevMode = HostConfig.launcherMode;
        if (HostConfig.setLauncherMode(nextMode) === prevMode) refreshResults(queryText.trim().length > 0);
        searchBar.focusInput();
    }

    function cycleMode(delta: int): void {
        const modes = LauncherService.modes;
        let idx = 0;
        for (let i = 0; i < modes.length; i++) {
            if (modes[i].id === activeMode) {
                idx = i;
                break;
            }
        }
        const nextIdx = (idx + delta + modes.length) % modes.length;
        setMode(modes[nextIdx].id, false);
    }

    function handleQueryEdited(raw: string): void {
        _lockKeyboardMode();
        // Automatic prefix mode switching when typing from default Apps mode
        if (activeMode === "apps") {
            const modes = LauncherService.modes;
            for (let i = 1; i < modes.length; i++) {
                const p = modes[i].prefix;
                if (p.length > 0 && raw.startsWith(p)) {
                    const rest = raw.slice(p.length);
                    // Text first: the mode change refreshes the results with it
                    queryText = rest;
                    searchBar.setTextSilently(rest);
                    HostConfig.setLauncherMode(modes[i].id);
                    return;
                }
            }
        }
        queryText = raw;
        if (activeMode === "emoji" || activeMode === "clipboard") {
            searchDebounce.restart();
            return;
        }
        if (raw.trim().length > 0) {
            refreshResults(true);
        } else {
            focusZone = "rail";
            refreshResults(false);
        }
    }

    function moveVertical(delta: int): void {
        const n = results.length;
        _lockKeyboardMode();

        if (focusZone === "rail") {
            if (delta > 0) {
                if (showEmojiCategoryBar) {
                    focusZone = "emojiCats";
                    selectedIndex = -1;
                } else if (n > 0) {
                    focusZone = "results";
                    selectedIndex = 0;
                    _positionSelected();
                }
            }
            return;
        }

        if (focusZone === "emojiCats") {
            if (delta < 0) {
                focusZone = "rail";
                selectedIndex = -1;
            } else if (delta > 0 && n > 0) {
                focusZone = "results";
                selectedIndex = 0;
                _positionSelected();
            }
            return;
        }

        if (n <= 0) {
            focusZone = showEmojiCategoryBar ? "emojiCats" : "rail";
            selectedIndex = -1;
            return;
        }

        const cols = useGridView ? resultGrid.columns : 1;
        if (delta < 0) {
            if (selectedIndex < cols) {
                // Top row -> climb smoothly up into emoji categories (if visible) or the Mode Bar
                focusZone = showEmojiCategoryBar ? "emojiCats" : "rail";
                selectedIndex = -1;
                return;
            }
            selectedIndex = Math.max(0, selectedIndex - cols);
        } else {
            const curRow = Math.floor(selectedIndex / cols);
            const lastRow = Math.floor((n - 1) / cols);
            if (curRow < lastRow) {
                selectedIndex = Math.min(n - 1, selectedIndex + cols);
            }
        }
        _positionSelected();
    }

    function moveHorizontal(delta: int): void {
        if (focusZone === "rail") {
            cycleMode(delta);
            return;
        }
        if (focusZone === "emojiCats") {
            _lockKeyboardMode();
            LauncherService.stepEmojiCategory(delta);
            return;
        }
        if (useGridView) {
            const n = results.length;
            if (n <= 0) return;
            _lockKeyboardMode();
            const cur = selectedIndex < 0 ? 0 : selectedIndex;
            const next = Math.max(0, Math.min(n - 1, cur + delta));
            selectedIndex = next;
            _positionSelected();
        } else {
            // In single-column list mode with empty query, Left/Right still steps the mode bar
            cycleMode(delta);
        }
    }

    function pageSelection(dir: int): void {
        const n = results.length;
        if (n <= 0) return;
        _lockKeyboardMode();
        if (focusZone === "rail" || focusZone === "emojiCats") {
            if (dir > 0) {
                focusZone = "results";
                selectedIndex = 0;
                _positionSelected();
            }
            return;
        }
        const step = useGridView ? (resultGrid.columns * 2) : 6;
        const next = Math.max(0, Math.min(n - 1, (selectedIndex < 0 ? 0 : selectedIndex) + dir * step));
        selectedIndex = next;
        _positionSelected();
    }

    function activateCurrent(shiftHeld: bool): void {
        if (useCalcPad) {
            if (results.length > 0 && results[0] && results[0].kind === "calc") {
                LauncherService.activate(results[0], shiftHeld);
            }
            return;
        }
        if (focusZone === "rail" || focusZone === "emojiCats") {
            if (results.length > 0) {
                focusZone = "results";
                selectedIndex = 0;
                _positionSelected();
            }
            return;
        }
        if (selectedIndex < 0 || selectedIndex >= results.length) return;
        const item = results[selectedIndex];
        if (item && item.destructive && pendingConfirmId !== item.id) {
            pendingConfirmId = item.id;
            confirmResetTimer.restart();
            return;
        }
        pendingConfirmId = "";
        confirmResetTimer.stop();
        LauncherService.activate(item, shiftHeld);
    }

    function deleteCurrent(): void {
        if (activeMode !== "clipboard" || focusZone !== "results") return;
        if (selectedIndex < 0 || selectedIndex >= results.length) return;
        const item = results[selectedIndex];
        if (item && item.kind === "clipboard" && item.entryId) {
            ClipboardService.deleteEntry(item.entryId);
        }
    }

    function _calcSetExpr(next: string): void {
        queryText = next;
        searchBar.setTextSilently(next);
        refreshResults(next.trim().length > 0);
        searchBar.focusInput();
    }

    function calcInsertToken(tok: string): void {
        _calcSetExpr(queryText + tok);
    }

    function calcBackspace(): void {
        if (queryText.length > 0) {
            _calcSetExpr(queryText.slice(0, queryText.length - 1));
        } else {
            searchBar.focusInput();
        }
    }

    function calcNegate(): void {
        const t = queryText.trim();
        if (t.length === 0) {
            _calcSetExpr("-");
        } else if (t === "-" || /^-[\w.,]+$/.test(t)) {
            _calcSetExpr(t.slice(1));
        } else if (_isNegatedGroup(t)) {
            _calcSetExpr(t.slice(2, t.length - 1));
        } else {
            _calcSetExpr("-(" + t + ")");
        }
    }

    // True for "-( … )" where the first parenthesis closes at the very end
    function _isNegatedGroup(t: string): bool {
        if (!t.startsWith("-(")) return false;
        let depth = 0;
        for (let i = 1; i < t.length; i++) {
            if (t[i] === "(") depth += 1;
            else if (t[i] === ")") depth -= 1;
            if (depth === 0) return i === t.length - 1;
        }
        return false;
    }

    function calcCommitEquals(): void {
        if (results.length > 0 && results[0] && results[0].kind === "calc") {
            const val = results[0].copyValue || results[0].title || "";
            if (val.length > 0) {
                LauncherService._recordCalcHistory(queryText.trim(), val);
                LauncherService.copyText(val, false);
                _calcSetExpr(val);
            }
        } else {
            searchBar.focusInput();
        }
    }

    function _beginOpen(): void {
        if (_firstFrameCommitted) return;
        _firstFrameCommitted = true;
        firstFrameFallback.stop();
        if (!HostConfig.launcherVisible) return;
        openAnim.restart();
        Qt.callLater(() => searchBar.focusInput());
    }

    ParallelAnimation {
        id: openAnim
        NumberAnimation {
            target: root
            property: "animProgress"
            to: 1.0
            duration: 210
            easing.type: Easing.OutQuart
        }
        NumberAnimation {
            target: root
            property: "fadeProgress"
            to: 1.0
            duration: 200
            easing.type: Easing.OutCubic
        }
    }

    ParallelAnimation {
        id: closeAnim
        onFinished: {
            if (!HostConfig.launcherVisible) {
                HostConfig.launcherCloseFinished();
            }
        }
        NumberAnimation {
            target: root
            property: "animProgress"
            to: 0.0
            duration: 165
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "fadeProgress"
            to: 0.0
            duration: 160
            easing.type: Easing.OutQuad
        }
    }

    // Wait for the first real Wayland frame swap so the fade-in starts visibly from opacity 0
    // instead of burning off-screen while the layer surface maps.
    Connections {
        target: surface.Window.window
        enabled: !root._firstFrameCommitted
        function onFrameSwapped() {
            root._beginOpen();
        }
    }

    Timer {
        id: firstFrameFallback
        interval: 45
        repeat: false
        running: true
        onTriggered: root._beginOpen()
    }

    Connections {
        target: HostConfig
        function onLauncherVisibleChanged() {
            if (HostConfig.launcherVisible) {
                closeAnim.stop();
                root.pendingConfirmId = "";
                confirmResetTimer.stop();
                root._pointerMode = false;
                root._lastMouseX = -1;
                root._lastMouseY = -1;
                root.queryText = "";
                root.focusZone = "rail";
                searchBar.setTextSilently("");
                root.refreshResults(false);
                if (root._firstFrameCommitted) {
                    openAnim.restart();
                    Qt.callLater(() => searchBar.focusInput());
                }
            } else {
                root.pendingConfirmId = "";
                confirmResetTimer.stop();
                openAnim.stop();
                closeAnim.restart();
            }
        }
        function onLauncherModeChanged() {
            root.pendingConfirmId = "";
            confirmResetTimer.stop();
            root.wipeConfirmArmed = false;
            wipeConfirmTimer.stop();
            searchDebounce.stop();
            if (root.focusZone === "emojiCats" && root.activeMode !== "emoji") {
                root.focusZone = "rail";
            }
            if (root.activeMode === "clipboard") {
                ClipboardService.refresh();
            } else if (root.activeMode === "emoji") {
                LauncherService.ensureEmojisLoaded();
            } else if (root.activeMode === "wallpaper") {
                WallpaperService.refresh();
            }
            root.refreshResults(root.queryText.trim().length > 0);
        }
    }

    Connections {
        target: LauncherService
        function onCatalogVersionChanged() {
            if (root.activeMode === "apps") {
                root.refreshData();
            }
        }
        function onEmojiCategoryChanged() {
            if (root.activeMode === "emoji") {
                root.refreshResults(root.queryText.trim().length > 0 || root.focusZone === "results");
            }
        }
        function onResultsUpdated(modeId) {
            if (modeId === root.activeMode) {
                root.refreshData();
            }
        }
    }

    HyprlandFocusGrab {
        active: HostConfig.launcherVisible && root._firstFrameCommitted
        windows: [root]
        onCleared: {
            if (HostConfig.launcherVisible && root._firstFrameCommitted) {
                HostConfig.setLauncherVisible(false);
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "workspace" || event.name === "workspacev2") {
                HostConfig.setLauncherVisible(false);
            }
        }
    }

    Component.onCompleted: {
        ClipboardService.panelOpened();
        LauncherService.ensureAppsLoaded();
        if (activeMode === "clipboard") ClipboardService.refresh();
        else if (activeMode === "emoji") LauncherService.ensureEmojisLoaded();
        else if (activeMode === "wallpaper") WallpaperService.refresh();
        focusZone = "rail";
        refreshResults(false);
    }

    Component.onDestruction: {
        ClipboardService.panelClosed();
    }

    GlassSurface {
        id: surface
        x: 0
        y: 0
        width: root.width
        height: root.height
        elevated: true
        shadowSpread: root.shadowSpread
        radius: HostConfig.glassCornerRadius
        animatingGeometry: (root.animProgress > 0.001 && root.animProgress < 0.999)
            || (root.fadeProgress > 0.001 && root.fadeProgress < 0.999)

        opacity: root.fadeProgress
        scale: 0.86 + 0.14 * root.animProgress
        transformOrigin: Item.Center

        // Passive window-level pointer motion gate so stationary cursors never fight keyboard nav
        HoverHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onPointChanged: root._handlePointerMove(point.position.x, point.position.y)
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 8

            // Top Search Input Bar + Tiled Layout Toggle
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                LauncherSearchBar {
                    id: searchBar
                    Layout.fillWidth: true
                    mode: root.activeMode
                    resultCount: root.results.length
                    accentColor: root.activeAccent
                    captureHorizontalArrows: root.focusZone === "rail"
                        || root.focusZone === "emojiCats"
                        || (root.focusZone === "results" && root.useGridView)
                    onQueryEdited: (text) => root.handleQueryEdited(text)
                    onNavigateVertical: (delta) => root.moveVertical(delta)
                    onNavigateHorizontal: (delta) => root.moveHorizontal(delta)
                    onPageNavigate: (dir) => root.pageSelection(dir)
                    onActivateRequested: (shift) => {
                        root._flushSearch();
                        root.activateCurrent(shift);
                    }
                    onCycleModeRequested: (delta) => root.cycleMode(delta)
                    onResetModeRequested: root.setMode("apps", false)
                    onClearRequested: {
                        root.queryText = "";
                        root.focusZone = "rail";
                        searchBar.setTextSilently("");
                        root.refreshResults(false);
                    }
                    onDeleteRequested: root.deleteCurrent()
                    onCloseRequested: {
                        if (root.pendingConfirmId.length > 0 || root.wipeConfirmArmed) {
                            root.pendingConfirmId = "";
                            confirmResetTimer.stop();
                            root.wipeConfirmArmed = false;
                            wipeConfirmTimer.stop();
                        } else {
                            HostConfig.setLauncherVisible(false);
                        }
                    }
                }

                // Context-aware mode view toggle:
                // - Calc: History <-> Scientific Calculator keypad
                // - Apps / Commands: List <-> Tiled Grid
                // - Emoji: Category bar | Wallpaper: Shuffle | Clipboard: Wipe history
                Item {
                    id: layoutToggle
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48
                    opacity: root.modeToggleEnabled ? 1.0 : 0.35

                    scale: (root.modeToggleEnabled && layoutToggleMouse.pressed) ? 0.93 : 1.0
                    Behavior on scale {
                        NumberAnimation { duration: 90; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 15
                        readonly property color btnAccent: (root.activeMode === "clipboard" && root.wipeConfirmArmed)
                            ? Theme.error
                            : root.activeAccent
                        color: (root.modeToggleEnabled && root.modeToggleActive)
                            ? Theme.alpha(btnAccent, Theme.isLight ? 0.22 : 0.26)
                            : ((root.modeToggleEnabled && layoutToggleMouse.containsMouse)
                                ? Theme.glassControlHover
                                : Theme.glassControlFill)

                        Behavior on color {
                            ColorAnimation { duration: 100 }
                        }
                    }

                    Icon {
                        anchors.centerIn: parent
                        icon: root.modeToggleIcon
                        size: 20
                        filled: root.modeToggleEnabled && root.modeToggleActive
                        color: (root.modeToggleEnabled && root.modeToggleActive)
                            ? ((root.activeMode === "clipboard" && root.wipeConfirmArmed) ? Theme.error : root.activeAccent)
                            : Theme.textOnSurfaceVariant
                    }

                    MouseArea {
                        id: layoutToggleMouse
                        anchors.fill: parent
                        enabled: root.modeToggleEnabled
                        hoverEnabled: true
                        cursorShape: root.modeToggleEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (root.activeMode === "calc") {
                                HostConfig.toggleLauncherCalcPad();
                                Qt.callLater(() => searchBar.focusInput());
                            } else if (root.activeMode === "emoji") {
                                root._animateEmojiBar = true;
                                emojiBarAnimTimer.restart();
                                HostConfig.toggleLauncherEmojiCategories();
                                if (!HostConfig.launcherEmojiCategories && root.focusZone === "emojiCats") {
                                    root.focusZone = "rail";
                                }
                                Qt.callLater(() => searchBar.focusInput());
                            } else if (root.activeMode === "wallpaper") {
                                WallpaperService.shuffle();
                                Qt.callLater(() => searchBar.focusInput());
                            } else if (root.activeMode === "clipboard") {
                                if (!root.wipeConfirmArmed) {
                                    root.wipeConfirmArmed = true;
                                    wipeConfirmTimer.restart();
                                } else {
                                    root.wipeConfirmArmed = false;
                                    wipeConfirmTimer.stop();
                                    ClipboardService.wipeAll();
                                }
                                Qt.callLater(() => searchBar.focusInput());
                            } else {
                                HostConfig.toggleLauncherLayout();
                                Qt.callLater(() => {
                                    root._positionSelected();
                                    searchBar.focusInput();
                                });
                            }
                        }
                    }
                }
            }

            // Continuous matugen spectrum divider & mode switcher right below the search bar
            LauncherModeRail {
                Layout.fillWidth: true
                mode: root.activeMode
                focused: root.focusZone === "rail"
                allowHover: root._pointerMode
                onModeSelected: (modeId) => {
                    root.focusZone = "rail";
                    root.setMode(modeId, false);
                }
            }

            // Toggleable continuous full-width emoji category strip (all 9 sections fit with zero scrolling)
            Item {
                id: emojiCatWrap
                Layout.fillWidth: true
                Layout.preferredHeight: root.showEmojiCategoryBar ? 30 : 0
                visible: Layout.preferredHeight > 1
                opacity: root.showEmojiCategoryBar ? 1.0 : 0.0
                clip: true

                Behavior on Layout.preferredHeight {
                    enabled: root._animateEmojiBar
                    NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                }
                Behavior on opacity {
                    enabled: root._animateEmojiBar
                    NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 10
                    color: Theme.glassWellFill

                    Item {
                        id: emojiCatRow
                        anchors.fill: parent
                        anchors.leftMargin: 3
                        anchors.rightMargin: 3

                        Repeater {
                            model: LauncherService.emojiCategories

                            delegate: Item {
                                id: catTab
                                required property var modelData
                                required property int index
                                readonly property bool isCatActive: LauncherService.emojiCategory === modelData.id
                                readonly property bool isCatFocused: isCatActive && root.focusZone === "emojiCats"
                                readonly property bool isCatHovered: root._pointerMode && catMouse.containsMouse
                                readonly property int catX: Math.round(index * emojiCatRow.width / LauncherService.emojiCategories.length)
                                readonly property int catNextX: Math.round((index + 1) * emojiCatRow.width / LauncherService.emojiCategories.length)

                                x: catX
                                y: 0
                                width: Math.max(1, catNextX - catX)
                                height: emojiCatRow.height

                                // Active / focused / hover highlight
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.topMargin: 3
                                    anchors.bottomMargin: 3
                                    anchors.leftMargin: 1
                                    anchors.rightMargin: 1
                                    radius: 7
                                    color: catTab.isCatFocused
                                        ? Theme.alpha(root.activeAccent, Theme.isLight ? 0.26 : 0.30)
                                        : (catTab.isCatActive
                                            ? Theme.alpha(root.activeAccent, Theme.isLight ? 0.13 : 0.16)
                                            : (catTab.isCatHovered ? Theme.glassWellHover : "transparent"))

                                    Behavior on color { ColorAnimation { duration: 90 } }
                                }

                                // Crisp bottom bar on active category
                                Rectangle {
                                    visible: catTab.isCatActive
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 2
                                    width: Math.max(16, catTab.width - 14)
                                    height: 2
                                    radius: 1
                                    color: root.activeAccent
                                    opacity: catTab.isCatFocused ? 1.0 : 0.72
                                }

                                Row {
                                    id: catContent
                                    anchors.centerIn: parent
                                    spacing: 3

                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        icon: catTab.modelData.icon
                                        size: 12
                                        filled: catTab.isCatActive
                                        color: catTab.isCatActive
                                            ? root.activeAccent
                                            : Theme.alpha(Theme.textOnSurfaceVariant, catTab.isCatHovered ? 0.90 : 0.62)
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: catTab.modelData.label
                                        color: catTab.isCatActive
                                            ? Theme.textOnSurface
                                            : Theme.alpha(Theme.textOnSurfaceVariant, catTab.isCatHovered ? 0.92 : 0.68)
                                        font.family: Constants.fontSans
                                        font.pixelSize: Constants.fontSizeXs - 2
                                        font.weight: catTab.isCatActive ? Font.DemiBold : Font.Medium
                                    }
                                }

                                MouseArea {
                                    id: catMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.focusZone = "emojiCats";
                                        const hadQuery = root.queryText.length > 0;
                                        if (hadQuery) {
                                            searchDebounce.stop();
                                            root.queryText = "";
                                            searchBar.setTextSilently("");
                                        }
                                        if (LauncherService.emojiCategory !== catTab.modelData.id) {
                                            LauncherService.setEmojiCategory(catTab.modelData.id);
                                        } else if (hadQuery) {
                                            root.refreshResults(false);
                                        }
                                        searchBar.focusInput();
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Virtualized Results Viewport (ListView, GridView, or Scientific Calculator Pad)
            ClippingRectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: Theme.glassWellFill

                Loader {
                    id: calcPadLoader
                    anchors.fill: parent
                    active: root.useCalcPad
                    visible: active
                    sourceComponent: Component {
                        LauncherCalcPad {
                            expression: root.queryText
                            liveResult: root.calcLiveResult
                            accentColor: root.activeAccent
                            onInsertToken: (tok) => root.calcInsertToken(tok)
                            onBackspaceRequested: root.calcBackspace()
                            onClearRequested: root._calcSetExpr("")
                            onNegateRequested: root.calcNegate()
                            onCommitEqualsRequested: root.calcCommitEquals()
                            onCopyResultRequested: (autoPaste) => root.activateCurrent(autoPaste)
                        }
                    }
                }

                ListView {
                    id: resultList
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    keyNavigationEnabled: false
                    cacheBuffer: 220
                    model: (root._rowsAttached && !root.useCalcPad && !root.useGridView) ? resultModel : null
                    visible: !root.useCalcPad && !root.useGridView && root.results.length > 0

                    delegate: LauncherResultRow {
                        required property var modelData
                        required property int index
                        width: ListView.view ? ListView.view.width : 0
                        itemData: modelData
                        selected: root.focusZone === "results" && index === root.selectedIndex
                        confirming: Boolean(modelData && modelData.id && root.pendingConfirmId === modelData.id)
                        allowHover: root._pointerMode
                        animateIcon: !root._updatingRows
                        accentColor: root.activeAccent
                        onHovered: {
                            if (root._pointerMode) {
                                root.focusZone = "results";
                                if (root.selectedIndex !== index) root.selectedIndex = index;
                            }
                        }
                        onActivated: (shiftHeld) => {
                            root.focusZone = "results";
                            root.selectedIndex = index;
                            root.activateCurrent(shiftHeld);
                        }
                        onDeleted: {
                            if (modelData && modelData.entryId) {
                                ClipboardService.deleteEntry(modelData.entryId);
                            }
                        }
                    }
                }

                GridView {
                    id: resultGrid
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    keyNavigationEnabled: false
                    cacheBuffer: 220
                    readonly property int columns: root.activeMode === "wallpaper"
                        ? 3
                        : (root.activeMode === "emoji" ? 6 : 4)
                    cellWidth: Math.floor(width / columns)
                    cellHeight: root.activeMode === "wallpaper"
                        ? 124
                        : (root.activeMode === "emoji" ? 82 : 102)
                    model: (root._rowsAttached && !root.useCalcPad && root.useGridView) ? resultModel : null
                    visible: !root.useCalcPad && root.useGridView && root.results.length > 0

                    delegate: LauncherResultTile {
                        required property var modelData
                        required property int index
                        width: resultGrid.cellWidth
                        height: resultGrid.cellHeight
                        itemData: modelData
                        selected: root.focusZone === "results" && index === root.selectedIndex
                        confirming: Boolean(modelData && modelData.id && root.pendingConfirmId === modelData.id)
                        allowHover: root._pointerMode
                        animateIcon: !root._updatingRows
                        accentColor: root.activeAccent
                        onHovered: {
                            if (root._pointerMode) {
                                root.focusZone = "results";
                                if (root.selectedIndex !== index) root.selectedIndex = index;
                            }
                        }
                        onActivated: (shiftHeld) => {
                            root.focusZone = "results";
                            root.selectedIndex = index;
                            root.activateCurrent(shiftHeld);
                        }
                    }
                }

                // Empty state: nothing found, or still loading
                Column {
                    anchors.centerIn: parent
                    spacing: 8
                    visible: !root.useCalcPad && root.results.length === 0

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 44
                        height: 44
                        radius: 22
                        color: Theme.alpha(root.activeAccent, Theme.isLight ? 0.16 : 0.20)

                        Icon {
                            anchors.centerIn: parent
                            icon: LauncherService.modeMeta(root.activeMode).icon
                            size: 22
                            filled: root.activeMode !== "apps"
                            color: root.activeAccent
                        }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: {
                            if (root.activeMode === "apps") {
                                return root.queryText.trim().length > 0 ? "No matching applications" : "No applications found";
                            }
                            if (root.activeMode === "calc") {
                                return root.queryText.trim().length > 0 ? "Invalid expression" : "History Empty";
                            }
                            if (root.activeMode === "emoji") {
                                if (!LauncherService._emojisLoaded) return "Loading emoji…";
                                if (root.queryText.trim().length === 0 && LauncherService.emojiCategory === "recent") {
                                    return "No recent emoji yet";
                                }
                                return "No matching emoji";
                            }
                            if (root.activeMode === "clipboard") {
                                if (!ClipboardService.available) return "cliphist not installed";
                                if (ClipboardService.loading) return "Loading clipboard…";
                                return root.queryText.trim().length > 0 ? "No matching items" : "Clipboard Empty";
                            }
                            if (root.activeMode === "wallpaper") {
                                return WallpaperService.scanning ? "Scanning wallpapers…" : "No matching wallpapers";
                            }
                            if (root.activeMode === "commands") {
                                return "No matching commands";
                            }
                            return "No results";
                        }
                        color: Theme.textOnSurface
                        font.family: Constants.fontSans
                        font.pixelSize: Constants.fontSizeSm
                        font.weight: Font.DemiBold
                    }

                    GlassButton {
                        visible: root.activeMode === "clipboard"
                            && ClipboardService.available
                            && !ClipboardService.watcherRunning
                            && !ClipboardService.loading
                        anchors.horizontalCenter: parent.horizontalCenter
                        icon: "play_arrow"
                        label: "Start Clipboard Watcher"
                        active: true
                        implicitHeight: 32
                        onClicked: ClipboardService.startWatchers()
                    }
                }
            }
        }
    }
}
