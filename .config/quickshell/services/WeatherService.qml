pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    // Where to get the weather for (Open-Meteo metric, no API key required). Kept out of the shell's own files,
    // which are public, in location.json in the state folder:
    //   { "name": "Madrid", "country": "Spain", "latitude": 40.4168, "longitude": -3.7038 }
    property var _location: null        // null = no valid file
    readonly property string fullLocation: _location
        ? [_location.name, _location.country].filter(Boolean).join(", ")
        : "No location set"

    property bool ready: false
    property bool loading: false
    property string errorText: ""

    property real tempC: 0
    property real feelsLikeC: 0
    property int humidity: 0
    property int windKmh: 0
    property int weatherCode: 0
    property bool isDay: true
    property real highC: 0
    property real lowC: 0
    property var hourly: []             // Next 6 hours: [{ hour, icon, tempC, precip }]
    property var forecast: []           // Next 3 days: [{ day, icon, highC, lowC }]
    property string lastUpdatedText: ""

    readonly property int _refreshMs: 30 * 60 * 1000
    property real _nextFetch: 0         // Wall clock, because timers stand still during suspend
    property int _failures: 0           // In a row

    readonly property string conditionLabel: _wmoLabel(weatherCode)
    readonly property string conditionIcon: _wmoIcon(weatherCode, isDay)

    readonly property string _apiUrl: "https://api.open-meteo.com/v1/forecast"
        + "?latitude=" + (_location ? _location.latitude : "")
        + "&longitude=" + (_location ? _location.longitude : "")
        + "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day"
        + "&hourly=temperature_2m,weather_code,precipitation_probability,is_day"
        + "&daily=weather_code,temperature_2m_max,temperature_2m_min"
        + "&timezone=Europe%2FMadrid&forecast_days=4&forecast_hours=8"

    function _wmoLabel(code: int): string {
        if (code === 0) return "Clear";
        if (code === 1) return "Mostly Clear";
        if (code === 2) return "Partly Cloudy";
        if (code === 3) return "Overcast";
        if (code === 45 || code === 48) return "Foggy";
        if (code >= 51 && code <= 55) return "Drizzle";
        if (code === 56 || code === 57) return "Freezing Drizzle";
        if (code >= 61 && code <= 65) return "Rain";
        if (code === 66 || code === 67) return "Freezing Rain";
        if (code >= 71 && code <= 77) return "Snow";
        if (code >= 80 && code <= 82) return "Showers";
        if (code === 85 || code === 86) return "Snow Showers";
        if (code === 95) return "Thunderstorm";
        if (code === 96 || code === 99) return "Storm & Hail";
        return "Weather";
    }

    function _wmoIcon(code: int, daytime: bool): string {
        if (code === 0 || code === 1) return daytime ? "sunny" : "clear_night";
        if (code === 2) return daytime ? "partly_cloudy_day" : "partly_cloudy_night";
        if (code === 3) return "cloud";
        if (code === 45 || code === 48) return "foggy";
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82)) return "rainy";
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return "weather_snowy";
        if (code >= 95) return "thunderstorm";
        return "cloud";
    }

    function _weekdayShort(isoDate: string): string {
        if (!isoDate || isoDate.length < 10) return "";
        const parts = isoDate.split("-");
        const d = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10));
        const names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        return isNaN(d.getDay()) ? "" : names[d.getDay()];
    }

    function _parseWeather(raw: string): bool {
        if (!raw || raw.trim().length === 0) return false;
        try {
            const data = JSON.parse(raw);
            if (!data || !data.current) return false;
            const cur = data.current;

            tempC = Number(cur.temperature_2m || 0);
            feelsLikeC = Number(cur.apparent_temperature ?? tempC);
            humidity = Math.round(Number(cur.relative_humidity_2m || 0));
            windKmh = Math.round(Number(cur.wind_speed_10m || 0));
            weatherCode = parseInt(cur.weather_code, 10) || 0;
            isDay = Number(cur.is_day) !== 0;

            const nextHours = [];
            const hr = data.hourly;
            if (hr && Array.isArray(hr.time)) {
                const startIdx = hr.time.length > 1 ? 1 : 0;
                const endIdx = Math.min(hr.time.length, startIdx + 6);
                for (let i = startIdx; i < endIdx; i++) {
                    const tStr = String(hr.time[i] || "");
                    const hhmm = tStr.length >= 16 ? tStr.slice(11, 16) : tStr;
                    const hc = parseInt(hr.weather_code[i], 10) || 0;
                    const hDay = hr.is_day ? (Number(hr.is_day[i]) !== 0) : true;
                    nextHours.push({
                        hour: hhmm,
                        icon: _wmoIcon(hc, hDay),
                        tempC: Math.round(Number(hr.temperature_2m[i] || 0)),
                        precip: hr.precipitation_probability ? Math.round(Number(hr.precipitation_probability[i] || 0)) : 0
                    });
                }
            }
            hourly = nextHours;

            const daily = data.daily;
            const nextDays = [];
            if (daily && Array.isArray(daily.time) && daily.time.length > 0) {
                highC = Number(daily.temperature_2m_max[0] ?? tempC);
                lowC = Number(daily.temperature_2m_min[0] ?? tempC);
                for (let i = 1; i < Math.min(4, daily.time.length); i++) {
                    const dc = parseInt(daily.weather_code[i], 10) || 0;
                    nextDays.push({
                        day: _weekdayShort(daily.time[i]),
                        icon: _wmoIcon(dc, true),
                        highC: Math.round(Number(daily.temperature_2m_max[i] || 0)),
                        lowC: Math.round(Number(daily.temperature_2m_min[i] || 0))
                    });
                }
            }
            forecast = nextDays;

            const now = new Date();
            const hh = now.getHours();
            const mm = now.getMinutes();
            lastUpdatedText = (hh < 10 ? "0" + hh : hh) + ":" + (mm < 10 ? "0" + mm : mm);
            errorText = "";
            ready = true;
            return true;
        } catch (e) {
            return false;
        }
    }

    FileView {
        path: Constants.weatherLocationPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root._applyLocation(text())
        onLoadFailed: root._applyLocation("")
    }

    function _applyLocation(raw: string): void {
        let next = null;
        try {
            const data = JSON.parse(raw);
            if (Number.isFinite(data.latitude) && Number.isFinite(data.longitude)) next = data;
        } catch (e) {}
        const url = _apiUrl;
        _location = next;
        if (!next) {
            ready = false;
            retryTimer.stop();
            errorText = "Add yours to ~/.local/state/quickshell/location.json";
        } else if (_apiUrl !== url) {
            ready = false;
            errorText = "";
            _failures = 0;
            refresh();
        }
    }

    property string _fetchedUrl: ""

    Process {
        id: fetchProc
        command: ["curl", "-fsSL", "--max-time", "8", root._apiUrl]
        stdout: StdioCollector { id: fetchOut }
        onExited: (code) => {
            root.loading = false;
            // The location changed during the request: drop the answer and ask again
            if (root._fetchedUrl !== root._apiUrl) {
                root.refresh();
                return;
            }
            let delay = root._refreshMs;
            if (code === 0 && root._parseWeather(fetchOut.text)) {
                root._failures = 0;
                retryTimer.stop();
            } else {
                root.errorText = code !== 0 ? "Offline" : "Unable to load weather";
                delay = Math.min(10 * 60 * 1000, 30000 * Math.pow(2, root._failures));
                root._failures++;
                retryTimer.interval = delay;
                retryTimer.restart();
            }
            root._nextFetch = Date.now() + delay;
        }
    }

    // 30-minute automatic refresh, checked once a minute (also catches up after suspend or a clock change)
    Connections {
        target: TimeService
        function onNowChanged() {
            const wait = root._nextFetch - Date.now();
            if (wait <= 0 || wait > root._refreshMs) root.refresh();
        }
    }

    // After a failure: 30 s, 1 min, 2 min... up to 10 min
    Timer {
        id: retryTimer
        repeat: false
        onTriggered: root.refresh()
    }

    function refresh(): void {
        if (!_location || fetchProc.running) return;
        loading = true;
        _fetchedUrl = _apiUrl;
        fetchProc.running = true;
    }
}
