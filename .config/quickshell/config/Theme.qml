pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Stored raw palettes loaded from colors.json so switching light/dark is instant
    property var _darkPalette: null
    property var _lightPalette: null
    property bool ready: false

    // Binary appearance mode
    readonly property string appearanceMode: HostConfig.appearanceMode === "light" ? "light" : "dark"
    readonly property bool isLight: appearanceMode === "light"

    // Palette metadata
    property string wallpaper: ""

    // Material 3 tokens (updated automatically from _darkPalette / _lightPalette)
    property color background: "#11131c"
    property color textOnBackground: "#e1e1ef"
    property color surface: "#11131c"
    property color surfaceDim: "#11131c"
    property color surfaceBright: "#373943"
    property color surfaceContainerLowest: "#0c0e17"
    property color surfaceContainerLow: "#191b24"
    property color surfaceContainer: "#1d1f29"
    property color surfaceContainerHigh: "#282a33"
    property color surfaceContainerHighest: "#33353e"
    property color surfaceVariant: "#424659"
    property color surfaceTint: "#5fd4fd"
    property color textOnSurface: "#e1e1ef"
    property color textOnSurfaceVariant: "#c2c5dd"
    property color inverseSurface: "#e1e1ef"
    property color textOnInverseSurface: "#2e303a"
    property color outline: "#8c90a6"
    property color outlineVariant: "#424659"
    property color shadow: "#000000"
    property color scrim: "#000000"

    property color primary: "#5fd4fd"
    property color textOnPrimary: "#003544"
    property color primaryContainer: "#004d62"
    property color textOnPrimaryContainer: "#b9eaff"
    property color inversePrimary: "#006782"

    property color secondary: "#89d0ed"
    property color textOnSecondary: "#003544"
    property color secondaryContainer: "#1d4c5f"
    property color textOnSecondaryContainer: "#c2e8ff"

    property color tertiary: "#b7c4ff"
    property color textOnTertiary: "#1f2d61"
    property color tertiaryContainer: "#364479"
    property color textOnTertiaryContainer: "#dce1ff"

    property color error: "#ffb4ab"
    property color textOnError: "#690005"
    property color errorContainer: "#93000a"
    property color textOnErrorContainer: "#ffdad6"

    // Mode-aware Liquid Glass tint & opacity
    // - dark:  obsidian-black glass (+0.22 opacity boost)
    // - light: crystal-clear airy white frost (low alpha so blur + dynamic shader shine through)
    readonly property color glassTintBase: isLight
        ? mixColor(surfaceBright, "#ffffff", 0.90)
        : mixColor(surfaceContainerLowest, "#030407", 0.72)

    readonly property real glassTintAlphaEffective: isLight
        ? Math.max(0.14, Math.min(0.32, HostConfig.glassTintAlpha * 0.46))
        : Math.min(0.86, HostConfig.glassTintAlpha + 0.22)

    // Mode-aware inner borderless wells, buttons, and slider tokens
    // Keep light wells sheer so the GlassSurface shader's pointer glow and blur stay unobstructed
    readonly property color glassWellFill: isLight
        ? alpha("#ffffff", 0.16)
        : alpha("#ffffff", 0.048)

    readonly property color glassWellHover: isLight
        ? alpha("#ffffff", 0.26)
        : alpha("#ffffff", 0.088)

    readonly property color glassControlFill: isLight
        ? alpha("#ffffff", 0.24)
        : alpha("#ffffff", 0.065)

    readonly property color glassControlHover: isLight
        ? alpha("#ffffff", 0.42)
        : alpha("#ffffff", 0.12)

    readonly property color sliderTrackFill: isLight
        ? alpha("#0d1220", 0.13)
        : alpha("#ffffff", 0.11)

    readonly property color sliderThumbFill: isLight
        ? "#ffffff"
        : alpha("#ffffff", 0.88)

    readonly property color sliderThumbFillPressed: isLight
        ? "#ffffff"
        : alpha("#ffffff", 0.96)

    readonly property color sliderThumbBorder: isLight
        ? alpha("#0d1220", 0.18)
        : alpha("#ffffff", 0.45)

    // Alt+Tab window previews: empty frame, dim scrim over the cards behind, and app icon badge
    readonly property color previewFill: isLight
        ? alpha("#0d1220", 0.08)
        : alpha("#04060b", 0.44)

    readonly property color previewScrim: isLight
        ? alpha("#ffffff", 0.14)
        : alpha("#03050a", 0.30)

    readonly property color previewBadgeFill: isLight
        ? alpha("#ffffff", 0.78)
        : alpha("#090c14", 0.76)

    // Small controls drawn over arbitrary images, the same in both modes
    readonly property color overlayFill: alpha("#080a10", 0.72)
    readonly property color overlayInk: "#ffffff"

    function alpha(c: color, a: real): color {
        return Qt.rgba(c.r, c.g, c.b, Math.max(0, Math.min(1, a)));
    }

    function mixColor(a: color, b: color, t: real): color {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(
            a.r + (b.r - a.r) * k,
            a.g + (b.g - a.g) * k,
            a.b + (b.b - a.b) * k,
            a.a + (b.a - a.a) * k
        );
    }

    function reload(): void {
        colorsFile.reload();
    }

    function _applyPaletteObj(c: var, lightMode: bool): void {
        if (!c) return;
        const inkTarget = lightMode ? "#000000" : "#ffffff";
        const primaryInkLift = lightMode ? 0.35 : 0.45;
        const secondaryInkLift = lightMode ? 0.32 : 0.38;
        if (c.background) background = c.background;
        if (c.on_background) textOnBackground = mixColor(c.on_background, inkTarget, primaryInkLift);
        if (c.surface) surface = c.surface;
        if (c.surface_dim) surfaceDim = c.surface_dim;
        if (c.surface_bright) surfaceBright = c.surface_bright;
        if (c.surface_container_lowest) surfaceContainerLowest = c.surface_container_lowest;
        if (c.surface_container_low) surfaceContainerLow = c.surface_container_low;
        if (c.surface_container) surfaceContainer = c.surface_container;
        if (c.surface_container_high) surfaceContainerHigh = c.surface_container_high;
        if (c.surface_container_highest) surfaceContainerHighest = c.surface_container_highest;
        if (c.surface_variant) surfaceVariant = c.surface_variant;
        if (c.surface_tint) surfaceTint = c.surface_tint;
        if (c.on_surface) textOnSurface = mixColor(c.on_surface, inkTarget, primaryInkLift);
        if (c.on_surface_variant) textOnSurfaceVariant = mixColor(c.on_surface_variant, inkTarget, secondaryInkLift);
        if (c.inverse_surface) inverseSurface = c.inverse_surface;
        if (c.inverse_on_surface) textOnInverseSurface = c.inverse_on_surface;
        if (c.outline) outline = c.outline;
        if (c.outline_variant) outlineVariant = c.outline_variant;
        if (c.shadow) shadow = c.shadow;
        if (c.scrim) scrim = c.scrim;

        if (c.primary) primary = c.primary;
        if (c.on_primary) textOnPrimary = c.on_primary;
        if (c.primary_container) primaryContainer = c.primary_container;
        if (c.on_primary_container) textOnPrimaryContainer = c.on_primary_container;
        if (c.inverse_primary) inversePrimary = c.inverse_primary;

        if (c.secondary) secondary = c.secondary;
        if (c.on_secondary) textOnSecondary = c.on_secondary;
        if (c.secondary_container) secondaryContainer = c.secondary_container;
        if (c.on_secondary_container) textOnSecondaryContainer = c.on_secondary_container;

        if (c.tertiary) tertiary = c.tertiary;
        if (c.on_tertiary) textOnTertiary = c.on_tertiary;
        if (c.tertiary_container) tertiaryContainer = c.tertiary_container;
        if (c.on_tertiary_container) textOnTertiaryContainer = c.on_tertiary_container;

        if (c.error) error = c.error;
        if (c.on_error) textOnError = c.on_error;
        if (c.error_container) errorContainer = c.error_container;
        if (c.on_error_container) textOnErrorContainer = c.on_error_container;
    }

    function _syncActivePalette(): void {
        if (HostConfig.appearanceMode === "light" && _lightPalette) {
            _applyPaletteObj(_lightPalette, true);
        } else if (_darkPalette) {
            _applyPaletteObj(_darkPalette, false);
        }
    }

    onAppearanceModeChanged: _syncActivePalette()

    function applyJson(raw: string): void {
        if (!raw || raw.trim().length === 0)
            return;
        try {
            const data = JSON.parse(raw);
            // Only on a real change: after a failed or killed matugen run this file still names the old wallpaper
            if (data.wallpaper && data.wallpaper !== wallpaper) {
                wallpaper = data.wallpaper;
                HostConfig.syncActiveWallpaper(data.wallpaper);
            }
            _darkPalette = data.dark || data.colors || null;
            _lightPalette = data.light || null;
            _syncActivePalette();
        } catch (e) {
            console.warn("Theme.qml: failed to parse colors.json:", e);
        }
    }

    // Safety net so UI never stays gated if colors.json emits neither loaded nor loadFailed
    Timer {
        id: readyFallbackTimer
        interval: 500
        repeat: false
        running: true
        onTriggered: root.ready = true
    }

    FileView {
        id: colorsFile
        path: Constants.colorsPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            root.applyJson(text());
            readyFallbackTimer.stop();
            root.ready = true;
        }
        onLoadFailed: {
            readyFallbackTimer.stop();
            root.ready = true;
        }
    }
}
