pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Notifications
import "../config"

// Notification daemon & store.
Singleton {
    id: root

    readonly property int maxVisibleToasts: 4
    readonly property int maxHistory: 50
    readonly property int defaultTimeoutMs: 5000
    readonly property int exitAnimMs: 120

    // Survives a hot reload only: a new shell process always starts with DND off and no history.
    // Quickshell restores it before re-emitting the previous generation's notifications.
    PersistentProperties {
        id: persist
        reloadableId: "notificationStore"

        property bool dnd: false
        property string historyState: "{}"        // JSON: uid -> [timestampMs, unread]

        onReloaded: root._restoredState = JSON.parse(historyState)
    }
    property var _restoredState: ({})

    property alias dnd: persist.dnd
    property int unreadCount: 0
    property string highestUnreadUrgency: ""      // "" | "low" | "normal" | "critical"
    readonly property bool hasCriticalUnread: highestUnreadUrgency === "critical"
    readonly property bool serverEnabled: HostConfig.enableNotificationServer

    // Live ListModels so per-item updates never recreate sibling delegates
    ListModel {
        id: toastModel
    }
    ListModel {
        id: historyModel
    }
    readonly property alias toasts: toastModel
    readonly property alias history: historyModel
    readonly property bool hasToasts: toastModel.count > 0
    readonly property int toastCount: toastModel.count
    readonly property int historyCount: historyModel.count
    property bool hasRunningTimer: false
    property bool hasPersistentToast: false

    // Non-primitive metadata & live Notification handles indexed by uid
    // uid -> { notification, actions: [{ identifier, text, actionObj }], defaultAction, urgency, resident, transient,
    //          timeoutMs, expiresAt, remainingMs, hovered, closing, removeAt, historyClosing, historyRemoveAt,
    //          timestampMs, unread, rev }
    property var _records: ({})
    property var _changedUids: ({})
    property int _uidSeq: 0

    readonly property string bellIcon: dnd ? "notifications_off" : "notifications"

    function _recomputeUnreadState(): void {
        let total = 0;
        let rank = 0; // 0: none, 1: low, 2: normal, 3: critical
        const saved = {};
        const keys = Object.keys(_records);
        for (let i = 0; i < keys.length; i++) {
            const rec = _records[keys[i]];
            if (rec && rec.notification) saved[keys[i]] = [rec.timestampMs, rec.unread];
            if (!rec || !rec.unread) continue;
            total++;
            if (rec.urgency === "critical") {
                rank = 3;
            } else if (rec.urgency === "low") {
                if (rank < 1) rank = 1;
            } else {
                if (rank < 2) rank = 2;
            }
        }
        unreadCount = total;
        highestUnreadUrgency = rank === 3 ? "critical" : (rank === 2 ? "normal" : (rank === 1 ? "low" : ""));
        persist.historyState = JSON.stringify(saved);
    }

    // Gated NotificationServer — zero D-Bus registration while enableNotificationServer is false
    Loader {
        id: serverLoader
        active: HostConfig.enableNotificationServer
        sourceComponent: Component {
            NotificationServer {
                keepOnReload: true
                persistenceSupported: true
                bodySupported: true
                bodyMarkupSupported: true
                bodyHyperlinksSupported: false
                bodyImagesSupported: false
                actionsSupported: true
                actionIconsSupported: false
                imageSupported: true
                inlineReplySupported: true

                onNotification: (notification) => {
                    root._handleIncoming(notification);
                }
            }
        }
    }

    // Single shared lifecycle timer for active toasts (0 timers running at idle)
    Timer {
        id: lifecycleTimer
        repeat: false
        onTriggered: root._tickLifecycle()
    }

    function _findIndex(model, uid: string): int {
        for (let i = 0; i < model.count; i++) {
            if (model.get(i).uid === uid) return i;
        }
        return -1;
    }

    // Forget a record that left both models, telling the sender it expired if it is still open
    function _releaseRecord(uid: string): void {
        const rec = _records[uid];
        delete _records[uid];
        if (rec && rec.notification) {
            try { rec.notification.expire(); } catch (e) {}
        }
    }

    // The record behind a row, or an empty one if it is gone, so that the row can still slide out
    function _ensureRecord(uid: string): var {
        if (!_records[uid]) _records[uid] = { notification: null, actions: [], urgency: "normal", timeoutMs: 0, rev: 0 };
        return _records[uid];
    }

    // Starts the slide-out of a toast; _tickLifecycle removes it. The caller runs _scheduleLifecycle.
    function _closeToast(index: int, rec: var, now: real): void {
        rec.closing = true;
        rec.hovered = false;
        rec.removeAt = now + exitAnimMs;
        toastModel.setProperty(index, "closing", true);
    }

    function _closeHistoryCard(index: int, rec: var, now: real): void {
        rec.historyClosing = true;
        rec.historyRemoveAt = now + exitAnimMs;
        historyModel.setProperty(index, "closing", true);
    }

    // Real HTML tags only, so that plain text such as "a<5 and b>3" survives
    readonly property var _markupTag: /<\/?(?:a|b|i|u|s|p|em|strong|img|span|font|small|big|sub|sup|tt|code|pre|div|ul|ol|li|h[1-6])(?:\s+[\w:-]+\s*=\s*(?:"[^"]*"|'[^']*'|[^\s"'<>]+))*\s*\/?>/gi
    // A link or image tag the sender cut off before its closing bracket
    readonly property var _markupTail: /<(?:a|img|span|font)\s+[\w:-]+\s*=[^<>]*$/i
    readonly property var _entityNames: ({ amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " " })

    // Untyped on purpose: ": string" would turn the unmatched groups into the text "undefined"
    function _decodeEntity(match, dec, hex, name) {
        if (name) return _entityNames[name];
        const code = dec ? parseInt(dec, 10) : parseInt(hex, 16);
        const valid = (code === 9 || code === 10 || code >= 32) && code <= 0x10ffff && (code < 0xd800 || code > 0xdfff);
        return valid ? String.fromCodePoint(code) : match;
    }

    function _stripMarkup(raw: string): string {
        if (!raw) return "";
        return String(raw)
            .replace(/\r\n?/g, "\n")
            .replace(/<br\s*\/?>/gi, "\n")
            .replace(_markupTag, "")
            .replace(_markupTail, "")
            .replace(/&(?:#(\d{1,7})|#[xX]([0-9a-fA-F]{1,6})|(amp|lt|gt|quot|apos|nbsp));/g, _decodeEntity)
            .replace(/\n{3,}/g, "\n\n")
            .trim();
    }

    function _resolveImageSource(raw: string): string {
        if (!raw) return "";
        const s = String(raw).trim();
        if (s.length === 0) return "";
        // Quickshell wraps the image-path hint like this, and draws a magenta square if it cannot be found
        if (s.startsWith("image://icon/")) return _resolveImageSource(s.slice(13));
        if (s.startsWith("image://") || s.startsWith("file://") || s.startsWith("qrc:/")) {
            return s;
        }
        if (s.startsWith("/")) {
            return "file://" + s.split("/").map(encodeURIComponent).join("/");
        }
        const resolved = Quickshell.iconPath(s, true);
        return resolved ? resolved : "";
    }

    function _resolveAppIcon(appIcon: string, desktopEntry: string, appName: string): string {
        const direct = _resolveImageSource(appIcon);
        if (direct.length > 0) return direct;

        if (desktopEntry && desktopEntry.length > 0 && DesktopEntries && DesktopEntries.heuristicLookup) {
            const entry = DesktopEntries.heuristicLookup(desktopEntry);
            if (entry && entry.icon) {
                const p = _resolveImageSource(entry.icon);
                if (p.length > 0) return p;
            }
        }
        if (appName && appName.length > 0 && DesktopEntries && DesktopEntries.heuristicLookup) {
            const entry = DesktopEntries.heuristicLookup(appName);
            if (entry && entry.icon) {
                const p = _resolveImageSource(entry.icon);
                if (p.length > 0) return p;
            }
        }
        return "";
    }

    function _urgencyName(urgencyEnum): string {
        if (urgencyEnum === NotificationUrgency.Critical) return "critical";
        if (urgencyEnum === NotificationUrgency.Low) return "low";
        return "normal";
    }

    function _scheduleLifecycle(): void {
        const now = Date.now();
        let nextDue = -1;
        let runningCountdown = false;
        let persistent = false;

        for (let i = 0; i < toastModel.count; i++) {
            const uid = toastModel.get(i).uid;
            const rec = _records[uid];
            if (!rec) continue;
            if (rec.closing) {
                if (nextDue < 0 || rec.removeAt < nextDue) nextDue = rec.removeAt;
            } else if (!rec.hovered && rec.expiresAt > 0) {
                runningCountdown = true;
                if (nextDue < 0 || rec.expiresAt < nextDue) nextDue = rec.expiresAt;
            } else if (rec.timeoutMs <= 0) {
                persistent = true;
            }
        }

        hasRunningTimer = runningCountdown;
        hasPersistentToast = persistent;

        for (let i = 0; i < historyModel.count; i++) {
            const uid = historyModel.get(i).uid;
            const rec = _records[uid];
            if (rec && rec.historyClosing) {
                if (nextDue < 0 || rec.historyRemoveAt < nextDue) nextDue = rec.historyRemoveAt;
            }
        }

        if (nextDue >= 0) {
            lifecycleTimer.interval = Math.max(20, nextDue - now);
            lifecycleTimer.restart();
        } else {
            lifecycleTimer.stop();
        }
    }

    function _tickLifecycle(): void {
        const now = Date.now();

        for (let i = toastModel.count - 1; i >= 0; i--) {
            const uid = toastModel.get(i).uid;
            const rec = _records[uid];
            if (!rec) {
                toastModel.remove(i, 1);
                continue;
            }
            if (rec.closing) {
                if (now >= rec.removeAt) {
                    toastModel.remove(i, 1);
                    rec.closing = false;
                    rec.removeAt = 0;
                    if (_findIndex(historyModel, uid) < 0) {
                        _releaseRecord(uid);
                    }
                }
            } else if (!rec.hovered && rec.expiresAt > 0 && now >= rec.expiresAt) {
                _closeToast(i, rec, now);
            }
        }

        for (let i = historyModel.count - 1; i >= 0; i--) {
            const uid = historyModel.get(i).uid;
            const rec = _records[uid];
            if (!rec) {
                historyModel.remove(i, 1);
                continue;
            }
            if (rec.historyClosing && now >= rec.historyRemoveAt) {
                historyModel.remove(i, 1);
                rec.historyClosing = false;
                rec.historyRemoveAt = 0;
                if (_findIndex(toastModel, uid) < 0) {
                    delete _records[uid];
                }
            }
        }

        _scheduleLifecycle();
    }

    function _handleIncoming(notification): void {
        if (!notification) return;

        const uid = "dbus:" + String(notification.id);
        const isRestored = Boolean(notification.lastGeneration);

        // Transient ones only live as a toast: without one (DND, hot reload) let the server close them
        if (notification.transient && (isRestored || !_toastAllowed(_urgencyName(notification.urgency)))) return;

        // Untracked notifications are destroyed as soon as this handler returns
        notification.tracked = true;

        // Clean up if the sender closes/revokes the notification externally
        notification.closed.connect(() => {
            root._onExternalClosed(uid);
        });

        // A replaces_id update rewrites this object in place without a new notification signal
        const changed = () => root._queueUpdate(uid);
        notification.appNameChanged.connect(changed);
        notification.appIconChanged.connect(changed);
        notification.summaryChanged.connect(changed);
        notification.bodyChanged.connect(changed);
        notification.urgencyChanged.connect(changed);
        notification.imageChanged.connect(changed);
        notification.actionsChanged.connect(changed);
        notification.hasInlineReplyChanged.connect(changed);
        notification.inlineReplyPlaceholderChanged.connect(changed);
        notification.expireTimeoutChanged.connect(changed);
        notification.residentChanged.connect(changed);
        notification.transientChanged.connect(changed);
        notification.hintsChanged.connect(changed);

        const item = _itemFrom(uid, notification);
        if (isRestored) {
            const saved = _restoredState[uid] || [item.timestampMs, false];
            item.restored = true;
            item.timestampMs = saved[0];
            item.unread = saved[1];
        }
        _pushNotification(item);
    }

    // Coalesces the burst of property signals from one update into a single re-push
    function _queueUpdate(uid: string): void {
        _changedUids[uid] = true;
        Qt.callLater(_flushUpdates);
    }

    function _flushUpdates(): void {
        const uids = Object.keys(_changedUids);
        _changedUids = {};
        for (let i = 0; i < uids.length; i++) {
            const rec = _records[uids[i]];
            if (rec && rec.notification) {
                _pushNotification(_itemFrom(uids[i], rec.notification));
            }
        }
    }

    function _itemFrom(uid: string, notification: var): var {
        const urgency = _urgencyName(notification.urgency);
        const isCritical = (urgency === "critical");

        // Compute timeout: critical persists indefinitely (0); else respect clamped expireTimeout or default 5s.
        // Quickshell 0.3.2 documents expireTimeout as seconds but passes the raw D-Bus milliseconds.
        let timeoutMs = defaultTimeoutMs;
        if (isCritical) {
            timeoutMs = 0;
        } else if (notification.expireTimeout === 0) {
            timeoutMs = 0;
        } else if (notification.expireTimeout > 0) {
            timeoutMs = Math.max(2000, Math.min(15000, Math.round(notification.expireTimeout)));
        }

        const known = _records[uid] ? _records[uid].actions : [];
        const rawActions = notification.actions || [];
        const actions = [];
        let defaultAction = null;
        for (let i = 0; i < rawActions.length; i++) {
            const a = rawActions[i];
            if (!a) continue;
            // "default" is what clicking the toast itself does; it only gets a button if it has a label
            if (a.identifier === "default") defaultAction = a;
            if (a.identifier === "default" && (!a.text || a.text.trim().length === 0)) continue;
            // A relabelled action keeps its object and only signals textChanged
            if (!known.some(k => k.actionObj === a)) {
                a.textChanged.connect(() => root._queueUpdate(uid));
            }
            actions.push({
                identifier: String(a.identifier || ""),
                text: String(a.text || a.identifier || "Open"),
                actionObj: a
            });
        }

        const iconSrc = _resolveAppIcon(notification.appIcon, notification.desktopEntry, notification.appName);
        const imgSrc = _resolveImageSource(notification.image);

        return {
            uid: uid,
            appName: String(notification.appName || "Notification"),
            summary: String(notification.summary || notification.appName || "Notification"),
            body: _stripMarkup(notification.body || ""),
            iconSource: iconSrc,
            imageSource: imgSrc,
            urgency: urgency,
            timestampMs: Date.now(),
            actions: actions,
            defaultAction: defaultAction,
            hasInlineReply: Boolean(notification.hasInlineReply),
            inlineReplyPlaceholder: String(notification.inlineReplyPlaceholder || "Reply…"),
            timeoutMs: timeoutMs,
            resident: Boolean(notification.resident),
            transient: Boolean(notification.transient),
            notificationObj: notification
        };
    }

    function _onExternalClosed(uid: string): void {
        const rec = _records[uid];
        if (!rec) return;
        rec.notification = null;
        rec.actions = [];
        rec.defaultAction = null;
        // Nothing can be invoked or replied to any more, so drop the controls from the history card
        // (a visible toast keeps them while it slides out, to avoid resizing mid-animation)
        const hIdx = _findIndex(historyModel, uid);
        if (hIdx >= 0) {
            historyModel.setProperty(hIdx, "hasActions", false);
            historyModel.setProperty(hIdx, "hasInlineReply", false);
        }
        // Close toast smoothly if still visible; keep in history unless transient
        const tIdx = _findIndex(toastModel, uid);
        if (tIdx >= 0 && !rec.closing) {
            _closeToast(tIdx, rec, Date.now());
            _scheduleLifecycle();
        }
    }

    // Critical toasts break through DND and the open notifications popover (which toasts would cover)
    function _toastAllowed(urgency: string): bool {
        return urgency === "critical" || (!dnd && HostConfig.activePopover !== "notifications");
    }

    // Frees a slot in the stack, sparing critical toasts. False if they fill it and the new one is not critical.
    function _makeToastRoom(isCritical: bool): bool {
        while (toastModel.count >= maxVisibleToasts) {
            let victim = -1;
            for (let i = toastModel.count - 1; i >= 0 && victim < 0; i--) {
                const t = toastModel.get(i);
                if (t.closing || t.urgency !== "critical") victim = i;
            }
            if (victim < 0) {
                if (!isCritical) return false;
                victim = toastModel.count - 1;
            }
            const victimUid = toastModel.get(victim).uid;
            toastModel.remove(victim, 1);
            if (_findIndex(historyModel, victimUid) < 0) {
                _releaseRecord(victimUid);
            }
        }
        return true;
    }

    function _pushNotification(item: var): void {
        const uid = String(item.uid);
        const now = Number(item.timestampMs || Date.now());
        const actions = Array.isArray(item.actions) ? item.actions : [];
        const timeoutMs = Number(item.timeoutMs !== undefined ? item.timeoutMs : defaultTimeoutMs);
        const isTransient = Boolean(item.transient);
        const existing = _records[uid];
        const nextRev = existing ? (existing.rev + 1) : 1;

        const row = {
            uid: uid,
            appName: String(item.appName || "Notification"),
            summary: String(item.summary || ""),
            body: String(item.body || ""),
            iconSource: String(item.iconSource || ""),
            imageSource: String(item.imageSource || ""),
            urgency: String(item.urgency || "normal"),
            timestampMs: now,
            timeoutMs: timeoutMs,
            hasActions: actions.length > 0,
            hasInlineReply: Boolean(item.hasInlineReply),
            inlineReplyPlaceholder: String(item.inlineReplyPlaceholder || "Reply…"),
            closing: false,
            rev: nextRev
        };

        const isCritical = (row.urgency === "critical");
        const viewerOpen = (HostConfig.homeVisible && HostConfig.homeSection === "notifications")
            || (HostConfig.activePopover === "notifications");
        const isRestored = Boolean(item.restored);
        const isUnread = isRestored ? Boolean(item.unread) : (!isTransient && !viewerOpen);
        // An update must not restart the countdown of a toast the pointer is resting on
        const tIdx = _findIndex(toastModel, uid);
        const isHovered = tIdx >= 0 && existing ? Boolean(existing.hovered && !existing.closing) : false;

        _records[uid] = {
            notification: item.notificationObj || null,
            actions: actions,
            defaultAction: item.defaultAction || null,
            urgency: row.urgency,
            resident: Boolean(item.resident),
            transient: isTransient,
            timeoutMs: timeoutMs,
            expiresAt: timeoutMs > 0 && !isHovered ? (now + timeoutMs) : 0,
            remainingMs: timeoutMs,
            hovered: isHovered,
            closing: false,
            removeAt: 0,
            historyClosing: false,
            historyRemoveAt: 0,
            timestampMs: now,
            unread: isUnread,
            rev: nextRev
        };

        _recomputeUnreadState();

        // Insert/update in history (newest at index 0) unless transient
        const hIdx = _findIndex(historyModel, uid);
        if (hIdx >= 0) {
            historyModel.remove(hIdx, 1);
        }
        if (!isTransient) {
            let at = 0;
            while (isRestored && at < historyModel.count && historyModel.get(at).timestampMs > now) at++;
            historyModel.insert(at, row);
            while (historyModel.count > maxHistory) {
                const droppedUid = historyModel.get(historyModel.count - 1).uid;
                historyModel.remove(historyModel.count - 1, 1);
                const droppedRec = _records[droppedUid];
                if (droppedRec && droppedRec.unread) {
                    droppedRec.unread = false;
                }
                if (_findIndex(toastModel, droppedUid) < 0) {
                    _releaseRecord(droppedUid);
                }
                _recomputeUnreadState();
            }
        }

        // Push to overlay toast stack if it may show there and there is room
        if (!isRestored && _toastAllowed(row.urgency) && (tIdx >= 0 || _makeToastRoom(isCritical))) {
            if (tIdx >= 0) {
                toastModel.set(tIdx, row);
            } else {
                toastModel.insert(0, row);
            }
            _scheduleLifecycle();
        } else if (tIdx >= 0) {
            // Its toast may no longer show (already sliding out, or no longer critical): let it slide out
            _closeToast(tIdx, _records[uid], Date.now());
            _scheduleLifecycle();
        } else if (isTransient) {
            _releaseRecord(uid);
        }
    }

    // === Public Query & Action API ===

    function actionsFor(uid: string): var {
        const rec = _records[uid];
        return (rec && Array.isArray(rec.actions)) ? rec.actions : [];
    }

    function toastProgress(uid: string, nowMs: real): real {
        const rec = _records[uid];
        if (!rec || rec.timeoutMs <= 0) return -1.0;
        if (rec.closing) return 0.0;
        if (rec.hovered) {
            return Math.max(0.0, Math.min(1.0, rec.remainingMs / rec.timeoutMs));
        }
        const now = nowMs > 0 ? nowMs : Date.now();
        const left = Math.max(0, rec.expiresAt - now);
        return Math.max(0.0, Math.min(1.0, left / rec.timeoutMs));
    }

    function setToastHovered(uid: string, hovered: bool): void {
        const rec = _records[uid];
        if (!rec || rec.closing) return;
        const now = Date.now();
        if (hovered && !rec.hovered) {
            rec.hovered = true;
            if (rec.expiresAt > 0) {
                rec.remainingMs = Math.max(1200, rec.expiresAt - now);
                rec.expiresAt = 0;
            }
            _scheduleLifecycle();
        } else if (!hovered && rec.hovered) {
            rec.hovered = false;
            if (rec.timeoutMs > 0) {
                rec.expiresAt = now + Math.max(1000, rec.remainingMs || rec.timeoutMs);
            }
            _scheduleLifecycle();
        }
    }

    function dismissToast(uid: string): void {
        const rec = _records[uid];
        if (rec && rec.unread) {
            rec.unread = false;
            _recomputeUnreadState();
        }
        // A transient notification has no history card to live on in, so this closes it for good
        if (rec && rec.transient && rec.notification) {
            try { rec.notification.dismiss(); } catch (e) {}
        }
        const tIdx = _findIndex(toastModel, uid);
        if (tIdx < 0) return;
        if (rec && !rec.closing) {
            _closeToast(tIdx, rec, Date.now());
            _scheduleLifecycle();
        } else if (!rec) {
            toastModel.remove(tIdx, 1);
        }
    }

    function removeNotification(uid: string): void {
        let rec = _records[uid];
        if (rec) {
            if (rec.unread) {
                rec.unread = false;
                _recomputeUnreadState();
            }
            if (rec.notification) {
                const n = rec.notification;
                rec.notification = null;
                try { n.dismiss(); } catch (e) {}
            }
        }

        const hIdx = _findIndex(historyModel, uid);
        const tIdx = _findIndex(toastModel, uid);
        if (hIdx < 0 && tIdx < 0) {
            delete _records[uid];
            return;
        }

        const now = Date.now();
        rec = _ensureRecord(uid);
        if (hIdx >= 0 && !rec.historyClosing) _closeHistoryCard(hIdx, rec, now);
        if (tIdx >= 0 && !rec.closing) _closeToast(tIdx, rec, now);
        _scheduleLifecycle();
    }

    // Click on the toast itself: run its default action if it has one, otherwise just dismiss it
    function activateToast(uid: string): void {
        const rec = _records[uid];
        if (rec && rec.defaultAction) {
            _expectRaise(rec.notification);  // Before invoke(), which closes the notification
            try { rec.defaultAction.invoke(); } catch (e) { _raise = null; }
            if (rec.resident) return;
        }
        dismissToast(uid);
    }

    // After the default action the app's window is brought forward. The app cannot do it itself: it gets no
    // activation token, so Hyprland only marks its window urgent. That window is focused at once; without such a
    // mark, raiseTimer picks the app's most recent one, and a late mark can still correct the choice.
    // If the focus moved elsewhere in the meantime, nothing happens.
    property var _raise: null  // { hint, name, entry, place, raised } while waiting; raised: address chosen by raiseTimer

    function _focusPlace(): string {
        const win = Hyprland.activeToplevel;
        return (win ? win.address : "") + "|" + HyprlandService.focusedWorkspaceId + "|" + HyprlandService.specialActive;
    }

    function _expectRaise(notification: var): void {
        if (!notification) return;
        const hint = String(notification.desktopEntry || "").replace(/\.desktop$/, "").toLowerCase();
        _raise = {
            hint: hint,
            name: String(notification.appName || "").toLowerCase(),
            entry: hint ? DesktopEntries.heuristicLookup(hint) : null,
            place: _focusPlace(),
            raised: ""
        };
        raiseTimer.interval = 150;  // Before the toast is gone (~200 ms): then the window under the pointer takes focus
        raiseTimer.restart();
    }

    // Exact matches only: desktop entry against window class first, then the app name
    function _isWindowOf(win: var, app: var): bool {
        const ipc = win.lastIpcObject || {};
        if (ipc.mapped === false || ipc.hidden === true) return false;
        const cls = String((win.wayland && win.wayland.appId) || ipc.class || ipc.initialClass || "").toLowerCase();
        if (!cls) return false;
        const entry = app.entry;
        if (cls === app.hint) return true;
        if (entry && (cls === entry.id.toLowerCase() || cls === entry.startupClass.toLowerCase())) return true;
        const own = DesktopEntries.heuristicLookup(cls);
        if (entry && own) return own.id === entry.id;
        return app.name !== "" && (cls === app.name || (own !== null && own.name.toLowerCase() === app.name));
    }

    // urgentAddress: only that window counts. Empty: the app's most recent window.
    function _raiseApp(urgentAddress: string): void {
        const app = _raise;
        if (!app) return;
        const active = Hyprland.activeToplevel;
        const moved = app.raised ? (!active || active.address !== app.raised) : _focusPlace() !== app.place;
        if (moved || (app.raised && !urgentAddress)) {
            _raise = null;
            return;
        }
        const wins = Hyprland.toplevels.values.filter(w => w && w.address
            && (!urgentAddress || w.address === urgentAddress) && _isWindowOf(w, app));
        if (urgentAddress && wins.length === 0) return;
        _raise = null;
        if (wins.length === 0) return;
        const recency = w => HyprlandService.mruRank(w.address) * 10000 + (w.lastIpcObject?.focusHistoryID ?? 9999);
        wins.sort((a, b) => recency(a) - recency(b));
        const ws = wins[0].workspace;
        HyprlandService.focusWindow(wins[0].address, Boolean(ws && ws.name.startsWith("special:")));
        if (!urgentAddress && wins.length > 1) {
            app.raised = wins[0].address;
            _raise = app;
            raiseTimer.interval = 850;
            raiseTimer.restart();
        }
    }

    Timer {
        id: raiseTimer
        onTriggered: root._raiseApp("")
    }

    Connections {
        target: Hyprland
        enabled: root._raise !== null
        function onRawEvent(event: HyprlandEvent): void {
            if (event.name === "urgent") root._raiseApp(event.data);
        }
    }

    function invokeAction(uid: string, actionId: string): void {
        const rec = _records[uid];
        if (!rec) return;
        const list = rec.actions || [];
        for (let i = 0; i < list.length; i++) {
            if (list[i].identifier === actionId) {
                if (list[i].actionObj) {
                    try { list[i].actionObj.invoke(); } catch (e) {}
                }
                break;
            }
        }
        if (!rec.resident) {
            dismissToast(uid);
        }
    }

    function sendInlineReply(uid: string, replyText: string): void {
        const cleaned = (replyText || "").trim();
        if (cleaned.length === 0) return;
        const rec = _records[uid];
        if (rec && rec.notification) {
            try { rec.notification.sendInlineReply(cleaned); } catch (e) {}
        }
        if (!rec || !rec.resident) {
            dismissToast(uid);
        }
    }

    function toggleDnd(): void {
        dnd = !dnd;
        if (dnd && toastModel.count > 0) {
            // Smoothly clear active pop-up toasts when entering DND (history stays intact, critical ones stay up)
            const now = Date.now();
            for (let i = 0; i < toastModel.count; i++) {
                const uid = toastModel.get(i).uid;
                const rec = _records[uid];
                if (rec && !rec.closing && !_toastAllowed(rec.urgency)) {
                    _closeToast(i, rec, now);
                }
            }
            _scheduleLifecycle();
        }
    }

    // Returns whether any toast was still open
    function _closeAllToasts(now: real): bool {
        let closed = false;
        for (let i = 0; i < toastModel.count; i++) {
            const rec = _ensureRecord(toastModel.get(i).uid);
            if (rec.closing) continue;
            _closeToast(i, rec, now);
            closed = true;
        }
        return closed;
    }

    function dismissAllToasts(): void {
        if (_closeAllToasts(Date.now())) _scheduleLifecycle();
    }

    function clearUnread(): void {
        const keys = Object.keys(_records);
        for (let i = 0; i < keys.length; i++) {
            if (_records[keys[i]]) _records[keys[i]].unread = false;
        }
        _recomputeUnreadState();
    }

    function clearHistory(): void {
        const now = Date.now();
        clearUnread();

        const keys = Object.keys(_records);
        for (let i = 0; i < keys.length; i++) {
            const rec = _records[keys[i]];
            if (rec && rec.notification) {
                const n = rec.notification;
                rec.notification = null;
                try { n.dismiss(); } catch (e) {}
            }
        }

        _closeAllToasts(now);
        for (let i = 0; i < historyModel.count; i++) {
            const rec = _ensureRecord(historyModel.get(i).uid);
            if (!rec.historyClosing) _closeHistoryCard(i, rec, now);
        }

        // Rows still sliding out from an earlier click keep their records and the timer that removes them
        if (toastModel.count === 0 && historyModel.count === 0) _records = ({});
        _scheduleLifecycle();
    }

    function formatRelativeTime(timestampMs: real, nowMs: real): string {
        const now = nowMs > 0 ? nowMs : Date.now();
        const diffSec = Math.max(0, Math.floor((now - timestampMs) / 1000));
        if (diffSec < 60) return "now";
        const mins = Math.floor(diffSec / 60);
        if (mins < 60) return mins + "m";
        const hrs = Math.floor(mins / 60);
        if (hrs < 24) return hrs + "h";
        const days = Math.floor(hrs / 24);
        return days + "d";
    }

    // === IPC Test / Preview Injection (works while enableNotificationServer is false) ===
    function injectTest(preset: string): string {
        const wanted = (preset || "normal").toLowerCase().trim();

        if (wanted === "burst") {
            injectTest("normal");
            injectTest("actions");
            injectTest("critical");
            return "notif:burst";
        }

        // Fields left out get the defaults of _pushNotification
        const presets = {
            normal: {
                appName: "Discord",
                summary: "New message in #linux-rice",
                body: "That Liquid Glass shader looks super clean with matugen dark mode!",
                iconSource: _resolveAppIcon("discord", "discord", "Discord")
            },
            critical: {
                appName: "System Monitor",
                summary: "Disk Space Running Low",
                body: "Root partition (/) has less than 2.4 GB available. Critical notifications persist until dismissed.",
                iconSource: _resolveAppIcon("drive-harddisk", "", ""),
                urgency: "critical",
                actions: [{ identifier: "inspect", text: "Inspect" }, { identifier: "ignore", text: "Dismiss" }],
                timeoutMs: 0
            },
            actions: {
                appName: "Calendar",
                summary: "Team Standup in 10 min",
                body: "Room B · Review Phase 5 progress and Hyprland migration checklist.",
                iconSource: _resolveAppIcon("calendar", "", ""),
                actions: [{ identifier: "snooze", text: "Snooze 5m" }, { identifier: "join", text: "Open Event" }]
            },
            reply: {
                appName: "Discord",
                summary: "Alex",
                body: "Are we hopping on call after dinner?",
                iconSource: _resolveAppIcon("discord", "discord", "Discord"),
                actions: [{ identifier: "mark_read", text: "Mark Read" }],
                hasInlineReply: true,
                inlineReplyPlaceholder: "Reply to Alex…",
                timeoutMs: 8000
            },
            low: {
                appName: "Snapshot",
                summary: "Backup Complete",
                body: "Saved dotfiles snapshot to local storage without errors.",
                iconSource: _resolveAppIcon("emblem-default", "", ""),
                urgency: "low",
                timeoutMs: 4000
            }
        };
        const name = Object.keys(presets).includes(wanted) ? wanted : "normal";
        _uidSeq++;
        _pushNotification(Object.assign({ uid: "test:" + _uidSeq }, presets[name]));
        return "notif:" + name;
    }
}
