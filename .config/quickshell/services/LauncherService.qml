pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    // Mode registry (used by prefix detection, Tab/Arrow cycling, and spectrum divider)
    readonly property var modes: [
        { id: "apps",      label: "Apps",      prefix: "",   icon: "search",         placeholder: "Search apps…" },
        { id: "calc",      label: "Calc",      prefix: "=",  icon: "calculate",      placeholder: "Calculate or convert…" },
        { id: "emoji",     label: "Emoji",     prefix: ":",  icon: "mood",           placeholder: "Search emoji…" },
        { id: "clipboard", label: "Clipboard", prefix: ";",  icon: "content_paste",  placeholder: "Search clipboard…" },
        { id: "wallpaper", label: "Wallpaper", prefix: "w ", icon: "wallpaper",      placeholder: "Search wallpapers…" },
        { id: "commands",  label: "Commands",  prefix: ">",  icon: "terminal",       placeholder: "Run command…" }
    ]

    // Provider data changed under the current query (the panel keeps its selection)
    signal resultsUpdated(string modeId)

    property bool _appsIndexed: false
    property var _appCatalog: []
    property int catalogVersion: 0

    // Lazy Emoji catalog (loaded on first `:` open from assets/emoji.json)
    readonly property var emojiCategories: [
        { id: "recent",   label: "Recent",   icon: "schedule" },
        { id: "people",   label: "People",   icon: "mood" },
        { id: "nature",   label: "Nature",   icon: "pets" },
        { id: "food",     label: "Food",     icon: "restaurant" },
        { id: "activity", label: "Activity", icon: "sports_soccer" },
        { id: "travel",   label: "Travel",   icon: "flight" },
        { id: "objects",  label: "Objects",  icon: "lightbulb" },
        { id: "symbols",  label: "Symbols",  icon: "interests" },
        { id: "flags",    label: "Flags",    icon: "flag" }
    ]
    property string emojiCategory: "people"
    property bool _emojisRequested: false
    property bool _emojisLoaded: false
    property var _emojiCatalog: []

    function setEmojiCategory(catId: string): void {
        if (emojiCategory !== catId) {
            emojiCategory = catId;
        }
    }

    function stepEmojiCategory(delta: int): void {
        const cats = emojiCategories;
        let idx = 0;
        for (let i = 0; i < cats.length; i++) {
            if (cats[i].id === emojiCategory) {
                idx = i;
                break;
            }
        }
        const nextIdx = (idx + delta + cats.length) % cats.length;
        setEmojiCategory(cats[nextIdx].id);
    }

    // Calculator live state
    property string _calcPendingExpr: ""
    property string _calcLastExpr: ""
    property string _calcLastResult: ""
    property bool _calcBusy: false
    property var calcHistory: []     // [{ expr, result }] (session-scoped, max 12)

    // Persisted frecency store: { apps: { id: { count, lastUsed } }, emoji: {...}, commands: {...} }
    property var frecencyData: ({ apps: {}, emoji: {}, commands: {} })
    property bool _suppressFrecencyReload: false

    function modeMeta(modeId: string): var {
        for (let i = 0; i < modes.length; i++) {
            if (modes[i].id === modeId) return modes[i];
        }
        return modes[0];
    }

    // Six harmonized matugen-driven accents (one per Spotlight section)
    function modeColor(modeId: string): color {
        if (modeId === "calc") return Theme.tertiary;
        if (modeId === "emoji") return Theme.mixColor(Theme.primary, Theme.error, 0.55);
        if (modeId === "clipboard") return Theme.secondary;
        if (modeId === "wallpaper") return Theme.mixColor(Theme.primary, Theme.tertiary, 0.50);
        if (modeId === "commands") return Theme.error;
        return Theme.primary;
    }

    function copyText(text: string, autoPaste: bool): void {
        ClipboardService.copyText(text, autoPaste);
    }

    // === Frecency persistence (~/.local/state/quickshell/frecency.json) ===
    Timer {
        id: frecencySaveTimer
        interval: 150
        repeat: false
        onTriggered: {
            root._suppressFrecencyReload = true;
            frecencyFile.setText(JSON.stringify(root.frecencyData, null, 2));
            frecencyReloadGuard.restart();
        }
    }

    Timer {
        id: frecencyReloadGuard
        interval: 350
        repeat: false
        onTriggered: root._suppressFrecencyReload = false
    }

    FileView {
        id: frecencyFile
        path: Constants.frecencyPath
        watchChanges: true
        atomicWrites: true

        onFileChanged: {
            if (!root._suppressFrecencyReload && !frecencySaveTimer.running) {
                reload();
            }
        }
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    root.frecencyData = {
                        apps: (parsed.apps && typeof parsed.apps === "object") ? parsed.apps : {},
                        emoji: (parsed.emoji && typeof parsed.emoji === "object") ? parsed.emoji : {},
                        commands: (parsed.commands && typeof parsed.commands === "object") ? parsed.commands : {}
                    };
                }
            } catch (e) {
                console.warn("LauncherService: failed to parse frecency.json:", e);
            }
        }
    }

    function frecencyScore(bucket: string, key: string): real {
        if (!key || !frecencyData || !frecencyData[bucket]) return 0;
        const rec = frecencyData[bucket][key];
        if (!rec || !rec.count) return 0;

        const now = Math.floor(Date.now() / 1000);
        const ageSec = Math.max(0, now - (rec.lastUsed || 0));
        let weight = 0.4;
        if (ageSec < 3600) weight = 4.0;
        else if (ageSec < 86400) weight = 2.2;
        else if (ageSec < 604800) weight = 1.3;
        else if (ageSec < 2592000) weight = 0.75;

        return Math.log2(rec.count + 1) * 22.0 * weight;
    }

    function recordUsage(bucket: string, key: string): void {
        if (!bucket || !key) return;
        const cur = frecencyData || { apps: {}, emoji: {}, commands: {} };
        const next = {
            apps: Object.assign({}, cur.apps || {}),
            emoji: Object.assign({}, cur.emoji || {}),
            commands: Object.assign({}, cur.commands || {})
        };
        if (!next[bucket]) next[bucket] = {};
        const prev = next[bucket][key] || { count: 0, lastUsed: 0 };
        next[bucket][key] = {
            count: (prev.count || 0) + 1,
            lastUsed: Math.floor(Date.now() / 1000)
        };
        frecencyData = next;
        frecencySaveTimer.restart();
    }

    // === Lazy DesktopEntries indexing ===
    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root._appsIndexed = false;
            if (HostConfig.launcherVisible) {
                root.rebuildAppCatalog();
            }
        }
    }

    function ensureAppsLoaded(): void {
        if (!_appsIndexed) {
            rebuildAppCatalog();
        }
    }

    function _resolveIcon(iconName: string): string {
        if (!iconName || iconName.length === 0) return "";
        if (iconName.startsWith("/") || iconName.startsWith("file://")) {
            return iconName.startsWith("file://") ? iconName : ("file://" + iconName);
        }
        const resolved = Quickshell.iconPath(iconName, true);
        return resolved ? resolved : "";
    }

    function _extractExecBase(entry: var): string {
        if (entry.command && entry.command.length > 0) {
            const first = String(entry.command[0] || "");
            const parts = first.split("/");
            return parts[parts.length - 1].toLowerCase();
        }
        if (entry.execString) {
            const token = String(entry.execString).trim().split(/\s+/)[0] || "";
            const parts = token.split("/");
            return parts[parts.length - 1].toLowerCase();
        }
        return "";
    }

    function rebuildAppCatalog(): void {
        const list = DesktopEntries.applications ? DesktopEntries.applications.values : [];
        const seen = {};
        const out = [];

        for (let i = 0; i < list.length; i++) {
            const e = list[i];
            if (!e || e.noDisplay) continue;
            const name = (e.name || "").trim();
            if (name.length === 0) continue;

            const id = e.id || name;
            if (seen[id]) continue;
            seen[id] = true;

            const generic = (e.genericName || "").trim();
            const comment = (e.comment || "").trim();
            const subtitle = (generic.length > 0 && generic.toLowerCase() !== name.toLowerCase())
                ? generic
                : (comment.length > 0 && comment.toLowerCase() !== name.toLowerCase() ? comment : "");

            // Qt string lists, not JS arrays: Array.isArray() is false for them
            const kw = (e.keywords && e.keywords.length > 0) ? e.keywords.join(" ") : "";
            const cats = (e.categories && e.categories.length > 0) ? e.categories.join(" ") : "";
            const execBase = _extractExecBase(e);
            const wmClass = (e.startupClass || "").toLowerCase();
            const nameLower = name.toLowerCase();
            const words = nameLower.split(/[\s\-_.:/]+/).filter(w => w.length > 0);
            const acronym = words.map(w => w[0]).join("");

            out.push({
                kind: "app",
                id: id,
                title: name,
                titleLower: nameLower,
                acronym: acronym,
                subtitle: subtitle,
                subtitleLower: (generic + " " + comment).toLowerCase(),
                metaLower: (execBase + " " + wmClass + " " + id + " " + kw + " " + cats).toLowerCase(),
                execBase: execBase,
                iconSource: _resolveIcon(e.icon || ""),
                fallbackIcon: e.runInTerminal ? "terminal" : "apps",
                badgeText: e.runInTerminal ? "Term" : "",
                runInTerminal: Boolean(e.runInTerminal),
                entry: e
            });
        }

        out.sort((a, b) => a.titleLower.localeCompare(b.titleLower));
        _appCatalog = out;
        _appsIndexed = true;
        catalogVersion += 1;
    }

    // === Shared fuzzy scorer ===
    function _fuzzySubseqScore(target: string, query: string): real {
        let ti = 0;
        let qi = 0;
        let score = 0;
        let streak = 0;
        let firstMatch = -1;

        while (ti < target.length && qi < query.length) {
            if (target.charCodeAt(ti) === query.charCodeAt(qi)) {
                if (firstMatch < 0) firstMatch = ti;
                streak += 1;
                const isBoundary = (ti === 0)
                    || target[ti - 1] === " "
                    || target[ti - 1] === "-"
                    || target[ti - 1] === "_"
                    || target[ti - 1] === ".";
                score += 12 + (streak * 6) + (isBoundary ? 18 : 0);
                qi += 1;
            } else {
                streak = 0;
            }
            ti += 1;
        }

        if (qi < query.length) return -1;
        const spreadPenalty = Math.min(40, (ti - firstMatch - query.length) * 1.5);
        return Math.max(10, 110 + score - spreadPenalty);
    }

    function _scoreTokenSubstring(field: string, acronym: string, token: string): real {
        if (!field || !token) return -1;
        if (field === token) return 1000;
        if (field.startsWith(token)) return 760 - Math.min(60, (field.length - token.length) * 1.2);

        const idx = field.indexOf(token);
        if (idx >= 0) {
            const prev = field[idx - 1];
            const boundary = (prev === " " || prev === "-" || prev === "_" || prev === ".");
            return (boundary ? 560 : 420) - Math.min(50, idx * 2);
        }

        if (acronym && acronym.length >= token.length && acronym.startsWith(token)) {
            return 370;
        }

        return -1;
    }

    function _scoreTokenOnField(field: string, acronym: string, token: string): real {
        if (!field || !token) return -1;
        const s = _scoreTokenSubstring(field, acronym, token);
        return s > 0 ? s : _fuzzySubseqScore(field, token);
    }

    function _startsWord(field: string, token: string): bool {
        for (let i = field.indexOf(token); i >= 0; i = field.indexOf(token, i + 1)) {
            if (i === 0 || " -_./".indexOf(field[i - 1]) >= 0) return true;
        }
        return false;
    }

    function _scoreApp(app: var, tokens: var): real {
        let total = 0;
        for (let i = 0; i < tokens.length; i++) {
            const tok = tokens[i];
            let best = _scoreTokenOnField(app.titleLower, app.acronym, tok);

            if (app.execBase === tok) {
                best = Math.max(best, 680);
            } else if (app.execBase.startsWith(tok)) {
                best = Math.max(best, 520);
            }

            if (best < 420) {
                const subScore = _scoreTokenSubstring(app.subtitleLower, "", tok);
                if (subScore > 0) best = Math.max(best, subScore * 0.58);

                const metaScore = _scoreTokenSubstring(app.metaLower, "", tok);
                if (metaScore > 0) best = Math.max(best, metaScore * 0.45);
            }

            if (best <= 0) return -1;
            total += best;
        }

        const frec = frecencyScore("apps", app.id);
        return (total / tokens.length) + Math.min(180, frec);
    }

    function searchApps(rawQuery: string): var {
        ensureAppsLoaded();
        const q = (rawQuery || "").trim().toLowerCase();
        const list = _appCatalog;

        if (q.length === 0) {
            const ranked = [];
            for (let i = 0; i < list.length; i++) {
                const app = list[i];
                const frec = frecencyScore("apps", app.id);
                ranked.push({ item: app, score: frec });
            }
            ranked.sort((a, b) => {
                if (b.score !== a.score) return b.score - a.score;
                return a.item.titleLower.localeCompare(b.item.titleLower);
            });
            return ranked.map(r => r.item);
        }

        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        const matches = [];
        for (let i = 0; i < list.length; i++) {
            const app = list[i];
            const s = _scoreApp(app, tokens);
            if (s > 0) {
                matches.push({ item: app, score: s });
            }
        }
        matches.sort((a, b) => {
            if (b.score !== a.score) return b.score - a.score;
            return a.item.titleLower.localeCompare(b.item.titleLower);
        });
        return matches.map(m => m.item);
    }

    function launchApp(appItem: var): bool {
        if (!appItem || !appItem.entry) return false;
        const entry = appItem.entry;
        recordUsage("apps", appItem.id);
        HostConfig.setLauncherVisible(false);

        // Own systemd scope per app, as in the Hyprland binds; without uwsm, start the command directly.
        // Passing the parsed command, not the entry ID: uwsm refuses entries that break the spec slightly.
        const uwsm = ["sh", "-c",
            "command -v uwsm >/dev/null 2>&1 && exec uwsm app -a \"$0\" -- \"$@\"; exec \"$@\"", appItem.id];
        if (entry.runInTerminal && entry.command && entry.command.length > 0) {
            const cmd = uwsm.concat(["kitty"]);
            if (entry.workingDirectory && entry.workingDirectory.length > 0) {
                cmd.push("--directory", entry.workingDirectory);
            }
            cmd.push("-e");
            for (let i = 0; i < entry.command.length; i++) {
                cmd.push(String(entry.command[i]));
            }
            Quickshell.execDetached(cmd);
        } else if (entry.command && entry.command.length > 0) {
            const cmd = uwsm.slice();
            for (let i = 0; i < entry.command.length; i++) {
                cmd.push(String(entry.command[i]));
            }
            Quickshell.execDetached({ command: cmd, workingDirectory: entry.workingDirectory || "" });
        } else {
            entry.execute();
        }
        return true;
    }

    // === Calculator Provider (`=` mode): instant local math + debounced qalc ===
    property string _qalcOutput: ""
    property string _qalcExprInFlight: ""
    property bool _qalcReplaced: false   // The next exit belongs to a killed run, not to _qalcExprInFlight

    // qalc runs in the C locale: "1,5" must become "1.5", but max(1,5) and [1,5] keep their separators.
    // max(1,5; 2,5) separates arguments with ";", so its commas are decimals too.
    function _decimalCommasToDots(expr: string): string {
        if (expr.indexOf(",") < 0) return expr;

        let group = { separates: false };
        const stack = [];
        const groupAt = [];
        for (let i = 0; i < expr.length; i++) {
            const ch = expr[i];
            if (ch === "(" || ch === "[") {
                stack.push(group);
                const name = expr.slice(0, i).match(/([^\W\d]\w*)\s*$/);
                group = { separates: ch === "[" || (name !== null && name[1].toLowerCase() !== "of") };
            } else if ((ch === ")" || ch === "]") && stack.length > 0) {
                group = stack.pop();
            } else if (ch === ";") {
                group.separates = false;
            }
            groupAt.push(group);
        }

        return expr.replace(/(^|[^\d.,])(\d*),(\d+)(?![\d.,])/g, (match, before, whole, frac, offset) => {
            const comma = offset + before.length + whole.length;
            return groupAt[comma].separates ? match : (before + whole + "." + frac);
        });
    }

    function _normalizeCalcExpr(raw: string): string {
        let s = _decimalCommasToDots((raw || "").trim());
        // Support natural phrasing like "15% of 240" -> "(15%) * (240)"
        s = s.replace(/(\d+(?:[.,]\d+)?\s*%)\s+of\s+(.+)/i, "($1) * ($2)");
        return s;
    }

    Timer {
        id: qalcDebounce
        interval: 55
        repeat: false
        onTriggered: {
            const expr = root._calcPendingExpr.trim();
            if (expr.length === 0) return;
            if (qalcProc.running) {
                qalcProc.running = false;
                root._qalcReplaced = true;
            }
            root._qalcOutput = "";
            root._qalcExprInFlight = expr;
            root._calcBusy = true;
            qalcProc.command = ["env", "LC_ALL=C", "qalc", "-t", "-s", "maxdeci 8", "--", root._normalizeCalcExpr(expr)];
            qalcProc.running = true;
        }
    }

    Process {
        id: qalcProc
        stdout: SplitParser {
            onRead: (line) => {
                const t = line.trim();
                if (t.length > 0) {
                    root._qalcOutput = t;
                }
            }
        }
        onExited: (exitCode) => {
            if (root._qalcReplaced) {
                root._qalcReplaced = false;
                root._qalcOutput = "";
                return;
            }
            root._calcBusy = false;
            const expr = root._qalcExprInFlight;
            if (expr !== root._calcPendingExpr.trim()) return;
            // ASCII minus, so that copied results paste into code and other parsers
            const out = root._qalcOutput.trim().replace(/\u2212/g, "-");
            const echoed = out.toLowerCase() === expr.toLowerCase() && !/^-?[\d.]/.test(out);
            if (exitCode === 0 && out.length > 0 && !out.startsWith("error:") && !echoed) {
                root._calcLastExpr = expr;
                root._calcLastResult = out;
                root.resultsUpdated("calc");
            } else if (root._calcLastExpr !== expr) {
                root._calcLastExpr = expr;
                root._calcLastResult = "";
                root.resultsUpdated("calc");
            }
        }
    }

    function _tryFastMath(expr: string): string {
        // Only handle safe pure numeric arithmetic locally; delegate percentages/units/words/bases to qalc
        const normalized = _decimalCommasToDots(expr);
        if (!/^[0-9\s+\-*/().^]+$/.test(normalized)) return "";
        if (!/[+\-*/^]/.test(normalized)) return "";
        try {
            const sanitized = normalized.replace(/\^/g, "**");
            const val = Function("\"use strict\"; return (" + sanitized + ");")();
            if (typeof val !== "number" || !isFinite(val)) return "";
            const rounded = Math.round(val * 1e10) / 1e10;
            return String(rounded);
        } catch (e) {
            return "";
        }
    }

    function _recordCalcHistory(expr: string, result: string): void {
        if (!expr || !result) return;
        const filtered = calcHistory.filter(h => !(h.expr === expr && h.result === result));
        filtered.unshift({ expr: expr, result: result });
        calcHistory = filtered.slice(0, 12);
    }

    function queryCalc(rawQuery: string): var {
        const expr = (rawQuery || "").trim();
        const out = [];

        if (expr.length === 0) {
            qalcDebounce.stop();
            _calcPendingExpr = "";
            for (let i = 0; i < calcHistory.length; i++) {
                const h = calcHistory[i];
                out.push({
                    kind: "calc",
                    id: "calc-hist-" + i,
                    title: h.result,
                    subtitle: h.expr,
                    fallbackIcon: "history",
                    badgeText: "Copy",
                    monoTitle: true,
                    copyValue: h.result,
                    expr: h.expr
                });
            }
            return out;
        }

        if (_calcPendingExpr !== expr) {
            _calcPendingExpr = expr;
            const fast = _tryFastMath(expr);
            if (fast.length > 0) {
                _calcLastExpr = expr;
                _calcLastResult = fast;
            }
            qalcDebounce.restart();
        }

        if (_calcLastExpr === expr && _calcLastResult.length > 0) {
            out.push({
                kind: "calc",
                id: "calc-live",
                title: _calcLastResult,
                subtitle: expr,
                fallbackIcon: "calculate",
                badgeText: "Copy",
                monoTitle: true,
                copyValue: _calcLastResult,
                expr: expr
            });

            // Quick integer base conversions when the result is a clean non-negative integer
            if (/^\d+$/.test(_calcLastResult)) {
                const n = parseInt(_calcLastResult, 10);
                if (!isNaN(n) && n >= 0 && n <= 0xFFFFFFFF) {
                    const hexStr = "0x" + n.toString(16).toUpperCase();
                    out.push({
                        kind: "calc",
                        id: "calc-hex",
                        title: hexStr,
                        subtitle: "Hex",
                        fallbackIcon: "tag",
                        badgeText: "Hex",
                        monoTitle: true,
                        copyValue: hexStr,
                        expr: expr
                    });
                }
            }
        } else if (_calcBusy || qalcDebounce.running) {
            out.push({
                kind: "calc-pending",
                id: "calc-wait",
                title: "Evaluating…",
                subtitle: expr,
                fallbackIcon: "calculate",
                badgeText: "qalc",
                monoTitle: false
            });
        }

        return out;
    }

    // === Commands Provider (`>` mode): built-in shell controls + arbitrary sh fallback ===
    function _buildCommands(): var {
        const isDark = !Theme.isLight;
        const barModeLabel = HostConfig.barMode === "islands" ? "Islands" : "Centered";
        const vizLabel = HostConfig.visualizerStyle === "wave" ? "Wave" : "Bars";
        const layoutLabel = HostConfig.launcherLayout === "grid" ? "Tiled" : "List";

        return [
            // Appearance & Shell Toggles
            {
                id: "cmd-appearance",
                title: isDark ? "Switch to Light Mode" : "Switch to Dark Mode",
                subtitle: "",
                keywords: "theme dark light appearance mode color",
                icon: isDark ? "light_mode" : "dark_mode",
                badgeText: isDark ? "Dark" : "Light",
                run: () => HostConfig.cycleAppearance()
            },
            {
                id: "cmd-nightlight",
                title: "Toggle Night Light",
                subtitle: NightLightService.temperature + "K",
                keywords: "night light redshift blue filter hyprsunset warm temperature",
                icon: "bedtime",
                badgeText: NightLightService.enabled ? "On" : "Off",
                run: () => NightLightService.toggle()
            },
            {
                id: "cmd-caffeine",
                title: "Toggle Caffeine",
                subtitle: "",
                keywords: "caffeine awake idle inhibit screen sleep",
                icon: "coffee",
                badgeText: CaffeineService.active ? "On" : "Off",
                run: () => CaffeineService.toggle()
            },
            {
                id: "cmd-dnd",
                title: "Toggle Do Not Disturb",
                subtitle: "",
                keywords: "dnd notifications mute quiet silent",
                icon: NotificationStore.dnd ? "notifications_off" : "notifications",
                badgeText: NotificationStore.dnd ? "On" : "Off",
                run: () => NotificationStore.toggleDnd()
            },
            {
                id: "cmd-bar-toggle",
                title: HostConfig.barVisible ? "Hide Top Bar" : "Show Top Bar",
                subtitle: "",
                keywords: "bar topbar hide show toggle",
                icon: "web_asset",
                badgeText: HostConfig.barVisible ? "Shown" : "Hidden",
                run: () => HostConfig.toggleBar()
            },
            {
                id: "cmd-bar-mode",
                title: "Toggle Bar Mode",
                subtitle: "",
                keywords: "bar islands centered layout mode",
                icon: "view_week",
                badgeText: barModeLabel,
                run: () => HostConfig.toggleBarMode()
            },
            {
                id: "cmd-viz-style",
                title: "Toggle Visualizer Style",
                subtitle: "",
                keywords: "cava visualizer wave bars audio spectrum",
                icon: "graphic_eq",
                badgeText: vizLabel,
                run: () => HostConfig.toggleVisualizerStyle()
            },
            {
                id: "cmd-launcher-layout",
                title: "Toggle Launcher Layout",
                subtitle: "",
                keywords: "launcher grid tiled list layout",
                icon: "grid_view",
                badgeText: layoutLabel,
                run: () => HostConfig.toggleLauncherLayout()
            },
            {
                id: "cmd-playground",
                title: "Liquid Glass Studio",
                subtitle: "",
                keywords: "studio playground settings glass shader presets optics",
                icon: "tune",
                badgeText: "Studio",
                run: () => { HostConfig.playgroundVisible = true; }
            },
            {
                id: "cmd-screenshot",
                title: "Screenshot & Annotate",
                subtitle: "Freeze, crop & annotate (Satty)",
                keywords: "screenshot capture snip annotate satty grim screen copy",
                icon: "screenshot_region",
                badgeText: "Satty",
                run: () => Quickshell.execDetached(["sh", "-c", "sleep 0.25 && grim -t ppm - | satty -f -"])
            },

            // Wallpapers & Matugen
            {
                id: "cmd-wp-shuffle",
                title: "Shuffle Wallpaper",
                subtitle: "",
                keywords: "wallpaper random shuffle background awww",
                icon: "shuffle",
                badgeText: "awww",
                run: () => WallpaperService.shuffle()
            },
            {
                id: "cmd-wp-next",
                title: "Next Wallpaper",
                subtitle: "",
                keywords: "wallpaper next cycle background",
                icon: "skip_next",
                badgeText: "awww",
                run: () => WallpaperService.cycle(1)
            },
            {
                id: "cmd-wp-prev",
                title: "Previous Wallpaper",
                subtitle: "",
                keywords: "wallpaper previous prev back background",
                icon: "skip_previous",
                badgeText: "awww",
                run: () => WallpaperService.cycle(-1)
            },
            {
                id: "cmd-matugen-scheme",
                title: "Cycle Matugen Scheme",
                subtitle: HostConfig.matugenScheme.replace(/^scheme-/, ""),
                keywords: "matugen scheme palette colors theme",
                icon: "palette",
                badgeText: "Theme",
                run: () => ThemeService.cycleScheme(1)
            },
            {
                id: "cmd-reload-theme",
                title: "Reload Theme",
                subtitle: "",
                keywords: "reload theme colors matugen refresh",
                icon: "refresh",
                badgeText: "Theme",
                run: () => Theme.reload()
            },

            // Home Panel Sections
            {
                id: "cmd-home",
                title: "Home Panel",
                subtitle: "",
                keywords: "home control center panel dashboard",
                icon: "dashboard",
                badgeText: "Home",
                run: () => { HostConfig.setHomeSection("home"); HostConfig.setHomeVisible(true); }
            },
            {
                id: "cmd-home-media",
                title: "Media",
                subtitle: MediaService.hasPlayer ? MediaService.barLabel : "",
                keywords: "media music player spotify audio",
                icon: "music_note",
                badgeText: "Home",
                run: () => { HostConfig.setHomeSection("media"); HostConfig.setHomeVisible(true); }
            },
            {
                id: "cmd-home-wifi",
                title: "Network & Wi-Fi",
                subtitle: NetworkService.activeLabel || "",
                keywords: "wifi network ethernet internet connection",
                icon: "wifi",
                badgeText: "Home",
                run: () => { HostConfig.setHomeSection("wifi"); HostConfig.setHomeVisible(true); }
            },
            {
                id: "cmd-home-audio",
                title: "Volume & Audio",
                subtitle: AudioService.muted ? "Muted" : (AudioService.volumePercent + "%"),
                keywords: "audio volume sound pipewire sink mic speaker",
                icon: "volume_up",
                badgeText: "Home",
                run: () => { HostConfig.setHomeSection("audio"); HostConfig.setHomeVisible(true); }
            },
            {
                id: "cmd-home-stats",
                title: "System Monitor",
                subtitle: "",
                keywords: "stats monitor cpu ram gpu disk system",
                icon: "monitoring",
                badgeText: "Home",
                run: () => { HostConfig.setHomeSection("stats"); HostConfig.setHomeVisible(true); }
            },
            {
                id: "cmd-home-weather",
                title: "Weather",
                subtitle: WeatherService.ready ? (Math.round(WeatherService.tempC) + "°C") : "",
                keywords: "weather forecast temperature " + WeatherService.fullLocation.toLowerCase(),
                icon: "partly_cloudy_day",
                badgeText: "Home",
                run: () => { HostConfig.setHomeSection("weather"); HostConfig.setHomeVisible(true); }
            },
            {
                id: "cmd-home-calendar",
                title: "Calendar",
                subtitle: CalendarService.ready ? (CalendarService.events.length + " events") : "",
                keywords: "calendar events schedule google agenda",
                icon: "calendar_month",
                badgeText: "Home",
                run: () => { HostConfig.setHomeSection("calendar"); HostConfig.setHomeVisible(true); }
            },
            {
                id: "cmd-home-wallpaper",
                title: "Wallpapers & Theme",
                subtitle: "",
                keywords: "wallpaper gallery theme picker",
                icon: "wallpaper",
                badgeText: "Home",
                run: () => { HostConfig.setHomeSection("wallpaper"); HostConfig.setHomeVisible(true); }
            },

            // Refresh Data
            {
                id: "cmd-refresh-weather",
                title: "Refresh Weather",
                subtitle: "",
                keywords: "weather refresh sync update",
                icon: "cloud_sync",
                badgeText: "Sync",
                run: () => WeatherService.refresh()
            },
            {
                id: "cmd-refresh-calendar",
                title: "Sync Calendar",
                subtitle: "",
                keywords: "calendar refresh sync google update",
                icon: "event_repeat",
                badgeText: "Sync",
                run: () => CalendarService.refresh()
            },

            // Session / Power Actions
            {
                id: "cmd-lock",
                title: "Lock Screen",
                subtitle: "",
                keywords: "lock screen session security",
                icon: "lock",
                badgeText: "Session",
                destructive: false,
                run: () => PowerService.lock()
            },
            {
                id: "cmd-suspend",
                title: "Suspend",
                subtitle: "",
                keywords: "suspend sleep hibernate power",
                icon: "bedtime",
                badgeText: "Session",
                destructive: false,
                run: () => PowerService.suspend()
            },
            {
                id: "cmd-logout",
                title: "Log Out",
                subtitle: "",
                keywords: "logout exit hyprland session sign out",
                icon: "logout",
                badgeText: "Session",
                destructive: true,
                run: () => PowerService.logout()
            },
            {
                id: "cmd-reboot",
                title: "Reboot",
                subtitle: "",
                keywords: "reboot restart power system",
                icon: "restart_alt",
                badgeText: "Power",
                destructive: true,
                run: () => PowerService.reboot()
            },
            {
                id: "cmd-poweroff",
                title: "Shut Down",
                subtitle: "",
                keywords: "shutdown poweroff power off halt turn off",
                icon: "power_settings_new",
                badgeText: "Power",
                destructive: true,
                run: () => PowerService.poweroff()
            }
        ];
    }

    function queryCommands(rawQuery: string): var {
        const q = (rawQuery || "").trim();
        const qLower = q.toLowerCase();
        const cmds = _buildCommands();

        let ranked = [];
        if (qLower.length === 0) {
            for (let i = 0; i < cmds.length; i++) {
                const c = cmds[i];
                ranked.push({
                    item: {
                        kind: "command",
                        id: c.id,
                        title: c.title,
                        subtitle: c.subtitle,
                        fallbackIcon: c.icon,
                        badgeText: c.badgeText || "",
                        destructive: Boolean(c.destructive),
                        run: c.run
                    },
                    score: frecencyScore("commands", c.id),
                    order: i
                });
            }
            ranked.sort((a, b) => {
                if (b.score !== a.score) return b.score - a.score;
                return a.order - b.order;
            });
            return ranked.map(r => r.item);
        }

        const tokens = qLower.split(/\s+/).filter(t => t.length > 0);
        for (let i = 0; i < cmds.length; i++) {
            const c = cmds[i];
            const titleLower = c.title.toLowerCase();
            const subLower = (c.subtitle || "").toLowerCase();
            const kwLower = (c.keywords || "").toLowerCase();
            const acronym = titleLower.split(/[\s\-_/]+/).filter(w => w.length > 0).map(w => w[0]).join("");

            let total = 0;
            let matched = true;
            let startsTitleWords = true;
            for (let t = 0; t < tokens.length; t++) {
                const tok = tokens[t];
                if (!_startsWord(titleLower, tok)) startsTitleWords = false;
                let best = _scoreTokenSubstring(titleLower, acronym, tok);
                if (best < 420) {
                    const ks = _scoreTokenSubstring(kwLower, "", tok);
                    if (ks > 0) best = Math.max(best, ks * 0.68);
                    const ss = _scoreTokenSubstring(subLower, "", tok);
                    if (ss > 0) best = Math.max(best, ss * 0.50);
                }
                if (best <= 0) {
                    matched = false;
                    break;
                }
                total += best;
            }

            if (matched) {
                ranked.push({
                    item: {
                        kind: "command",
                        id: c.id,
                        title: c.title,
                        subtitle: c.subtitle,
                        fallbackIcon: c.icon,
                        badgeText: c.badgeText || "",
                        destructive: Boolean(c.destructive),
                        run: c.run
                    },
                    score: (total / tokens.length) + Math.min(160, frecencyScore("commands", c.id)),
                    startsTitleWords: startsTitleWords,
                    order: i
                });
            }
        }

        ranked.sort((a, b) => {
            if (b.score !== a.score) return b.score - a.score;
            return a.order - b.order;
        });

        // The typed command wins, except over built-ins whose title has words starting with the typed text
        const shellItem = {
            kind: "shell-cmd",
            id: "cmd-exec-sh",
            title: q,
            subtitle: "↵ sh  ·  Shift+↵ kitty",
            fallbackIcon: "terminal",
            badgeText: "Shell",
            monoTitle: true,
            shellCommand: q
        };

        return ranked.filter(r => r.startsTitleWords).map(r => r.item)
            .concat([shellItem], ranked.filter(r => !r.startsTitleWords).map(r => r.item));
    }

    // === Wallpaper & Theme Provider (`w ` mode) ===
    Connections {
        target: WallpaperService
        function onWallpapersChanged() {
            root.resultsUpdated("wallpaper");
        }
        function onAwwwCurrentPathChanged() {
            root.resultsUpdated("wallpaper");
        }
    }

    function queryWallpapers(rawQuery: string): var {
        if (WallpaperService.wallpapers.length === 0 && !WallpaperService.scanning) {
            WallpaperService.refresh();
        }

        const q = (rawQuery || "").trim().toLowerCase();
        const curPath = WallpaperService.currentPath;
        const wps = WallpaperService.wallpapers || [];

        if (q.length === 0) {
            const out = [];
            for (let i = 0; i < wps.length; i++) {
                const w = wps[i];
                const isCur = w.path === curPath;
                out.push({
                    kind: "wallpaper",
                    id: "wp::" + w.path,
                    title: w.name,
                    subtitle: "",
                    thumbSource: w.fileUrl,
                    path: w.path,
                    isCurrent: isCur,
                    fallbackIcon: "wallpaper",
                    badgeText: ""
                });
            }
            return out;
        }

        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        const matches = [];

        for (let i = 0; i < wps.length; i++) {
            const w = wps[i];
            const nameLower = w.name.toLowerCase();
            const cleanName = nameLower.replace(/[-_]+/g, " ");
            const acronym = cleanName.split(/\s+/).filter(s => s.length > 0).map(s => s[0]).join("");

            let total = 0;
            let ok = true;
            for (let t = 0; t < tokens.length; t++) {
                const s = Math.max(
                    _scoreTokenOnField(cleanName, acronym, tokens[t]),
                    _scoreTokenOnField(nameLower, acronym, tokens[t])
                );
                if (s <= 0) {
                    ok = false;
                    break;
                }
                total += s;
            }
            if (ok) {
                const isCur = w.path === curPath;
                matches.push({
                    item: {
                        kind: "wallpaper",
                        id: "wp::" + w.path,
                        title: w.name,
                        subtitle: "",
                        thumbSource: w.fileUrl,
                        path: w.path,
                        isCurrent: isCur,
                        fallbackIcon: "wallpaper",
                        badgeText: ""
                    },
                    score: (total / tokens.length) + (isCur ? 30 : 0)
                });
            }
        }

        matches.sort((a, b) => {
            if (b.score !== a.score) return b.score - a.score;
            return a.item.title.toLowerCase().localeCompare(b.item.title.toLowerCase());
        });
        return matches.map(m => m.item);
    }

    // === Emoji Provider (`:` mode): lazy-loaded self-contained dataset + frecency ===
    FileView {
        id: emojiFile
        path: root._emojisRequested ? Constants.emojiDataPath : ""
        watchChanges: false
        onLoaded: {
            try {
                const raw = JSON.parse(text());
                if (Array.isArray(raw)) {
                    const out = [];
                    for (let i = 0; i < raw.length; i++) {
                        const row = raw[i];
                        if (!row || !row.e || !row.n) continue;
                        const nameLower = String(row.n).toLowerCase();
                        const kwLower = String(row.k || "").toLowerCase();
                        const shortRaw = (row.s && String(row.s).length > 0)
                            ? String(row.s).toLowerCase()
                            : nameLower.replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
                        const shortcode = ":" + (shortRaw.length > 0 ? shortRaw : nameLower) + ":";
                        out.push({
                            kind: "emoji",
                            id: "emoji::" + row.e,
                            emoji: String(row.e),
                            category: String(row.c || "symbols"),
                            title: String(row.n),
                            titleLower: nameLower,
                            shortLower: shortRaw,
                            kwLower: kwLower,
                            shortcode: shortcode,
                            subtitle: shortcode,
                            fallbackIcon: "mood",
                            badgeText: ""
                        });
                    }
                    root._emojiCatalog = out;
                }
            } catch (err) {
                console.warn("LauncherService: failed to parse emoji.json:", err);
            }
            root._emojisLoaded = true;
            root.resultsUpdated("emoji");
        }
        onLoadFailed: {
            root._emojisLoaded = true;
            root.resultsUpdated("emoji");
        }
    }

    function ensureEmojisLoaded(): void {
        if (!_emojisRequested) {
            _emojisRequested = true;
        }
    }

    function queryEmojis(rawQuery: string): var {
        ensureEmojisLoaded();
        if (!_emojisLoaded) return [];

        const q = (rawQuery || "").trim().toLowerCase();
        const cat = root.emojiCategory || "people";
        const list = _emojiCatalog;

        if (q.length === 0) {
            if (cat === "recent") {
                const recents = [];
                for (let i = 0; i < list.length; i++) {
                    const em = list[i];
                    const f = frecencyScore("emoji", em.emoji);
                    if (f > 0) recents.push({ item: em, score: f });
                }
                recents.sort((a, b) => b.score - a.score);
                return recents.map(r => r.item);
            }

            const section = [];
            for (let i = 0; i < list.length; i++) {
                if (list[i].category === cat) section.push(list[i]);
            }
            return section;
        }

        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        const matches = [];
        for (let i = 0; i < list.length; i++) {
            const em = list[i];
            let total = 0;
            let ok = true;
            for (let t = 0; t < tokens.length; t++) {
                const tok = tokens[t];
                let best = -1;
                if (em.shortLower === tok) best = 1050;
                else if (em.shortLower.startsWith(tok)) best = 840 - Math.min(60, (em.shortLower.length - tok.length) * 2);
                else if (em.titleLower === tok) best = 960;
                else if (em.titleLower.startsWith(tok)) best = 740;
                else {
                    const sIdx = em.shortLower.indexOf(tok);
                    if (sIdx >= 0) {
                        const sBound = sIdx === 0 || em.shortLower[sIdx - 1] === "_";
                        best = sBound ? 640 : 480;
                    } else {
                        const idx = em.titleLower.indexOf(tok);
                        if (idx >= 0) {
                            const boundary = idx === 0 || em.titleLower[idx - 1] === " ";
                            best = boundary ? 560 : 420;
                        } else if (em.kwLower.length > 0) {
                            const kIdx = em.kwLower.indexOf(tok);
                            if (kIdx >= 0) {
                                const kBound = kIdx === 0 || em.kwLower[kIdx - 1] === " ";
                                best = kBound ? 480 : 320;
                            }
                        }
                    }
                }
                if (best <= 0) {
                    ok = false;
                    break;
                }
                total += best;
            }
            if (ok) {
                matches.push({
                    item: em,
                    score: (total / tokens.length) + Math.min(180, frecencyScore("emoji", em.emoji))
                });
            }
        }

        matches.sort((a, b) => b.score - a.score);
        return matches.slice(0, 140).map(m => m.item);
    }

    // === Clipboard Provider (`;` mode): cliphist (max 100) + image preview thumbs ===
    Connections {
        target: ClipboardService
        function onListUpdated() {
            root.resultsUpdated("clipboard");
        }
    }

    function queryClipboard(rawQuery: string): var {
        const q = (rawQuery || "").trim().toLowerCase();
        const list = ClipboardService.entries || [];
        const ver = ClipboardService.previewVersion;
        const out = [];

        if (q.length === 0) {
            for (let i = 0; i < list.length; i++) {
                const c = list[i];
                out.push({
                    kind: "clipboard",
                    id: "clip::" + c.id,
                    title: c.preview,
                    subtitle: "",
                    entryId: c.id,
                    thumbSource: c.thumbUrl ? (c.thumbUrl + "?v=" + ver) : "",
                    thumbNoCache: true,
                    fallbackIcon: c.isImage ? "image" : "content_paste",
                    badgeText: c.isImage ? "Img" : ""
                });
            }
            return out;
        }

        const tokens = q.split(/\s+/).filter(t => t.length > 0);
        for (let i = 0; i < list.length; i++) {
            const c = list[i];
            let ok = true;
            for (let t = 0; t < tokens.length; t++) {
                if (c.searchLower.indexOf(tokens[t]) < 0) {
                    ok = false;
                    break;
                }
            }
            if (ok) {
                out.push({
                    kind: "clipboard",
                    id: "clip::" + c.id,
                    title: c.preview,
                    subtitle: "",
                    entryId: c.id,
                    thumbSource: c.thumbUrl ? (c.thumbUrl + "?v=" + ver) : "",
                    thumbNoCache: true,
                    fallbackIcon: c.isImage ? "image" : "content_paste",
                    badgeText: c.isImage ? "Img" : ""
                });
            }
        }
        return out;
    }

    // === Unified entry points for LauncherPanel ===
    function query(mode: string, rawText: string): var {
        if (mode === "apps") return searchApps(rawText);
        if (mode === "calc") return queryCalc(rawText);
        if (mode === "emoji") return queryEmojis(rawText);
        if (mode === "clipboard") return queryClipboard(rawText);
        if (mode === "wallpaper") return queryWallpapers(rawText);
        if (mode === "commands") return queryCommands(rawText);
        return [];
    }

    function activate(item: var, shiftHeld: bool): bool {
        if (!item) return false;

        if (item.kind === "app") {
            return launchApp(item);
        }

        if (item.kind === "calc") {
            const val = item.copyValue || item.title || "";
            if (val.length === 0) return false;
            _recordCalcHistory(item.expr || "", val);
            HostConfig.setLauncherVisible(false);
            copyText(val, shiftHeld);
            return true;
        }

        if (item.kind === "emoji") {
            const glyph = item.emoji || "";
            if (glyph.length === 0) return false;
            recordUsage("emoji", glyph);
            HostConfig.setLauncherVisible(false);
            copyText(glyph, !shiftHeld);
            return true;
        }

        if (item.kind === "clipboard") {
            if (!item.entryId) return false;
            HostConfig.setLauncherVisible(false);
            ClipboardService.copyEntry(item.entryId, !shiftHeld);
            return true;
        }

        if (item.kind === "wallpaper") {
            if (!item.path) return false;
            WallpaperService.apply(item.path);
            if (!shiftHeld) {
                HostConfig.setLauncherVisible(false);
            }
            return true;
        }

        if (item.kind === "command") {
            recordUsage("commands", item.id);
            HostConfig.setLauncherVisible(false);
            if (typeof item.run === "function") {
                item.run();
            }
            return true;
        }

        if (item.kind === "shell-cmd") {
            const cmd = (item.shellCommand || "").trim();
            if (cmd.length === 0) return false;
            HostConfig.setLauncherVisible(false);
            if (shiftHeld) {
                Quickshell.execDetached(["kitty", "--hold", "sh", "-c", cmd]);
            } else {
                Quickshell.execDetached(["sh", "-c", cmd]);
            }
            return true;
        }

        return false;
    }
}
