pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../config"

Singleton {
    id: root

    property bool open: false
    property var windows: []
    property int selectedIndex: 0

    readonly property int count: windows.length
    readonly property var selectedWindow: (selectedIndex >= 0 && selectedIndex < windows.length)
        ? windows[selectedIndex]
        : null

    function _resolveIcon(raw: string): string {
        if (!raw) return "";
        const s = String(raw).trim();
        if (s.length === 0) return "";
        if (s.startsWith("file://") || s.startsWith("image://") || s.startsWith("qrc:/")) return s;
        if (s.startsWith("/")) return "file://" + s;
        const p = Quickshell.iconPath(s, true);
        return p ? p : "";
    }

    function _desktopMeta(appClass: string, initialClass: string): var {
        const candidates = [appClass, initialClass];
        for (let i = 0; i < candidates.length; i++) {
            const c = (candidates[i] || "").trim();
            if (c.length === 0) continue;

            if (DesktopEntries && DesktopEntries.heuristicLookup) {
                const entry = DesktopEntries.heuristicLookup(c);
                if (entry) {
                    return {
                        label: (entry.name && entry.name.length > 0) ? entry.name : c,
                        icon: entry.icon ? _resolveIcon(entry.icon) : ""
                    };
                }
            }
            // Fallback direct icon-theme probe
            const directIcon = _resolveIcon(c.toLowerCase());
            if (directIcon.length > 0) {
                return { label: _prettifyClass(c), icon: directIcon };
            }
        }
        return { label: _prettifyClass(appClass || initialClass || "Window"), icon: "" };
    }

    function _prettifyClass(raw: string): string {
        if (!raw) return "Window";
        let s = String(raw).trim();
        // Reverse-DNS class (e.g. com.t3tools.T3Code -> T3Code)
        if (s.indexOf(".") > 0) {
            const parts = s.split(".");
            s = parts[parts.length - 1] || s;
        }
        s = s.replace(/-stable$|-bin$|-wayland$/i, "");
        if (s.length === 0) return "Window";
        return s.charAt(0).toUpperCase() + s.slice(1);
    }

    function _buildWindowSnapshot(): var {
        const list = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        const out = [];

        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (!t) continue;
            const ipc = t.lastIpcObject || {};
            if (ipc.mapped === false || ipc.hidden === true) continue;

            const normAddr = HyprlandService._normAddr(t.address || ipc.address || "");
            if (!normAddr) continue;

            const wsObj = ipc.workspace || null;
            const wsName = (t.workspace && t.workspace.name)
                ? String(t.workspace.name)
                : (wsObj && wsObj.name ? String(wsObj.name) : "");
            const wsId = (t.workspace && t.workspace.id > 0)
                ? Number(t.workspace.id)
                : (wsObj && wsObj.id !== undefined && wsObj.id !== null && Number(wsObj.id) > 0
                    ? Number(wsObj.id)
                    : -1);
            const isSpecial = wsName.startsWith("special:") || (wsObj && wsObj.type === "special");

            let wsBadge = "";
            if (isSpecial) {
                const sub = wsName.startsWith("special:") ? wsName.slice(8) : "magic";
                wsBadge = sub.length > 0 ? (sub.charAt(0).toUpperCase() + sub.slice(1)) : "Special";
            } else if (wsId > 0) {
                wsBadge = String(wsId);
            } else {
                wsBadge = wsName;
            }

            const appClass = String(ipc.class || ipc.initialClass || (t.wayland ? t.wayland.appId : "") || "");
            const initialClass = String(ipc.initialClass || "");
            const meta = _desktopMeta(appClass, initialClass);
            const title = (t.title && String(t.title).trim().length > 0)
                ? String(t.title).trim()
                : (ipc.title && String(ipc.title).trim().length > 0 ? String(ipc.title).trim() : meta.label);

            const mru = HyprlandService.mruRank(normAddr);
            const fh = (ipc.focusHistoryID !== undefined && ipc.focusHistoryID !== null)
                ? Number(ipc.focusHistoryID)
                : 9999;

            out.push({
                address: "0x" + normAddr,
                normAddr: normAddr,
                title: title,
                iconSource: meta.icon,
                wsBadge: wsBadge,
                isSpecial: isSpecial,
                mruRank: mru,
                focusHistoryID: fh,
                wayland: t.wayland || null
            });
        }

        // Sort in MRU order across all workspaces (live activewindowv2 rank first, focusHistoryID tiebreaker)
        out.sort((a, b) => {
            if (a.mruRank !== b.mruRank) return a.mruRank - b.mruRank;
            if (a.focusHistoryID !== b.focusHistoryID) return a.focusHistoryID - b.focusHistoryID;
            return a.address < b.address ? -1 : 1;
        });

        return out;
    }

    readonly property string _panelNamespace: Constants.glassNamespacePrefix + "switcher"
    property var _pendingFocus: null       // Committed window, until Hyprland reports the panel closed

    // Hyprland refuses to focus a window while the panel's exclusive-keyboard layer is mapped, and the
    // panel is still mapped at commit time. The first request already switches workspace; the repeat
    // when the layer closes is the one that focuses the window.
    function _requestFocus(target: var): void {
        HyprlandService.focusWindow(target.address, target.isSpecial);
        _pendingFocus = target;
        pendingFocusTimer.restart();
    }

    // Drops the repeat when no panel was mapped (fast tap), so it cannot steal focus later
    Timer {
        id: pendingFocusTimer
        interval: 250
        onTriggered: root._pendingFocus = null
    }

    // One Alt release reaches us twice: from the panel's key events and from the Hyprland bind. Tab presses
    // made before the panel has the keyboard arrive only through the bind, later ones only through the
    // panel, so commit once both channels have caught up. The timer covers a release only one of them saw.
    property bool _openedByBind: false
    property bool _panelReleased: false
    property bool _bindReleased: false

    function altReleased(fromPanel: bool): void {
        if (!open) return;
        if (fromPanel) _panelReleased = true;
        else _bindReleased = true;
        if (_panelReleased && (_bindReleased || !_openedByBind)) commit();
        else releaseTimer.restart();
    }

    Timer {
        id: releaseTimer
        interval: 25
        onTriggered: root.commit()
    }

    // Asking Hyprland for a thumbnail of a window that has just closed kills the whole shell: it never creates
    // the frame, and Quickshell then destroys an object Hyprland does not know. Windows often close in groups,
    // so no new thumbnail starts until none has closed for a moment (SwitcherPanel paces them as well).
    readonly property bool holdCaptures: closeTimer.running

    Timer {
        id: closeTimer
        interval: 150
    }

    // A close is reported here and as a Hyprland event (below), in either order
    Connections {
        target: ToplevelManager.toplevels

        function onObjectRemovedPre() {
            closeTimer.restart();
        }
    }

    function _close(): void {
        releaseTimer.stop();
        open = false;
        _openedByBind = false;
        _panelReleased = false;
        _bindReleased = false;
        windows = [];
        selectedIndex = 0;
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            const name = event.name;
            if (name === "custom") {
                // Sent by the ALT + Tab binds in hypr/keybinds.lua
                if (event.data === "qs-switcher:next") {
                    const wasOpen = root.open;
                    if (root.next() && !wasOpen) root._openedByBind = true;
                } else if (event.data === "qs-switcher:release") {
                    root.altReleased(false);
                }
            } else if (name === "closelayer") {
                const pending = root._pendingFocus;
                if (!pending || event.data !== root._panelNamespace) return;
                root._pendingFocus = null;
                HyprlandService.focusWindow(pending.address, pending.isSpecial);
            } else if (name === "closewindow") {
                closeTimer.restart();
                if (!root.open) return;
                // Keep open snapshot clean if a window closes mid-hold
                const closedNorm = HyprlandService._normAddr(event.data || "");
                if (!closedNorm) return;
                const idx = root.windows.findIndex(w => w.normAddr === closedNorm);
                if (idx >= 0) root._removeAt(idx);
            }
        }
    }

    // False on an empty workspace. Just after a commit the target counts as focused although Hyprland
    // has not focused it yet, so quick repeated Alt+Tabs still go back and forth.
    readonly property bool _windowFocused: ToplevelManager.activeToplevel !== null || pendingFocusTimer.running

    function step(delta: int): bool {
        const dir = delta < 0 ? -1 : 1;

        if (!open) {
            // Our own panels take the keyboard from the window behind them
            const fromWindow = _windowFocused && !HostConfig.launcherVisible && !HostConfig.homeVisible
                && HostConfig.activePopover.length === 0;
            HostConfig.closePopovers();
            HostConfig.homeVisible = false;
            HostConfig.launcherVisible = false;

            Hyprland.refreshToplevels();
            const snap = _buildWindowSnapshot();
            if (snap.length === 0) {
                windows = [];
                selectedIndex = 0;
                return false;
            }
            windows = snap;
            if (snap.length === 1) {
                selectedIndex = 0;
            } else {
                // From a window go to the previous one; with nothing focused go to the most recent one
                selectedIndex = dir > 0 ? (fromWindow ? 1 : 0) : (snap.length - 1);
            }
            open = true;
            return true;
        }

        if (windows.length <= 1) return true;
        selectedIndex = (selectedIndex + dir + windows.length) % windows.length;
        return true;
    }

    function next(): bool {
        return step(1);
    }

    function prev(): bool {
        return step(-1);
    }

    function selectIndex(idx: int): void {
        if (!open || idx < 0 || idx >= windows.length) return;
        selectedIndex = idx;
    }

    function commit(): bool {
        if (!open) return false;
        const target = selectedWindow;
        _close();

        if (!target) return false;
        _requestFocus(target);
        return true;
    }

    function cancel(): bool {
        if (!open) return false;
        _close();
        return true;
    }

    function closeAt(idx: int): void {
        if (!open || idx < 0 || idx >= windows.length) return;
        const target = windows[idx];
        if (target && target.wayland) {
            try { target.wayland.close(); } catch (e) {}
        }
        _removeAt(idx);
    }

    // Drops one window from the open list and keeps the same window selected
    function _removeAt(idx: int): void {
        const nextList = windows.slice();
        nextList.splice(idx, 1);
        windows = nextList;
        if (nextList.length === 0) {
            _close();
        } else if (idx < selectedIndex || selectedIndex >= nextList.length) {
            selectedIndex--;
        }
    }
}
