import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../../config"
import "../../components"
import "../../services"

Item {
    id: root

    property bool active: false
    signal restoreFocusRequested()

    readonly property var monthNames: [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December"
    ]
    readonly property var shortMonthNames: [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"
    ]
    readonly property var shortWeekdays: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
    readonly property var headerWeekdays: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
    readonly property var googleColorSwatches: [
        { id: "",   hex: "" },        // Calendar default
        { id: "1",  hex: "#7986cb" }, // Lavender
        { id: "2",  hex: "#33b679" }, // Sage
        { id: "3",  hex: "#8e24aa" }, // Grape
        { id: "4",  hex: "#e67c73" }, // Flamingo
        { id: "5",  hex: "#f6bf26" }, // Banana
        { id: "6",  hex: "#f4511e" }, // Tangerine
        { id: "7",  hex: "#039be5" }, // Peacock
        { id: "8",  hex: "#616161" }, // Graphite
        { id: "9",  hex: "#3f51b5" }, // Blueberry
        { id: "10", hex: "#0b8043" }, // Basil
        { id: "11", hex: "#d50000" }  // Tomato
    ]

    property int viewYear: (new Date()).getFullYear()
    property int viewMonth: (new Date()).getMonth() + 1     // 1..12
    property string selectedIso: CalendarService.todayIso()
    property string expandedEventId: ""
    property bool _snapCells: false         // Month is changing: cells switch day at once instead of fading
    readonly property string _todayIso: {
        const now = TimeService.now;
        return CalendarService.isoDate(now.getFullYear(), now.getMonth() + 1, now.getDate());
    }

    // New Event Composer state
    property bool composerOpen: false
    property bool calendarPickerOpen: false
    property string selectedCalendarKey: ""
    property string draftId: ""             // Google event ID of this draft: adding it twice saves it once
    property string draftTitle: ""
    property bool draftAllDay: false
    property string draftStartTime: "09:00"
    property string draftEndTime: "10:00"
    property string draftColorId: ""
    property string localError: ""

    onDraftTitleChanged: {
        if (titleInput.text !== draftTitle) titleInput.text = draftTitle;
    }
    onDraftStartTimeChanged: {
        if (startTimeInput.text !== draftStartTime) startTimeInput.text = draftStartTime;
    }
    onDraftEndTimeChanged: {
        if (endTimeInput.text !== draftEndTime) endTimeInput.text = draftEndTime;
    }

    readonly property var selectedCalendarObj: {
        const list = CalendarService.writableCalendars;
        if (!Array.isArray(list) || list.length === 0) return null;
        if (root.selectedCalendarKey.length > 0) {
            for (let i = 0; i < list.length; i++) {
                if (list[i].key === root.selectedCalendarKey) return list[i];
            }
        }
        return list[0];
    }

    readonly property bool isViewingToday: {
        const now = TimeService.now;
        return viewYear === now.getFullYear()
            && viewMonth === (now.getMonth() + 1)
            && selectedIso === _todayIso;
    }

    readonly property bool draftEndsNextDay: {
        const start = _toMinutes(draftStartTime);
        const end = _toMinutes(draftEndTime);
        return !draftAllDay && start >= 0 && end >= 0 && end < start;
    }

    readonly property var selectedEvents: CalendarService.eventsForDate(root.selectedIso)

    // 42-cell Monday-first calendar grid for (viewYear, viewMonth)
    readonly property var monthCells: {
        const y = root.viewYear;
        const m = root.viewMonth;
        const firstOfMonth = new Date(y, m - 1, 1);
        const startOffset = (firstOfMonth.getDay() + 6) % 7; // Monday = 0 .. Sunday = 6
        const gridStart = new Date(y, m - 1, 1 - startOffset);

        const cells = [];
        for (let i = 0; i < 42; i++) {
            const d = new Date(gridStart.getFullYear(), gridStart.getMonth(), gridStart.getDate() + i);
            const cy = d.getFullYear();
            const cm = d.getMonth() + 1;
            const cd = d.getDate();
            cells.push({
                year: cy,
                month: cm,
                day: cd,
                iso: CalendarService.isoDate(cy, cm, cd),
                inMonth: (cy === y && cm === m)
            });
        }
        return cells;
    }

    function stepMonth(delta: int): void {
        let m = viewMonth + delta;
        let y = viewYear;
        while (m > 12) { m -= 12; y += 1; }
        while (m < 1) { m += 12; y -= 1; }
        _snapCells = true;
        viewYear = y;
        viewMonth = m;
        _snapCells = false;
        CalendarService.ensureMonthLoaded(y, m);
    }

    function jumpToToday(): void {
        const now = new Date();
        _snapCells = true;
        viewYear = now.getFullYear();
        viewMonth = now.getMonth() + 1;
        _snapCells = false;
        selectedIso = CalendarService.todayIso();
        expandedEventId = "";
        CalendarService.ensureMonthLoaded(viewYear, viewMonth);
    }

    function selectDate(iso: string, year: int, month: int): void {
        _snapCells = year !== viewYear || month !== viewMonth;
        selectedIso = iso;
        expandedEventId = "";
        if (_snapCells) {
            viewYear = year;
            viewMonth = month;
            _snapCells = false;
            CalendarService.ensureMonthLoaded(year, month);
        }
    }

    function formatSelectedHeading(iso: string): string {
        if (!iso || iso.length < 10) return "";
        const p = iso.split("-");
        const y = parseInt(p[0], 10);
        const m = parseInt(p[1], 10);
        const d = parseInt(p[2], 10);
        const dt = new Date(y, m - 1, d);
        if (isNaN(dt.getTime())) return iso;
        return shortWeekdays[dt.getDay()] + ", " + d + " " + shortMonthNames[m - 1];
    }

    function _pad2(n: int): string {
        return n < 10 ? ("0" + n) : String(n);
    }

    function _defaultTimes(): void {
        const now = new Date();
        const nextHour = (now.getHours() + 1) % 24;
        if (nextHour === 0 && selectedIso === CalendarService.todayIso()) {
            const next = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1);
            selectDate(CalendarService.isoDate(next.getFullYear(), next.getMonth() + 1, next.getDate()), next.getFullYear(), next.getMonth() + 1);
        }
        const endHour = (nextHour + 1) % 24;
        draftStartTime = _pad2(nextHour) + ":00";
        draftEndTime = _pad2(endHour) + ":00";
    }

    function normalizeTime(raw: string): string {
        const s = (raw || "").trim();
        let hh = -1;
        let mm = 0;
        const mColon = s.match(/^(\d{1,2}):(\d{2})$/);
        const mDigits4 = s.match(/^(\d{2})(\d{2})$/);
        const mHourOnly = s.match(/^(\d{1,2})$/);
        if (mColon) {
            hh = parseInt(mColon[1], 10);
            mm = parseInt(mColon[2], 10);
        } else if (mDigits4) {
            hh = parseInt(mDigits4[1], 10);
            mm = parseInt(mDigits4[2], 10);
        } else if (mHourOnly) {
            hh = parseInt(mHourOnly[1], 10);
            mm = 0;
        } else {
            return "";
        }
        if (isNaN(hh) || isNaN(mm) || hh < 0 || hh > 23 || mm < 0 || mm > 59) return "";
        return _pad2(hh) + ":" + _pad2(mm);
    }

    function _toMinutes(hhmm: string): int {
        const norm = normalizeTime(hhmm);
        if (!norm) return -1;
        const p = norm.split(":");
        return parseInt(p[0], 10) * 60 + parseInt(p[1], 10);
    }

    function _fromMinutes(total: int): string {
        const wrapped = ((total % 1440) + 1440) % 1440;
        return _pad2(Math.floor(wrapped / 60)) + ":" + _pad2(wrapped % 60);
    }

    function stepDraftTime(isStart: bool, deltaMinutes: int): void {
        const base = _toMinutes(isStart ? draftStartTime : draftEndTime);
        const startMin = base >= 0 ? base : 540;
        const nextMin = ((startMin + deltaMinutes) % 1440 + 1440) % 1440;
        if (isStart) {
            draftStartTime = _fromMinutes(nextMin);
            const curEnd = _toMinutes(draftEndTime);
            // Move the end along, unless it already was on the next day
            if (curEnd < 0 || curEnd === nextMin || (curEnd < nextMin && curEnd >= startMin)) {
                draftEndTime = _fromMinutes(nextMin + 60);
            }
        } else {
            draftEndTime = _fromMinutes(nextMin);
        }
    }

    // Random UUID without dashes: hex digits are all valid in Google event IDs (a-v, 0-9)
    function _newEventId(): string {
        let id = "";
        for (let i = 0; i < 32; i++) {
            const n = Math.floor(Math.random() * 16);
            id += (i === 12 ? 4 : (i === 16 ? 8 + n % 4 : n)).toString(16);
        }
        return id;
    }

    function openComposer(): void {
        if (!HostConfig.calendarShowAgenda) {
            HostConfig.calendarShowAgenda = true;
        }
        if (selectedCalendarKey.length === 0 && CalendarService.writableCalendars.length > 0) {
            selectedCalendarKey = CalendarService.writableCalendars[0].key;
        }
        _defaultTimes();
        draftId = _newEventId();
        draftTitle = "";
        draftAllDay = false;
        draftColorId = "";
        localError = "";
        CalendarService.createError = "";
        calendarPickerOpen = false;
        composerOpen = true;
        Qt.callLater(() => titleInput.forceActiveFocus());
    }

    function closeComposer(): void {
        composerOpen = false;
        calendarPickerOpen = false;
        localError = "";
        CalendarService.createError = "";
        restoreFocusRequested();
    }

    function submitEvent(): void {
        if (CalendarService.creating) return;
        const cal = selectedCalendarObj;
        if (!cal) {
            localError = "No writable calendar available";
            return;
        }
        const cleanTitle = draftTitle.trim();
        if (cleanTitle.length === 0) {
            localError = "Enter an event title";
            titleInput.forceActiveFocus();
            return;
        }

        let startNorm = draftStartTime;
        let endNorm = draftEndTime;
        if (!draftAllDay) {
            startNorm = normalizeTime(draftStartTime);
            endNorm = normalizeTime(draftEndTime);
            if (!startNorm || !endNorm) {
                localError = "Use HH:MM time (e.g. 09:30)";
                return;
            }
            draftStartTime = startNorm;
            draftEndTime = endNorm;
            // An end before the start is on the next day; an equal one means one hour
            if (endNorm === startNorm) {
                endNorm = _fromMinutes(_toMinutes(startNorm) + 60);
                draftEndTime = endNorm;
            }
        }

        localError = "";
        CalendarService.createEvent(
            cal.account,
            cal.id,
            cleanTitle,
            selectedIso,
            draftAllDay,
            startNorm,
            endNorm,
            draftColorId,
            draftId
        );
    }

    function isHappeningNow(ev: var): bool {
        if (!ev || ev.allDay) return false;
        const now = Math.floor(TimeService.now.getTime() / 1000);
        return ev.startEpoch <= now && ev.endEpoch > now;
    }

    function contrastInk(hex: string): color {
        const c = Qt.color(hex || "#4285f4");
        const lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b;
        return lum > 0.58 ? "#0b1018" : "#ffffff";
    }

    Connections {
        target: CalendarService
        function onEventCreated(draftId) {
            if (!root.composerOpen || root.draftId !== draftId) return;
            root.draftTitle = "";
            root.closeComposer();
        }
    }

    Connections {
        target: HostConfig
        function onCalendarShowAgendaChanged() {
            if (!HostConfig.calendarShowAgenda && root.composerOpen) root.closeComposer();
        }
    }

    onActiveChanged: {
        if (active) {
            CalendarService.ensureMonthLoaded(viewYear, viewMonth);
        } else if (composerOpen) {
            composerOpen = false;
            calendarPickerOpen = false;
            localError = "";
        }
    }

    // Single unified Calendar card filling the whole tab
    GlassCard {
        anchors.fill: parent
        variant: "well"
        padding: 14

        // === Onboarding View (when no Google accounts are connected) ===
        Item {
            visible: CalendarService.needsSetup
            Layout.fillWidth: true
            Layout.fillHeight: true

            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width - 16, 380)
                spacing: Constants.spaceMd

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 56
                    implicitHeight: 56
                    radius: 28
                    color: Theme.alpha(Theme.primary, Theme.isLight ? 0.16 : 0.20)

                    Icon {
                        anchors.centerIn: parent
                        icon: "calendar_month"
                        size: 28
                        filled: true
                        color: Theme.primary
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Connect Google Calendar"
                    color: Theme.textOnSurface
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeLg
                    font.weight: Font.DemiBold
                    horizontalAlignment: Text.AlignHCenter
                }

                Text {
                    Layout.fillWidth: true
                    text: "Sync & manage multiple Google accounts. Credentials stay untracked in ~/.local/state/quickshell/."
                    color: Theme.textOnSurfaceVariant
                    font.family: Constants.fontSans
                    font.pixelSize: Constants.fontSizeXs + 1
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                }

                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: stepsCol.implicitHeight + 20
                    radius: Constants.radiusSm
                    color: Theme.glassControlFill

                    ColumnLayout {
                        id: stepsCol
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 10
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            opacity: CalendarService.hasClient ? 0.55 : 1.0

                            Icon {
                                icon: CalendarService.hasClient ? "check_circle" : "looks_one"
                                size: 16
                                filled: true
                                color: Theme.primary
                            }

                            Text {
                                text: "calendar-sync.py --setup-client-file <client_secret.json>"
                                color: Theme.textOnSurface
                                font.family: Constants.fontMono
                                font.pixelSize: Constants.fontSizeXs - 1
                                wrapMode: Text.WrapAnywhere
                                Layout.fillWidth: true
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Icon {
                                icon: "looks_two"
                                size: 16
                                filled: true
                                color: Theme.primary
                            }

                            Text {
                                text: "calendar-sync.py --add-account"
                                color: Theme.textOnSurface
                                font.family: Constants.fontMono
                                font.pixelSize: Constants.fontSizeXs - 1
                                wrapMode: Text.WrapAnywhere
                                Layout.fillWidth: true
                            }
                        }
                    }
                }

                GlassButton {
                    Layout.alignment: Qt.AlignHCenter
                    icon: "refresh"
                    label: CalendarService.loading ? "Checking…" : "Check Again"
                    active: true
                    implicitHeight: 34
                    onClicked: CalendarService.refresh()
                }
            }
        }

        // === Connected Full-Tab Calendar ===
        ColumnLayout {
            visible: !CalendarService.needsSetup
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // Top Month Header + Navigation Bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                GlassButton {
                    icon: HostConfig.calendarShowAgenda ? "left_panel_close" : "left_panel_open"
                    iconOnly: true
                    iconSize: 17
                    active: HostConfig.calendarShowAgenda
                    implicitWidth: 28
                    implicitHeight: 28
                    onClicked: HostConfig.calendarShowAgenda = !HostConfig.calendarShowAgenda
                }

                Text {
                    text: root.monthNames[root.viewMonth - 1]
                    color: Theme.textOnSurface
                    font.family: Constants.fontSans
                    font.pixelSize: 20
                    font.weight: Font.DemiBold
                }

                Text {
                    text: String(root.viewYear)
                    color: Theme.textOnSurfaceVariant
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeMd
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                }

                Item { Layout.fillWidth: true }

                Text {
                    visible: CalendarService.errorText.length > 0 || CalendarService.lastUpdatedText.length > 0
                    textFormat: Text.PlainText
                    text: CalendarService.errorText.length > 0
                        ? CalendarService.errorText
                        : ("Synced " + CalendarService.lastUpdatedText)
                    color: CalendarService.errorText.length > 0
                        ? Theme.error
                        : Theme.alpha(Theme.textOnSurfaceVariant, 0.68)
                    font.family: Constants.fontMono
                    font.pixelSize: Constants.fontSizeXs - 2
                    elide: Text.ElideRight
                    Layout.maximumWidth: 135
                }

                GlassButton {
                    visible: !root.isViewingToday
                    label: "Today"
                    horizontalPadding: 10
                    verticalPadding: 3
                    implicitHeight: 28
                    onClicked: root.jumpToToday()
                }

                GlassButton {
                    icon: "chevron_left"
                    iconOnly: true
                    iconSize: 17
                    implicitWidth: 28
                    implicitHeight: 28
                    onClicked: root.stepMonth(-1)
                }

                GlassButton {
                    icon: "chevron_right"
                    iconOnly: true
                    iconSize: 17
                    implicitWidth: 28
                    implicitHeight: 28
                    onClicked: root.stepMonth(1)
                }

                GlassButton {
                    icon: "refresh"
                    iconOnly: true
                    iconSize: 15
                    implicitWidth: 28
                    implicitHeight: 28
                    opacity: CalendarService.loading ? 0.5 : 1.0
                    onClicked: CalendarService.refresh()
                }
            }

            // Main Full-Height Split: Left Events Well (toggleable) | Right Spacious Month Grid
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: HostConfig.calendarShowAgenda ? 12 : 0

                Behavior on spacing {
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                // === LEFT: Toggleable Selected Day Events / Up Next Well ===
                Rectangle {
                    id: agendaPane
                    Layout.preferredWidth: HostConfig.calendarShowAgenda ? 208 : 0
                    Layout.maximumWidth: Layout.preferredWidth
                    Layout.fillHeight: true
                    visible: Layout.preferredWidth > 1
                    opacity: HostConfig.calendarShowAgenda ? 1.0 : 0.0
                    clip: true
                    radius: 14
                    color: Theme.glassControlFill

                    Behavior on Layout.preferredWidth {
                        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                    }
                    Behavior on opacity {
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }

                    // Fixed-width inner container prevents text reflow while sliding open/closed
                    ColumnLayout {
                        x: 10
                        y: 10
                        width: 188
                        height: Math.max(0, agendaPane.height - 20)
                        spacing: 8

                        // Selected Date Heading + Event Count Pill + Add Event Button
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: root.formatSelectedHeading(root.selectedIso)
                                color: Theme.textOnSurface
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeSm
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Rectangle {
                                visible: root.selectedEvents.length > 0
                                implicitWidth: evCountLbl.implicitWidth + 10
                                implicitHeight: 19
                                radius: 9.5
                                color: Theme.alpha(Theme.primary, Theme.isLight ? 0.18 : 0.24)

                                Text {
                                    id: evCountLbl
                                    anchors.centerIn: parent
                                    text: String(root.selectedEvents.length)
                                    color: Theme.primary
                                    font.family: Constants.fontMono
                                    font.pixelSize: Constants.fontSizeXs - 2
                                    font.weight: Font.DemiBold
                                    font.features: ({ "tnum": 1 })
                                }
                            }

                            GlassButton {
                                visible: CalendarService.writableCalendars.length > 0
                                icon: root.composerOpen ? "close" : "add"
                                iconOnly: true
                                iconSize: 15
                                active: root.composerOpen
                                implicitWidth: 24
                                implicitHeight: 24
                                onClicked: {
                                    if (root.composerOpen) root.closeComposer();
                                    else root.openComposer();
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Theme.alpha(Theme.textOnSurface, 0.09)
                        }

                        // Selected Day Events List
                        ClippingRectangle {
                            visible: root.selectedEvents.length > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Constants.radiusSm
                            color: "transparent"

                            ListView {
                                id: agendaList
                                anchors.fill: parent
                                spacing: 6
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                keyNavigationEnabled: false
                                cacheBuffer: 120
                                model: root.selectedEvents

                                delegate: Rectangle {
                                    id: evCard
                                    required property var modelData
                                    readonly property bool expanded: root.expandedEventId === modelData.id
                                    readonly property bool isNow: root.isHappeningNow(modelData)
                                    readonly property color evColor: Qt.color(modelData.color || "#4285f4")

                                    width: ListView.view ? ListView.view.width : 0
                                    height: evCol.implicitHeight + 14
                                    radius: Constants.radiusSm
                                    color: evMouse.containsMouse
                                        ? Theme.glassControlHover
                                        : Theme.alpha(Theme.textOnSurface, Theme.isLight ? 0.04 : 0.045)

                                    Behavior on color { ColorAnimation { duration: Constants.animFast } }

                                    Rectangle {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 7
                                        anchors.top: parent.top
                                        anchors.topMargin: 8
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 8
                                        width: 3
                                        radius: 1.5
                                        color: evCard.evColor
                                    }

                                    ColumnLayout {
                                        id: evCol
                                        anchors.left: parent.left
                                        anchors.leftMargin: 16
                                        anchors.right: parent.right
                                        anchors.rightMargin: 8
                                        anchors.top: parent.top
                                        anchors.topMargin: 7
                                        spacing: 3

                                        // Time + optional NOW badge
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 5

                                            Text {
                                                text: evCard.modelData.allDay
                                                    ? "All day"
                                                    : (evCard.modelData.startTime + "–" + evCard.modelData.endTime)
                                                color: evCard.evColor
                                                font.family: Constants.fontMono
                                                font.pixelSize: Constants.fontSizeXs - 2
                                                font.weight: Font.DemiBold
                                                font.features: ({ "tnum": 1 })
                                                Layout.fillWidth: true
                                            }

                                            Rectangle {
                                                visible: evCard.isNow
                                                implicitWidth: nowLbl.implicitWidth + 8
                                                implicitHeight: 15
                                                radius: 7.5
                                                color: Theme.alpha(Theme.primary, Theme.isLight ? 0.24 : 0.30)

                                                Text {
                                                    id: nowLbl
                                                    anchors.centerIn: parent
                                                    text: "NOW"
                                                    color: Theme.primary
                                                    font.family: Constants.fontMono
                                                    font.pixelSize: Constants.fontSizeXs - 3
                                                    font.weight: Font.Bold
                                                }
                                            }
                                        }

                                        // Title
                                        Text {
                                            text: evCard.modelData.title
                                            textFormat: Text.PlainText
                                            color: Theme.textOnSurface
                                            font.family: Constants.fontSans
                                            font.pixelSize: Constants.fontSizeXs + 1
                                            font.weight: Font.DemiBold
                                            wrapMode: Text.Wrap
                                            maximumLineCount: evCard.expanded ? 4 : 2
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        // Calendar name
                                        Text {
                                            text: evCard.modelData.calendarName
                                            textFormat: Text.PlainText
                                            color: Theme.alpha(Theme.textOnSurfaceVariant, 0.78)
                                            font.family: Constants.fontSans
                                            font.pixelSize: Constants.fontSizeXs - 2
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        // Expanded Details
                                        ColumnLayout {
                                            visible: evCard.expanded
                                            Layout.fillWidth: true
                                            Layout.topMargin: 3
                                            spacing: 4

                                            RowLayout {
                                                visible: evCard.modelData.location.length > 0
                                                Layout.fillWidth: true
                                                spacing: 4

                                                Icon {
                                                    icon: "location_on"
                                                    size: 12
                                                    color: Theme.textOnSurfaceVariant
                                                }

                                                Text {
                                                    text: evCard.modelData.location
                                                    textFormat: Text.PlainText
                                                    color: Theme.textOnSurface
                                                    font.family: Constants.fontSans
                                                    font.pixelSize: Constants.fontSizeXs - 1
                                                    wrapMode: Text.WordWrap
                                                    Layout.fillWidth: true
                                                }
                                            }

                                            Text {
                                                visible: evCard.modelData.description.length > 0
                                                text: evCard.modelData.description
                                                textFormat: Text.PlainText
                                                color: Theme.textOnSurfaceVariant
                                                font.family: Constants.fontSans
                                                font.pixelSize: Constants.fontSizeXs - 1
                                                wrapMode: Text.WordWrap
                                                maximumLineCount: 3
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            Text {
                                                visible: CalendarService.accounts.length > 1
                                                textFormat: Text.PlainText
                                                text: evCard.modelData.account
                                                color: Theme.alpha(Theme.textOnSurfaceVariant, 0.70)
                                                font.family: Constants.fontMono
                                                font.pixelSize: Constants.fontSizeXs - 3
                                                elide: Text.ElideRight
                                                Layout.fillWidth: true
                                            }

                                            RowLayout {
                                                visible: evCard.modelData.meetLink.length > 0 || evCard.modelData.htmlLink.length > 0
                                                Layout.fillWidth: true
                                                Layout.topMargin: 2
                                                spacing: 5

                                                GlassButton {
                                                    visible: evCard.modelData.meetLink.length > 0
                                                    icon: "videocam"
                                                    label: "Join"
                                                    active: true
                                                    iconSize: 12
                                                    horizontalPadding: 8
                                                    verticalPadding: 2
                                                    implicitHeight: 23
                                                    onClicked: CalendarService.openUrl(evCard.modelData.meetLink)
                                                }

                                                GlassButton {
                                                    visible: evCard.modelData.htmlLink.length > 0
                                                    icon: "open_in_new"
                                                    label: "Open"
                                                    iconSize: 12
                                                    horizontalPadding: 7
                                                    verticalPadding: 2
                                                    implicitHeight: 23
                                                    onClicked: CalendarService.openUrl(evCard.modelData.htmlLink)
                                                }

                                                Item { Layout.fillWidth: true }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: evMouse
                                        anchors.fill: parent
                                        z: -1
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.expandedEventId = evCard.expanded ? "" : evCard.modelData.id;
                                        }
                                    }
                                }
                            }
                        }

                        // Empty day message centered in the expanded view
                        Item {
                            visible: root.selectedEvents.length === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Text {
                                anchors.centerIn: parent
                                text: "No events"
                                color: Theme.textOnSurfaceVariant
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeXs + 1
                                font.weight: Font.Medium
                            }
                        }

                        // === Bottom Add Event Section ===
                        Rectangle {
                            id: composerCard
                            visible: root.composerOpen
                            Layout.fillWidth: true
                            implicitHeight: composerCol.implicitHeight + 16
                            radius: 11
                            color: Theme.alpha(Theme.textOnSurface, Theme.isLight ? 0.055 : 0.065)

                            ColumnLayout {
                                id: composerCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 8
                                spacing: 6

                                // 1. Calendar Selector
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 26
                                    radius: 7
                                    color: calBtnMouse.containsMouse
                                        ? Theme.glassControlHover
                                        : Theme.glassControlFill

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 6
                                        spacing: 6

                                        Rectangle {
                                            width: 8
                                            height: 8
                                            radius: 4
                                            color: root.selectedCalendarObj
                                                ? Qt.color(root.selectedCalendarObj.color || "#4285f4")
                                                : Theme.primary
                                        }

                                        Text {
                                            text: root.selectedCalendarObj ? root.selectedCalendarObj.name : "Calendar"
                                            textFormat: Text.PlainText
                                            color: Theme.textOnSurface
                                            font.family: Constants.fontSans
                                            font.pixelSize: Constants.fontSizeXs - 1
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Icon {
                                            visible: CalendarService.writableCalendars.length > 1
                                            icon: root.calendarPickerOpen ? "expand_less" : "expand_more"
                                            size: 14
                                            color: Theme.textOnSurfaceVariant
                                        }
                                    }

                                    MouseArea {
                                        id: calBtnMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: CalendarService.writableCalendars.length > 1
                                            ? Qt.PointingHandCursor
                                            : Qt.ArrowCursor
                                        onClicked: {
                                            if (CalendarService.writableCalendars.length > 1) {
                                                root.calendarPickerOpen = !root.calendarPickerOpen;
                                            }
                                        }
                                    }
                                }

                                // Inline Calendar Picker List
                                Rectangle {
                                    visible: root.calendarPickerOpen && CalendarService.writableCalendars.length > 1
                                    Layout.fillWidth: true
                                    implicitHeight: Math.min(82, calListCol.implicitHeight + 6)
                                    radius: 7
                                    color: Theme.glassWellFill
                                    clip: true

                                    Flickable {
                                        anchors.fill: parent
                                        anchors.margins: 3
                                        contentWidth: width
                                        contentHeight: calListCol.implicitHeight
                                        boundsBehavior: Flickable.StopAtBounds
                                        clip: true

                                        Column {
                                            id: calListCol
                                            width: parent.width
                                            spacing: 2

                                            Repeater {
                                                model: CalendarService.writableCalendars

                                                delegate: Rectangle {
                                                    id: calOpt
                                                    required property var modelData
                                                    readonly property bool isChosen: root.selectedCalendarObj
                                                        && root.selectedCalendarObj.key === modelData.key

                                                    width: calListCol.width
                                                    height: 24
                                                    radius: 6
                                                    color: calOptMouse.containsMouse
                                                        ? Theme.glassControlHover
                                                        : (isChosen ? Theme.alpha(Theme.primary, 0.16) : "transparent")

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.leftMargin: 6
                                                        anchors.rightMargin: 6
                                                        spacing: 6

                                                        Rectangle {
                                                            width: 7
                                                            height: 7
                                                            radius: 3.5
                                                            color: Qt.color(calOpt.modelData.color || "#4285f4")
                                                        }

                                                        Text {
                                                            text: calOpt.modelData.name
                                                            textFormat: Text.PlainText
                                                            color: calOpt.isChosen ? Theme.primary : Theme.textOnSurface
                                                            font.family: Constants.fontSans
                                                            font.pixelSize: Constants.fontSizeXs - 1
                                                            font.weight: calOpt.isChosen ? Font.DemiBold : Font.Normal
                                                            elide: Text.ElideRight
                                                            Layout.fillWidth: true
                                                        }

                                                        Icon {
                                                            visible: calOpt.isChosen
                                                            icon: "check"
                                                            size: 12
                                                            color: Theme.primary
                                                        }
                                                    }

                                                    MouseArea {
                                                        id: calOptMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            root.selectedCalendarKey = calOpt.modelData.key;
                                                            root.calendarPickerOpen = false;
                                                            titleInput.forceActiveFocus();
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // 2. Event Title Input
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 28
                                    radius: 7
                                    color: Theme.glassControlFill
                                    border.width: titleInput.activeFocus ? 1 : 0
                                    border.color: Theme.primary

                                    Text {
                                        visible: titleInput.text.length === 0
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        verticalAlignment: Text.AlignVCenter
                                        text: "Event title…"
                                        color: Theme.alpha(Theme.textOnSurfaceVariant, 0.65)
                                        font.family: Constants.fontSans
                                        font.pixelSize: Constants.fontSizeXs
                                    }

                                    TextInput {
                                        id: titleInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        verticalAlignment: TextInput.AlignVCenter
                                        clip: true
                                        color: Theme.textOnSurface
                                        selectionColor: Theme.alpha(Theme.primary, 0.35)
                                        selectedTextColor: Theme.textOnSurface
                                        font.family: Constants.fontSans
                                        font.pixelSize: Constants.fontSizeXs
                                        text: ""
                                        onTextEdited: {
                                            root.draftTitle = text;
                                            if (root.localError.length > 0) root.localError = "";
                                        }
                                        Keys.onUpPressed: (event) => { event.accepted = true; }
                                        Keys.onDownPressed: (event) => { event.accepted = true; }
                                        Keys.onEscapePressed: (event) => {
                                            root.closeComposer();
                                            event.accepted = true;
                                        }
                                        onAccepted: root.submitEvent()
                                    }
                                }

                                // 3. Time of Day (Start – End + All day toggle)
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 4

                                    // Start Time
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 26
                                        radius: 7
                                        color: Theme.glassControlFill
                                        opacity: root.draftAllDay ? 0.38 : 1.0
                                        border.width: startTimeInput.activeFocus ? 1 : 0
                                        border.color: Theme.primary

                                        WheelStepper { id: startWheel }
                                        WheelHandler {
                                            enabled: !root.draftAllDay
                                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                            onWheel: (event) => {
                                                const n = startWheel.steps(event);
                                                if (n !== 0) root.stepDraftTime(true, n * 15);
                                            }
                                        }

                                        TextInput {
                                            id: startTimeInput
                                            anchors.fill: parent
                                            horizontalAlignment: TextInput.AlignHCenter
                                            verticalAlignment: TextInput.AlignVCenter
                                            enabled: !root.draftAllDay
                                            maximumLength: 5
                                            color: Theme.textOnSurface
                                            selectionColor: Theme.alpha(Theme.primary, 0.35)
                                            selectedTextColor: Theme.textOnSurface
                                            font.family: Constants.fontMono
                                            font.pixelSize: Constants.fontSizeXs - 1
                                            font.features: ({ "tnum": 1 })
                                            text: "09:00"
                                            onTextEdited: root.draftStartTime = text
                                            Keys.onUpPressed: (event) => {
                                                root.stepDraftTime(true, 15);
                                                event.accepted = true;
                                            }
                                            Keys.onDownPressed: (event) => {
                                                root.stepDraftTime(true, -15);
                                                event.accepted = true;
                                            }
                                            Keys.onEscapePressed: (event) => {
                                                root.closeComposer();
                                                event.accepted = true;
                                            }
                                            onAccepted: root.submitEvent()
                                        }
                                    }

                                    Text {
                                        text: "–"
                                        color: Theme.textOnSurfaceVariant
                                        opacity: root.draftAllDay ? 0.38 : 0.85
                                        font.family: Constants.fontMono
                                        font.pixelSize: Constants.fontSizeXs
                                    }

                                    // End Time
                                    Rectangle {
                                        Layout.fillWidth: true
                                        implicitHeight: 26
                                        radius: 7
                                        color: Theme.glassControlFill
                                        opacity: root.draftAllDay ? 0.38 : 1.0
                                        border.width: endTimeInput.activeFocus ? 1 : 0
                                        border.color: Theme.primary

                                        WheelStepper { id: endWheel }
                                        WheelHandler {
                                            enabled: !root.draftAllDay
                                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                            onWheel: (event) => {
                                                const n = endWheel.steps(event);
                                                if (n !== 0) root.stepDraftTime(false, n * 15);
                                            }
                                        }

                                        TextInput {
                                            id: endTimeInput
                                            anchors.fill: parent
                                            horizontalAlignment: TextInput.AlignHCenter
                                            verticalAlignment: TextInput.AlignVCenter
                                            enabled: !root.draftAllDay
                                            maximumLength: 5
                                            color: Theme.textOnSurface
                                            selectionColor: Theme.alpha(Theme.primary, 0.35)
                                            selectedTextColor: Theme.textOnSurface
                                            font.family: Constants.fontMono
                                            font.pixelSize: Constants.fontSizeXs - 1
                                            font.features: ({ "tnum": 1 })
                                            text: "10:00"
                                            onTextEdited: root.draftEndTime = text
                                            Keys.onUpPressed: (event) => {
                                                root.stepDraftTime(false, 15);
                                                event.accepted = true;
                                            }
                                            Keys.onDownPressed: (event) => {
                                                root.stepDraftTime(false, -15);
                                                event.accepted = true;
                                            }
                                            Keys.onEscapePressed: (event) => {
                                                root.closeComposer();
                                                event.accepted = true;
                                            }
                                            onAccepted: root.submitEvent()
                                        }

                                        // Ends on the next day
                                        Text {
                                            visible: root.draftEndsNextDay
                                            anchors.right: parent.right
                                            anchors.rightMargin: 2
                                            anchors.top: parent.top
                                            anchors.topMargin: 2
                                            text: "+1"
                                            color: Theme.primary
                                            font.family: Constants.fontMono
                                            font.pixelSize: Constants.fontSizeXs - 3
                                            font.weight: Font.DemiBold
                                        }
                                    }

                                    // All-day Toggle Chip
                                    Rectangle {
                                        implicitWidth: allDayLbl.implicitWidth + 12
                                        implicitHeight: 26
                                        radius: 7
                                        color: root.draftAllDay
                                            ? Theme.alpha(Theme.primary, Theme.isLight ? 0.22 : 0.28)
                                            : (allDayMouse.containsMouse ? Theme.glassControlHover : Theme.glassControlFill)

                                        Text {
                                            id: allDayLbl
                                            anchors.centerIn: parent
                                            text: "All day"
                                            color: root.draftAllDay ? Theme.primary : Theme.textOnSurfaceVariant
                                            font.family: Constants.fontSans
                                            font.pixelSize: Constants.fontSizeXs - 2
                                            font.weight: root.draftAllDay ? Font.DemiBold : Font.Medium
                                        }

                                        MouseArea {
                                            id: allDayMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.draftAllDay = !root.draftAllDay
                                        }
                                    }
                                }

                                // 4. Color Selector (Calendar default + 11 Google Calendar event colors)
                                Grid {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.topMargin: 2
                                    columns: 6
                                    columnSpacing: 10
                                    rowSpacing: 6

                                    Repeater {
                                        model: root.googleColorSwatches

                                        delegate: Item {
                                            id: swatchItem
                                            required property var modelData
                                            readonly property bool isSelected: root.draftColorId === modelData.id
                                            readonly property string resolvedHex: modelData.hex.length > 0
                                                ? modelData.hex
                                                : (root.selectedCalendarObj ? (root.selectedCalendarObj.color || "#4285f4") : "#4285f4")

                                            width: 18
                                            height: 18

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 18
                                                height: 18
                                                radius: 9
                                                antialiasing: true
                                                color: Qt.color(swatchItem.resolvedHex)
                                                transformOrigin: Item.Center
                                                scale: swatchItem.isSelected ? 1.0 : 0.78

                                                Behavior on scale {
                                                    NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                                                }

                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 9
                                                    antialiasing: true
                                                    color: "transparent"
                                                    border.width: 2
                                                    border.color: Theme.isLight ? Theme.textOnSurface : "#ffffff"
                                                    opacity: swatchItem.isSelected ? 1.0 : 0.0

                                                    Behavior on opacity {
                                                        NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.draftColorId = swatchItem.modelData.id
                                            }
                                        }
                                    }
                                }

                                // Inline Validation / API Error
                                Text {
                                    readonly property string msg: root.localError.length > 0
                                        ? root.localError
                                        : CalendarService.createError
                                    visible: msg.length > 0
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    text: msg
                                    color: Theme.error
                                    font.family: Constants.fontSans
                                    font.pixelSize: Constants.fontSizeXs - 2
                                    wrapMode: Text.WordWrap
                                }

                                // 5. Action Buttons
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 2
                                    spacing: 6

                                    GlassButton {
                                        Layout.fillWidth: true
                                        label: "Cancel"
                                        horizontalPadding: 6
                                        verticalPadding: 2
                                        implicitHeight: 26
                                        enabled: !CalendarService.creating
                                        onClicked: root.closeComposer()
                                    }

                                    GlassButton {
                                        Layout.fillWidth: true
                                        label: CalendarService.creating ? "Adding…" : "Add"
                                        active: true
                                        horizontalPadding: 6
                                        verticalPadding: 2
                                        implicitHeight: 26
                                        enabled: !CalendarService.creating && root.draftTitle.trim().length > 0
                                        opacity: enabled ? 1.0 : 0.55
                                        onClicked: root.submitEvent()
                                    }
                                }
                            }
                        }
                    }
                }

                // === RIGHT: Big Full-Height 7x6 Calendar Grid ===
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 8

                    // Weekday Labels (Monday-first)
                    GridLayout {
                        Layout.fillWidth: true
                        columns: 7
                        columnSpacing: 5

                        Repeater {
                            model: root.headerWeekdays

                            delegate: Text {
                                required property string modelData
                                Layout.fillWidth: true
                                text: modelData
                                color: Theme.alpha(Theme.textOnSurfaceVariant, 0.78)
                                font.family: Constants.fontSans
                                font.pixelSize: Constants.fontSizeXs
                                font.weight: Font.DemiBold
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }

                    // 7x6 Day Grid with mouse-wheel month switching
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        // Qt reports a plain mouse wheel as a touchpad here, which WheelHandler ignores by default
                        WheelStepper { id: monthWheel }
                        WheelHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: (event) => {
                                const n = monthWheel.steps(event);
                                if (n !== 0) root.stepMonth(-n);
                            }
                        }

                        GridLayout {
                            id: dayGrid
                            anchors.fill: parent
                            columns: 7
                            rowSpacing: 6
                            columnSpacing: 5

                            Repeater {
                                model: 42

                                // The same 42 cells stay for every month; only their day changes
                                delegate: Item {
                                    id: dayCell
                                    required property int index
                                    readonly property var modelData: root.monthCells[dayCell.index]
                                    readonly property bool isToday: modelData.iso === root._todayIso
                                    readonly property bool isSelected: modelData.iso === root.selectedIso
                                    readonly property bool isHovered: cellMouse.containsMouse
                                    readonly property var dayEvents: CalendarService.eventsForDate(modelData.iso).slice(0, 3)

                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    opacity: modelData.inMonth ? 1.0 : 0.34

                                    // Reading modelData writes the value again on a month change, which stops a running fade
                                    scale: {
                                        const _d = dayCell.modelData;
                                        return cellMouse.pressed ? 0.93 : 1.0;
                                    }
                                    Behavior on scale { enabled: !root._snapCells; NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                                    // Base / hover / selected backing (native Rectangle, zero FBO)
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 12
                                        visible: !dayCell.isToday
                                        color: {
                                            const _d = dayCell.modelData;
                                            return dayCell.isSelected
                                                ? Theme.alpha(Theme.primary, Theme.isLight ? 0.22 : 0.26)
                                                : (dayCell.isHovered
                                                    ? Theme.glassControlHover
                                                    : Theme.alpha(Theme.textOnSurface, Theme.isLight ? 0.032 : 0.028));
                                        }
                                        border.width: dayCell.isSelected ? 1.5 : 0
                                        border.color: dayCell.isSelected ? Theme.primary : "transparent"

                                        Behavior on color { enabled: !root._snapCells; ColorAnimation { duration: Constants.animFast } }
                                    }

                                    // Today active gradient tile
                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 12
                                        visible: dayCell.isToday
                                        border.width: dayCell.isSelected ? 1.5 : 0
                                        border.color: Theme.isLight ? Theme.textOnSurface : "#ffffff"

                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0.0; color: Theme.primary }
                                            GradientStop { position: 1.0; color: Theme.tertiary }
                                        }
                                    }

                                    Text {
                                        id: dayNumText
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.top: parent.top
                                        anchors.topMargin: 4
                                        text: dayCell.modelData.day
                                        color: dayCell.isToday
                                            ? (Theme.isLight ? Theme.textOnPrimary : "#0b1018")
                                            : Theme.textOnSurface
                                        font.family: Constants.fontSans
                                        font.pixelSize: Constants.fontSizeSm
                                        font.weight: (dayCell.isToday || dayCell.isSelected) ? Font.DemiBold : Font.Medium
                                        font.features: ({ "tnum": 1 })
                                    }

                                    // Up to 3 stacked rounded mini event pills with titles
                                    Column {
                                        visible: dayCell.dayEvents.length > 0
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.leftMargin: 3
                                        anchors.rightMargin: 3
                                        anchors.top: dayNumText.bottom
                                        anchors.topMargin: 3
                                        spacing: 2

                                        Repeater {
                                            model: dayCell.dayEvents

                                            delegate: Rectangle {
                                                id: evPill
                                                required property var modelData
                                                readonly property string pillHex: modelData.color || "#4285f4"

                                                width: parent.width
                                                height: 11
                                                radius: 3.5
                                                color: Theme.alpha(Qt.color(pillHex), dayCell.isToday ? 0.96 : 0.90)

                                                Text {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 3
                                                    anchors.rightMargin: 3
                                                    verticalAlignment: Text.AlignVCenter
                                                    text: evPill.modelData.title
                                                    textFormat: Text.PlainText
                                                    color: root.contrastInk(evPill.pillHex)
                                                    font.family: Constants.fontSans
                                                    font.pixelSize: 8
                                                    font.weight: Font.DemiBold
                                                    elide: Text.ElideRight
                                                }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: cellMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.selectDate(dayCell.modelData.iso, dayCell.modelData.year, dayCell.modelData.month)
                                        onDoubleClicked: {
                                            root.selectDate(dayCell.modelData.iso, dayCell.modelData.year, dayCell.modelData.month);
                                            HostConfig.calendarShowAgenda = true;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
