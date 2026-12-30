pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
    id: root

    readonly property var persistentIds: [1, 2, 3, 4, 5, 6]
    readonly property var defaultNames: ["one", "two", "three", "four", "five", "six"]
    readonly property var _browserClassRe: /vivaldi|firefox|librewolf|zen|chromium|chrome|brave|opera|floorp|waterfox|epiphany|qutebrowser|helium|thorium|edge/i

    property bool specialActive: false
    property bool _specialKnown: false      // specialActive has been read once; events keep it current from then on
    property int _rev: 0
    property var _attentionIds: ({})
    property var _windowCache: ({})
    property var _lastLeftMs: ({})
    property var _mruAddresses: []          // Normalized addresses (no 0x), index 0 = most recently focused
    property int _prevFocusedWsId: -1

    function _normAddr(addr: string): string {
        if (!addr) return "";
        return String(addr).trim().replace(/^0x/i, "").toLowerCase();
    }

    function _isBrowserClass(wmClass: string): bool {
        return Boolean(wmClass && _browserClassRe.test(wmClass));
    }

    function _resolveWorkspaceId(token: string): int {
        if (!token) return -1;
        const s = String(token).trim();
        if (s.length === 0 || s.startsWith("special")) return -1;
        const n = Number(s);
        if (!isNaN(n) && Math.floor(n) === n && n > 0) return n;

        const rawList = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        for (let i = 0; i < rawList.length; i++) {
            const ws = rawList[i];
            if (ws && ws.name === s) return ws.id;
        }
        const idx = defaultNames.indexOf(s);
        return idx >= 0 ? persistentIds[idx] : -1;
    }

    function _syncToplevelCache(): void {
        const list = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        const next = Object.assign({}, _windowCache);
        const live = {};

        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (!t) continue;
            const ipc = t.lastIpcObject || null;
            const addr = _normAddr(t.address || (ipc ? ipc.address : ""));
            if (!addr) continue;
            live[addr] = true;

            const wsId = (t.workspace && t.workspace.id > 0)
                ? t.workspace.id
                : (ipc && ipc.workspace && ipc.workspace.id > 0 ? Number(ipc.workspace.id) : -1);
            const wmClass = (ipc && (ipc.class || ipc.initialClass))
                ? String(ipc.class || ipc.initialClass)
                : (next[addr] ? next[addr].wmClass : "");
            const title = (t.title !== undefined && t.title !== null && String(t.title).length > 0)
                ? String(t.title)
                : (ipc && ipc.title ? String(ipc.title) : (next[addr] ? next[addr].title : ""));

            next[addr] = { wsId: wsId, wmClass: wmClass, title: title };
        }

        // Prune closed windows once toplevels list is populated
        if (list.length > 0) {
            const keys = Object.keys(next);
            for (let i = 0; i < keys.length; i++) {
                if (!live[keys[i]]) delete next[keys[i]];
            }
            // Only windows focused since startup are ranked; the switcher orders the rest by focusHistoryID
            _mruAddresses = _mruAddresses.filter(a => Boolean(live[a]));
        }
        _windowCache = next;
    }

    function _touchMru(normAddr: string): void {
        if (!normAddr) return;
        const filtered = _mruAddresses.filter(a => a !== normAddr);
        filtered.unshift(normAddr);
        _mruAddresses = filtered;
    }

    function mruRank(address: string): int {
        const norm = _normAddr(address);
        if (!norm) return 9999;
        const idx = _mruAddresses.indexOf(norm);
        return idx >= 0 ? idx : 9999;
    }

    function _lookupWindow(normAddr: string): var {
        if (!normAddr) return null;
        const cached = _windowCache[normAddr] || null;
        if (cached && cached.wsId > 0 && cached.wmClass.length > 0) return cached;

        const list = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        for (let i = 0; i < list.length; i++) {
            const t = list[i];
            if (!t) continue;
            const ipc = t.lastIpcObject || null;
            const addr = _normAddr(t.address || (ipc ? ipc.address : ""));
            if (addr === normAddr) {
                const wsId = (t.workspace && t.workspace.id > 0)
                    ? t.workspace.id
                    : (ipc && ipc.workspace && ipc.workspace.id > 0
                        ? Number(ipc.workspace.id)
                        : (cached ? cached.wsId : -1));
                const wmClass = (ipc && (ipc.class || ipc.initialClass))
                    ? String(ipc.class || ipc.initialClass)
                    : (cached ? cached.wmClass : "");
                const title = (cached && cached.title && cached.title.length > 0)
                    ? cached.title
                    : ((t.title !== undefined && t.title !== null && String(t.title).length > 0)
                        ? String(t.title)
                        : (ipc && ipc.title ? String(ipc.title) : ""));
                const entry = { wsId: wsId, wmClass: wmClass, title: title };
                _windowCache[normAddr] = entry;
                return entry;
            }
        }
        return cached;
    }

    function _markAttention(wsId: int): void {
        if (wsId <= 0 || wsId === focusedWorkspaceId) return;
        if (persistentIds.indexOf(wsId) < 0) return;
        if (_attentionIds[wsId]) return;
        const next = Object.assign({}, _attentionIds);
        next[wsId] = true;
        _attentionIds = next;
        _rev++;
    }

    function _clearAttention(wsId: int): void {
        if (!_attentionIds[wsId]) return;
        const next = Object.assign({}, _attentionIds);
        delete next[wsId];
        _attentionIds = next;
        _rev++;
    }

    Component.onCompleted: {
        _prevFocusedWsId = focusedWorkspaceId;
        Hyprland.refreshToplevels();
        _syncToplevelCache();
        // After a config reload the monitor data is old, so ask again. On a cold start it is on its way.
        if (Hyprland.focusedMonitor) Hyprland.refreshMonitors();
    }

    // Hyprland only reports scratchpad changes, so one that was already open has to be read once
    function _initSpecial(): void {
        if (_specialKnown) return;
        const mon = Hyprland.focusedMonitor;
        const ws = mon && mon.lastIpcObject ? mon.lastIpcObject.specialWorkspace : null;
        if (!ws) return;
        _specialKnown = true;
        specialActive = Boolean(ws.name);
    }

    Connections {
        target: Hyprland.focusedMonitor

        function onLastIpcObjectChanged() {
            root._initSpecial();
        }
    }

    readonly property int focusedWorkspaceId: {
        const ws = Hyprland.focusedWorkspace;
        return (ws && ws.id > 0) ? ws.id : 1;
    }

    readonly property var workspaceStates: {
        void _rev;
        const rawList = Hyprland.workspaces ? Hyprland.workspaces.values : [];
        const byId = {};
        for (let i = 0; i < rawList.length; i++) {
            const ws = rawList[i];
            if (ws) byId[ws.id] = ws;
        }

        const result = [];
        for (let i = 0; i < persistentIds.length; i++) {
            const id = persistentIds[i];
            const ws = byId[id] || null;
            const winCount = ws
                ? ((ws.toplevels && ws.toplevels.values && ws.toplevels.values.length > 0)
                    ? ws.toplevels.values.length
                    : (ws.lastIpcObject && ws.lastIpcObject.windows ? Number(ws.lastIpcObject.windows) : 0))
                : 0;
            const isActive = id === focusedWorkspaceId;
            const isUrgent = !isActive && winCount > 0 && (Boolean(ws && ws.urgent) || Boolean(_attentionIds[id]));

            result.push({
                id: id,
                occupied: winCount > 0,
                urgent: isUrgent
            });
        }
        return result;
    }

    Connections {
        target: Hyprland

        function onFocusedMonitorChanged() {
            root._initSpecial();
        }

        function onRawEvent(event) {
            const name = event.name;
            const data = event.data || "";

            if (name === "activewindowv2") {
                const addr = root._normAddr(data);
                if (addr) root._touchMru(addr);
            } else if (name === "activespecial" || name === "activespecialv2") {
                const parts = data.split(",");
                root._specialKnown = true;
                root.specialActive = parts.length > 0 && parts[0].trim().length > 0;
            } else if (name === "urgent") {
                const addr = root._normAddr(data);
                const win = root._lookupWindow(addr);
                if (win && win.wsId > 0) {
                    root._markAttention(win.wsId);
                }
            } else if (name === "openwindow") {
                // Format: WINDOWADDRESS,WORKSPACENAME,WINDOWCLASS,WINDOWTITLE
                const p1 = data.indexOf(",");
                const p2 = p1 >= 0 ? data.indexOf(",", p1 + 1) : -1;
                const p3 = p2 >= 0 ? data.indexOf(",", p2 + 1) : -1;
                if (p1 >= 0 && p2 >= 0 && p3 >= 0) {
                    const addr = root._normAddr(data.slice(0, p1));
                    const wsId = root._resolveWorkspaceId(data.slice(p1 + 1, p2));
                    const wmClass = data.slice(p2 + 1, p3);
                    const title = data.slice(p3 + 1);
                    if (addr) {
                        root._windowCache[addr] = { wsId: wsId, wmClass: wmClass, title: title };
                    }
                    if (wsId > 0) {
                        root._markAttention(wsId);
                    }
                }
            } else if (name === "movewindowv2") {
                // Format: WINDOWADDRESS,WORKSPACEID,WORKSPACENAME
                const parts = data.split(",");
                if (parts.length >= 2) {
                    const addr = root._normAddr(parts[0]);
                    const wsId = root._resolveWorkspaceId(parts[1]);
                    const existing = root._lookupWindow(addr);
                    if (addr) {
                        root._windowCache[addr] = {
                            wsId: wsId,
                            wmClass: existing ? existing.wmClass : "",
                            title: existing ? existing.title : ""
                        };
                    }
                    if (wsId > 0) {
                        root._markAttention(wsId);
                    }
                }
            } else if (name === "closewindow") {
                const addr = root._normAddr(data);
                if (addr && root._windowCache[addr]) {
                    delete root._windowCache[addr];
                }
                if (addr && root._mruAddresses.length > 0) {
                    root._mruAddresses = root._mruAddresses.filter(a => a !== addr);
                }
            } else if (name === "windowtitlev2") {
                // Format: WINDOWADDRESS,WINDOWTITLE
                const comma = data.indexOf(",");
                if (comma >= 0) {
                    const addr = root._normAddr(data.slice(0, comma));
                    const newTitle = data.slice(comma + 1);
                    const win = root._lookupWindow(addr);
                    if (win && win.wsId > 0 && root._isBrowserClass(win.wmClass)) {
                        const prevTitle = win.title;
                        win.title = newTitle;
                        const leftAt = root._lastLeftMs[win.wsId] || 0;
                        const recentlyLeft = (Date.now() - leftAt) < 500;
                        if (!recentlyLeft && newTitle.length > 0 && prevTitle !== undefined && newTitle !== prevTitle) {
                            root._markAttention(win.wsId);
                        }
                    } else if (win) {
                        win.title = newTitle;
                    }
                }
            } else if (name === "workspace" || name === "workspacev2") {
                const parts = data.split(",");
                const wsId = root._resolveWorkspaceId(parts[0]);
                if (wsId > 0) {
                    root._clearAttention(wsId);
                }
            }

            if (name === "openwindow"
                || name === "closewindow"
                || name === "movewindow"
                || name === "movewindowv2"
                || name === "workspace"
                || name === "workspacev2"
                || name === "createworkspace"
                || name === "destroyworkspace"
                || name === "urgent") {
                Hyprland.refreshWorkspaces();
                if (name === "openwindow" || name === "closewindow" || name === "movewindow" || name === "movewindowv2" || name === "urgent") {
                    Hyprland.refreshToplevels();
                }
                root._rev++;
            }
        }

        function onFocusedWorkspaceChanged() {
            const prev = root._prevFocusedWsId;
            const cur = root.focusedWorkspaceId;
            if (prev > 0 && prev !== cur) {
                root._lastLeftMs[prev] = Date.now();
            }
            root._prevFocusedWsId = cur;
            root._clearAttention(cur);
            root._rev++;
        }
    }

    Connections {
        target: Hyprland.workspaces
        function onValuesChanged() {
            root._rev++;
        }
    }

    Connections {
        target: Hyprland.toplevels
        function onValuesChanged() {
            root._syncToplevelCache();
            root._rev++;
        }
    }

    function switchWorkspace(id: int): void {
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })");
        } else {
            Hyprland.dispatch("workspace " + id);
        }
    }

    function toggleSpecial(): void {
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.workspace.toggle_special('magic')");
        } else {
            Hyprland.dispatch("togglespecialworkspace magic");
        }
    }

    function focusWindow(address: string, targetIsSpecial: bool): void {
        const norm = _normAddr(address);
        if (!norm) return;
        const fullAddr = "0x" + norm;
        if (!targetIsSpecial && specialActive) {
            toggleSpecial();
        }
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + fullAddr + "' })");
        } else {
            Hyprland.dispatch("focuswindow address:" + fullAddr);
        }
        _touchMru(norm);
    }
}
