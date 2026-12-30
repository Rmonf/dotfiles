pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    // Portable XDG paths
    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (homeDir + "/.local/state")) + "/quickshell"
    readonly property string colorsPath: stateDir + "/colors.json"
    readonly property string hostConfigPath: stateDir + "/host.json"
    readonly property string wallpaperMemoryPath: stateDir + "/wallpaper-memory.json"
    readonly property string frecencyPath: stateDir + "/frecency.json"
    readonly property string weatherLocationPath: stateDir + "/location.json"
    readonly property string calendarCachePath: stateDir + "/calendar-cache.json"
    readonly property string calendarSyncScript: Quickshell.shellPath("scripts/calendar-sync.py")
    readonly property string emojiDataPath: Quickshell.shellPath("assets/emoji.json")
    readonly property string wallpaperDir: homeDir + "/Pictures/wallpapers"

    // Static Material Symbols Rounded instances (1.7 MiB each vs 14.5 MiB variable font)
    // Loaded once in this singleton to avoid multi-mapping the huge variable font per icon size/axis.
    readonly property FontLoader _iconRegularLoader: FontLoader {
        source: Qt.resolvedUrl("../assets/fonts/MaterialSymbolsRounded-Regular.ttf")
    }
    readonly property FontLoader _iconFilledLoader: FontLoader {
        source: Qt.resolvedUrl("../assets/fonts/MaterialSymbolsRounded-Filled.ttf")
    }
    readonly property bool usingStaticIcons: _iconRegularLoader.status === FontLoader.Ready
        && _iconFilledLoader.status === FontLoader.Ready

    // Typography
    readonly property string fontSans: "Adwaita Sans"
    readonly property string fontMono: "JetBrains Mono"
    readonly property string fontIcons: _iconRegularLoader.status === FontLoader.Ready
        ? _iconRegularLoader.name
        : "Material Symbols Rounded"
    readonly property string fontIconsFilled: _iconFilledLoader.status === FontLoader.Ready
        ? _iconFilledLoader.name
        : fontIcons

    readonly property int fontSizeXs: 11
    readonly property int fontSizeSm: 12
    readonly property int fontSizeMd: 14
    readonly property int fontSizeLg: 16
    readonly property int fontSizeXl: 20
    readonly property int fontSize2xl: 26

    // Radii
    readonly property int radiusSm: 10
    readonly property int radiusMd: 14
    readonly property int radiusLg: 20
    readonly property int radiusXl: 26
    readonly property int radiusPill: 999

    // Spacing
    readonly property int spaceXs: 4
    readonly property int spaceSm: 8
    readonly property int spaceMd: 12
    readonly property int spaceLg: 16
    readonly property int spaceXl: 24

    // Motion timings (ms)
    readonly property int animFast: 140
    readonly property int animNormal: 240
    readonly property int animSlow: 360

    // Hyprland layer namespace prefix (matched by ^qs-glass- in ui.lua)
    readonly property string glassNamespacePrefix: "qs-glass-"
}
