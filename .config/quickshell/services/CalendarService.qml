pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    property bool ready: false
    property bool loading: false
    property bool creating: false
    property bool needsSetup: true
    property bool hasClient: false
    property string errorText: ""
    property string createError: ""
    property string lastUpdatedText: ""
    property string rangeStart: ""
    property string rangeEnd: ""

    property var accounts: []          // [{ email, error }]
    property var calendars: []         // [{ key, id, account, name, color, primary, selected, writable }]
    property var writableCalendars: [] // Calendars the user can create events in
    property var events: []            // Normalized sorted events across all accounts
    property var eventsByDate: ({})    // "YYYY-MM-DD" -> [visible events]

    signal eventCreated(string draftId)

    // True only while a view that shows calendar data is open; gates every automatic sync
    readonly property bool onScreen: HostConfig.homeVisible && HostConfig.homeSection === "calendar"
    readonly property int maxAgeOnOpenMs: 5 * 60 * 1000

    property int _viewYear: 0            // Month on screen (0 = current month)
    property int _viewMonth: 0
    property real _syncedAtMs: 0
    property string _lastRaw: ""
    property bool _cacheChecked: false   // Cache file has been read (or found missing) at least once
    property bool _checkAge: false       // Just opened: sync if the data is older than maxAgeOnOpenMs
    property bool _syncRequested: false  // Manual or periodic refresh waiting to start
    property bool _syncFailed: false     // Blocks automatic retries until the next user action or timer tick
    property int _exitCode: -1
    property string _cacheStatus: ""     // "ok" | "partial" | "error" (nothing could be fetched) | "needs_setup"
    property bool _settling: false       // Process finished, waiting for its cache file to be read
    property var _queuedCreate: null     // Command of an event waiting for the running sync to end
    property bool _eventAdded: false
    property string _createId: ""
    property bool _viewOutdated: false   // The cache file no longer includes the month on screen

    function _pad2(n: int): string {
        return n < 10 ? ("0" + n) : String(n);
    }

    function isoDate(y: int, m: int, d: int): string {
        return y + "-" + _pad2(m) + "-" + _pad2(d);
    }

    function todayIso(): string {
        const now = new Date();
        return isoDate(now.getFullYear(), now.getMonth() + 1, now.getDate());
    }

    function _parseLocalDate(iso: string): var {
        if (!iso || iso.length < 10) return null;
        const p = iso.split("-");
        const y = parseInt(p[0], 10);
        const m = parseInt(p[1], 10);
        const d = parseInt(p[2], 10);
        if (isNaN(y) || isNaN(m) || isNaN(d)) return null;
        return new Date(y, m - 1, d);
    }

    function isCalendarHidden(key: string): bool {
        const list = HostConfig.hiddenCalendars;
        return Array.isArray(list) && list.indexOf(key) >= 0;
    }

    function toggleCalendar(key: string): void {
        HostConfig.toggleHiddenCalendar(key);
    }

    function _rebuildIndex(): void {
        const hiddenSet = {};
        const hidden = HostConfig.hiddenCalendars;
        if (Array.isArray(hidden)) {
            for (let i = 0; i < hidden.length; i++) {
                hiddenSet[hidden[i]] = true;
            }
        }

        const byDate = {};

        for (let i = 0; i < events.length; i++) {
            const ev = events[i];
            if (!ev || hiddenSet[ev.calendarKey]) continue;

            // Expand across all covered dates inside the loaded range
            const evEnd = ev.endDate || ev.startDate;
            const sDate = _parseLocalDate(rangeStart > ev.startDate ? rangeStart : ev.startDate);
            const eDate = _parseLocalDate(rangeEnd.length > 0 && rangeEnd < evEnd ? rangeEnd : evEnd);
            if (sDate && eDate) {
                const cur = new Date(sDate.getTime());
                while (cur <= eDate) {
                    const key = isoDate(cur.getFullYear(), cur.getMonth() + 1, cur.getDate());
                    if (!byDate[key]) byDate[key] = [];
                    byDate[key].push(ev);
                    cur.setDate(cur.getDate() + 1);
                }
            }
        }

        eventsByDate = byDate;
    }

    function eventsForDate(dateStr: string): var {
        if (!dateStr || !eventsByDate) return [];
        return eventsByDate[dateStr] || [];
    }

    function _formatSyncedTime(isoTs: string): string {
        if (!isoTs) return "";
        const d = new Date(isoTs);
        if (isNaN(d.getTime())) return "";
        return _pad2(d.getHours()) + ":" + _pad2(d.getMinutes());
    }

    function _applyPayload(raw: string): bool {
        if (!raw || raw.trim().length === 0) return false;
        if (raw === _lastRaw) return true;
        try {
            const data = JSON.parse(raw);
            if (!data || typeof data !== "object") return false;

            _cacheStatus = String(data.status || "");
            const errs = Array.isArray(data.errors) ? data.errors : [];
            errorText = errs.length > 0 ? errs.join(" · ") : "";

            // Another program (gcal skill, CLI) may save a window without the month on screen.
            // Keep showing that month; _reconcile() then fetches a window that includes it.
            if (onScreen && _cacheStatus !== "needs_setup" && _coversView(rangeStart, rangeEnd)
                    && !_coversView(String(data.rangeStart || ""), String(data.rangeEnd || ""))) {
                _viewOutdated = true;
                return true;
            }
            _viewOutdated = false;
            _lastRaw = raw;

            hasClient = Boolean(data.hasClient);
            needsSetup = (_cacheStatus === "needs_setup");
            rangeStart = String(data.rangeStart || "");
            rangeEnd = String(data.rangeEnd || "");
            accounts = Array.isArray(data.accounts) ? data.accounts : [];
            calendars = Array.isArray(data.calendars) ? data.calendars : [];
            const writable = [];
            for (let i = 0; i < calendars.length; i++) {
                const c = calendars[i];
                if (!c) continue;
                const isWritable = (c.writable === true)
                    || (c.writable === undefined && (c.primary || String(c.id || "").indexOf("#holiday@") < 0));
                if (isWritable) writable.push(c);
            }
            writableCalendars = writable;
            events = Array.isArray(data.events) ? data.events : [];

            lastUpdatedText = _formatSyncedTime(String(data.syncedAt || ""));
            _syncedAtMs = new Date(String(data.syncedAt || "")).getTime() || 0;

            _rebuildIndex();
            ready = true;
            return true;
        } catch (e) {
            console.warn("CalendarService: failed to parse payload:", e);
            return false;
        }
    }

    // Single source of calendar data. Watched so syncs started elsewhere (CLI, gcal skill) show up live
    FileView {
        id: cacheFile
        path: Constants.calendarCachePath
        watchChanges: true
        onLoaded: root._cacheRead(text())
        onLoadFailed: root._cacheRead("")
        onFileChanged: reload()
    }

    function _cacheRead(raw: string): void {
        _applyPayload(raw);
        _cacheChecked = true;
        if (_settling) {
            _settling = false;
            _syncFailed = _exitCode !== 0 || _cacheStatus === "error";
            if (_exitCode !== 0 && errorText.length === 0) errorText = "Unable to sync calendars";
            loading = false;
            creating = _queuedCreate !== null;
            if (_eventAdded) {
                _eventAdded = false;
                eventCreated(_createId);
            }
        }
        _scheduleReconcile();
    }

    function _processEnded(): void {
        _settling = true;
        cacheFile.reload();
    }

    Process {
        id: syncProc
        onExited: (code) => root._exitCode = code
        onRunningChanged: {
            if (running) return;
            root._processEnded();
        }
    }

    Process {
        id: createProc
        stdout: StdioCollector { id: createOut }
        onRunningChanged: {
            if (running) return;
            root._exitCode = 0; // Its outcome is reported through createError
            root._finishCreate(createOut.text);
            root._processEnded();
        }
    }

    function _finishCreate(raw: string): void {
        let parsed = null;
        try {
            parsed = JSON.parse((raw || "").trim());
        } catch (e) {
            console.warn("CalendarService: failed to parse create output:", e);
        }
        // A payload with events means the event was saved, even if the sync after it failed
        if (parsed && Array.isArray(parsed.events)) {
            createError = "";
            _eventAdded = true;
        } else {
            createError = String((parsed && parsed.error) || "Unable to create event");
        }
    }

    function createEvent(account: string, calendarId: string, title: string, dateIso: string, allDay: bool, startTime: string, endTime: string, colorId: string, draftId: string): void {
        if (creating) return;
        const cleanTitle = (title || "").trim();
        if (cleanTitle.length === 0) {
            createError = "Enter an event title";
            return;
        }
        if (!account || !calendarId) {
            createError = "Select a calendar";
            return;
        }
        createError = "";
        creating = true;

        const cmd = [
            "python3", Constants.calendarSyncScript,
            "--create-event",
            // "--option=value" keeps text that starts with "-" from being read as an option
            "--account=" + account,
            "--calendar-id=" + calendarId,
            "--title=" + cleanTitle,
            "--date=" + dateIso,
            "--event-id=" + draftId
        ];
        if (allDay) {
            cmd.push("--all-day");
        } else {
            cmd.push("--start-time=" + startTime, "--end-time=" + endTime);
        }
        if (colorId && colorId.length > 0) {
            cmd.push("--color-id=" + colorId);
        }
        _createId = draftId;
        _queuedCreate = cmd;
        _reconcile();
    }

    function openUrl(url: string): void {
        if (!url || url.length === 0) return;
        Quickshell.execDetached(["xdg-open", url]);
    }

    function refresh(): void {
        if (loading || creating) return;
        _syncRequested = true;
        _scheduleReconcile();
    }

    function ensureMonthLoaded(year: int, month: int): void {
        _viewYear = year;
        _viewMonth = month;
        _syncFailed = false;
        _scheduleReconcile();
    }

    // Covers [start, end] all 42 days of the month grid on screen (Monday first)?
    function _coversView(start: string, end: string): bool {
        const now = new Date();
        const y = _viewYear > 0 ? _viewYear : now.getFullYear();
        const m = _viewYear > 0 ? _viewMonth : now.getMonth() + 1;
        const firstDay = 1 - (new Date(y, m - 1, 1).getDay() + 6) % 7;
        const first = new Date(y, m - 1, firstDay);
        const last = new Date(y, m - 1, firstDay + 41);
        return start.length >= 10 && end.length >= 10
            && isoDate(first.getFullYear(), first.getMonth() + 1, first.getDate()) >= start
            && isoDate(last.getFullYear(), last.getMonth() + 1, last.getDate()) <= end;
    }

    // Default 4-month window, stretched to the month on screen. It always includes the current
    // month, so the cache on disk can fill the calendar the next time it opens.
    function _syncWindow(): var {
        const now = new Date();
        let first = new Date(now.getFullYear(), now.getMonth() - 1, 1);
        let last = new Date(now.getFullYear(), now.getMonth() + 3, 0);
        if (_viewYear > 0) {
            const viewFirst = new Date(_viewYear, _viewMonth - 2, 1);
            const viewLast = new Date(_viewYear, _viewMonth + 2, 0);
            if (viewFirst < first) first = viewFirst;
            if (viewLast > last) last = viewLast;
        }
        return {
            start: isoDate(first.getFullYear(), first.getMonth() + 1, first.getDate()),
            end: isoDate(last.getFullYear(), last.getMonth() + 1, last.getDate())
        };
    }

    // Coalesces everything that happens in one event-loop turn (open + month change + cache read)
    function _scheduleReconcile(): void {
        Qt.callLater(root._reconcile);
    }

    // The only place that starts processes, one at a time. Runs after every open, month change,
    // refresh request and cache read, so a request made during a sync is picked up when it ends.
    function _reconcile(): void {
        if (syncProc.running || createProc.running || _settling) return;

        const range = _syncWindow();
        if (_queuedCreate) {
            createProc.command = _queuedCreate.concat("--range-start", range.start, "--range-end", range.end);
            _queuedCreate = null;
            createProc.running = true;
            return;
        }
        if (!_cacheChecked) return;

        const age = Date.now() - _syncedAtMs;
        const tooOld = _checkAge && (age > maxAgeOnOpenMs || age < 0);
        const monthMissing = !needsSetup && !_syncFailed
            && (_viewOutdated || !_coversView(rangeStart, rangeEnd));
        const wanted = _syncRequested || (onScreen && (tooOld || monthMissing));
        _checkAge = false;
        _syncRequested = false;
        if (!wanted) return;

        loading = true;
        _exitCode = -1;
        syncProc.command = ["python3", Constants.calendarSyncScript, "--sync", "--start", range.start, "--end", range.end];
        syncProc.running = true;
    }

    function _screenChanged(): void {
        if (onScreen) {
            _checkAge = true;
            _syncFailed = false;
            _scheduleReconcile();
        } else {
            _viewYear = 0;
            _viewMonth = 0;
        }
    }

    onOnScreenChanged: _screenChanged()
    Component.onCompleted: _screenChanged()

    // Re-index immediately when user toggles calendar visibility chips
    Connections {
        target: HostConfig
        function onHiddenCalendarsChanged() {
            root._rebuildIndex();
        }
    }

    // Periodic refresh, only while the calendar is on screen
    Timer {
        interval: 20 * 60 * 1000
        repeat: true
        running: root.onScreen
        onTriggered: root.refresh()
    }
}
