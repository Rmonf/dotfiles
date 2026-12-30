import QtQuick
import Quickshell.Io
import "../config"
import "../services"

Item {
    id: root

    IpcHandler {
        target: "shell"

        function togglePlayground(): void {
            HostConfig.playgroundVisible = !HostConfig.playgroundVisible;
        }

        function setPlayground(visible: bool): void {
            HostConfig.playgroundVisible = visible;
        }

        function toggleHome(): bool {
            return HostConfig.toggleHome();
        }

        function setHome(visible: bool): void {
            HostConfig.setHomeVisible(visible);
        }

        function toggleLauncher(): bool {
            return HostConfig.toggleLauncher();
        }

        function openLauncher(mode: string): bool {
            return HostConfig.openLauncher(mode);
        }

        function setLauncher(visible: bool): void {
            HostConfig.setLauncherVisible(visible);
        }

        function toggleLauncherLayout(): string {
            return HostConfig.toggleLauncherLayout();
        }

        function setHomeSection(section: string): string {
            return HostConfig.setHomeSection(section);
        }

        function setHomeWidth(px: int): int {
            return HostConfig.setHomeWidth(px);
        }

        function setHomeHeight(px: int): int {
            return HostConfig.setHomeHeight(px);
        }

        function toggleNightLight(): bool {
            return NightLightService.toggle();
        }

        function setNightLightTemp(kelvin: int): int {
            return NightLightService.setTemperature(kelvin);
        }

        function toggleCaffeine(): bool {
            return CaffeineService.toggle();
        }

        function refreshWeather(): void {
            WeatherService.refresh();
        }

        function refreshCalendar(): void {
            CalendarService.refresh();
        }

        function setSyncSystemTheme(enabled: bool): bool {
            HostConfig.syncSystemTheme = enabled;
            if (enabled) ThemeService.syncSystemAppearance();
            return HostConfig.syncSystemTheme;
        }

        function toggleBar(): bool {
            HostConfig.toggleBar();
            return HostConfig.barVisible;
        }

        function setBarVisible(visible: bool): void {
            HostConfig.barVisible = visible;
            if (!visible) HostConfig.closePopovers();
        }

        function toggleBarMode(): string {
            HostConfig.toggleBarMode();
            return HostConfig.barMode;
        }

        function setMediaBadgeMode(mode: string): string {
            return HostConfig.setMediaBadgeMode(mode);
        }

        function cycleMediaBadgeMode(): string {
            return HostConfig.cycleMediaBadgeMode();
        }

        function setVisualizerStyle(style: string): string {
            return HostConfig.setVisualizerStyle(style);
        }

        function toggleVisualizerStyle(): string {
            return HostConfig.toggleVisualizerStyle();
        }

        function setBarWaveScale(scale: real): real {
            return HostConfig.setBarWaveScale(scale);
        }

        function setBarVizWidth(px: int): int {
            return HostConfig.setBarVizWidth(px);
        }

        function setMiniVizWidth(px: int): int {
            return HostConfig.setMiniVizWidth(px);
        }

        function setMediaWaveHeight(px: real): real {
            return HostConfig.setMediaWaveHeight(px);
        }

        function setBarFont(fontName: string): string {
            return HostConfig.setBarFont(fontName);
        }

        function setWidgetFont(widgetId: string, fontName: string): string {
            return HostConfig.setWidgetFont(widgetId, fontName);
        }

        function clearWidgetFont(widgetId: string): string {
            return HostConfig.setWidgetFont(widgetId, "");
        }

        function openPopover(name: string): void {
            HostConfig.openPopover(name, "");
        }

        function closePopovers(): void {
            HostConfig.closePopovers();
        }

        function toggleDnd(): bool {
            NotificationStore.toggleDnd();
            return NotificationStore.dnd;
        }

        function testNotification(preset: string): string {
            return NotificationStore.injectTest(preset);
        }

        function clearNotifications(): void {
            NotificationStore.clearHistory();
        }

        function switcherNext(): bool {
            return SwitcherService.next();
        }

        function switcherPrev(): bool {
            return SwitcherService.prev();
        }

        function commitSwitcher(): bool {
            return SwitcherService.commit();
        }

        function cancelSwitcher(): bool {
            return SwitcherService.cancel();
        }

        function testOsd(preset: string): string {
            return OsdService.showTest(preset);
        }

        function showOsd(title: string, subtitle: string, icon: string, valueText: string): void {
            OsdService.show({
                key: "custom:" + (title || "osd"),
                kind: "toggle",
                icon: icon && icon.length > 0 ? icon : "info",
                title: title || "Notice",
                subtitle: subtitle || "",
                valueText: valueText || "",
                active: true,
                tone: "accent"
            });
        }

        function clearOsd(): void {
            OsdService.clear();
        }

        function setOsdWidth(px: int): int {
            return HostConfig.setOsdWidth(px);
        }

        function setOsdDuration(ms: int): int {
            return HostConfig.setOsdDuration(ms);
        }

        function setAppearance(mode: string): string {
            const ok = HostConfig.setAppearance(mode);
            return ok ? ("appearance:" + HostConfig.appearanceMode) : ("unknown:" + mode);
        }

        function cycleAppearance(): string {
            return HostConfig.cycleAppearance();
        }

        function setLaptopPreview(enabled: bool): void {
            HostConfig.laptopPreviewMode = enabled;
        }

        function applyPreset(name: string): string {
            const ok = HostConfig.applyPreset(name);
            return ok ? ("applied:" + HostConfig.activePreset) : ("unknown:" + name);
        }

        function listPresets(): string {
            return JSON.stringify(HostConfig.allPresets.map(p => p.name));
        }

        function reloadTheme(): void {
            Theme.reload();
        }

        function setMatugenScheme(scheme: string): string {
            return ThemeService.setScheme(scheme);
        }

        function cycleMatugenScheme(): string {
            return ThemeService.cycleScheme(1);
        }

        function listMatugenSchemes(): string {
            return JSON.stringify(ThemeService.schemes.map(s => s.id));
        }

        function setMatugenSource(index: int): int {
            return ThemeService.setSourceIndex(index);
        }

        function setMatugenContrast(contrast: real): real {
            return ThemeService.setContrast(contrast);
        }

        function setWallpaper(path: string): void {
            WallpaperService.apply(path);
        }

        function cycleWallpaper(step: int): void {
            WallpaperService.cycle(step);
        }

        function shuffleWallpaper(): void {
            WallpaperService.shuffle();
        }

        function setWallpaperTransition(type: string): string {
            return HostConfig.setWallpaperTransition(type);
        }

        function setWallpaperTransitionDuration(sec: real): real {
            return HostConfig.setWallpaperTransitionDuration(sec);
        }

        function listWallpaperMemory(): string {
            return JSON.stringify(HostConfig.wallpaperMemory);
        }

        function forgetWallpaperMemory(path: string): bool {
            return HostConfig.forgetWallpaperMemory(path);
        }

        function status(): string {
            return JSON.stringify({
                barVisible: HostConfig.barVisible,
                barMode: HostConfig.barMode,
                barFont: HostConfig.barFont,
                widgetFonts: HostConfig.widgetFonts,
                mediaBadgeMode: HostConfig.mediaBadgeMode,
                visualizerStyle: HostConfig.visualizerStyle,
                barWaveScale: HostConfig.barWaveScale,
                barVizWidth: HostConfig.barVizWidth,
                miniVizWidth: HostConfig.miniVizWidth,
                mediaWaveHeight: HostConfig.mediaWaveHeight,
                activePopover: HostConfig.activePopover,
                appearanceMode: HostConfig.appearanceMode,
                effectiveTintAlpha: Number(Theme.glassTintAlphaEffective.toFixed(2)),
                playgroundVisible: HostConfig.playgroundVisible,
                homeVisible: HostConfig.homeVisible,
                homeSection: HostConfig.homeSection,
                launcherVisible: HostConfig.launcherVisible,
                launcherMode: HostConfig.launcherMode,
                launcherLayout: HostConfig.launcherLayout,
                homeWidth: HostConfig.homeWidth,
                homeHeight: HostConfig.homeHeight,
                uptimeText: SystemStatsService.uptimeText,
                cpuPercent: SystemStatsService.cpuPercent,
                ramPercent: SystemStatsService.ramPercent,
                gpuPercent: SystemStatsService.gpuPercent,
                nightLightEnabled: NightLightService.enabled,
                nightLightTemp: NightLightService.temperature,
                caffeineActive: CaffeineService.active,
                syncSystemTheme: HostConfig.syncSystemTheme,
                weatherReady: WeatherService.ready,
                weatherTempC: WeatherService.tempC,
                calendarReady: CalendarService.ready,
                calendarNeedsSetup: CalendarService.needsSetup,
                calendarAccounts: CalendarService.accounts.length,
                calendarEventCount: CalendarService.events.length,
                showBattery: HostConfig.showBattery,
                showBrightness: HostConfig.showBrightness,
                volumePercent: AudioService.volumePercent,
                muted: AudioService.muted,
                mediaTitle: MediaService.barLabel,
                networkLabel: NetworkService.activeLabel,
                privacyActive: PrivacyService.anyActive,
                dnd: NotificationStore.dnd,
                notificationServerEnabled: NotificationStore.serverEnabled,
                notificationToastCount: NotificationStore.toastCount,
                notificationHistoryCount: NotificationStore.historyCount,
                notificationUnreadCount: NotificationStore.unreadCount,
                osdCount: OsdService.totalCount,
                osdWidth: HostConfig.osdWidth,
                osdDurationMs: HostConfig.osdDurationMs,
                switcherOpen: SwitcherService.open,
                switcherCount: SwitcherService.count,
                activePreset: HostConfig.activePreset,
                glassTintAlpha: HostConfig.glassTintAlpha,
                glassSpecular: HostConfig.glassSpecular,
                glassDispersion: HostConfig.glassDispersion,
                glassBevelWidth: HostConfig.glassBevelWidth,
                glassRimThickness: HostConfig.glassRimThickness,
                glassPointerGlow: HostConfig.glassPointerGlow,
                glassCornerRadius: HostConfig.glassCornerRadius,
                primary: Theme.primary.toString(),
                matugenScheme: HostConfig.matugenScheme,
                matugenSourceIndex: HostConfig.matugenSourceIndex,
                matugenContrast: HostConfig.matugenContrast,
                sourceColors: ThemeService.sourceColors,
                wallpaper: Theme.wallpaper,
                awwwRunning: WallpaperService.awwwRunning,
                awwwWallpaper: WallpaperService.awwwCurrentPath,
                monitorFps: WallpaperService.monitorFps,
                wallpaperTransition: HostConfig.wallpaperTransition,
                wallpaperTransitionDuration: HostConfig.wallpaperTransitionDuration
            });
        }
    }
}
