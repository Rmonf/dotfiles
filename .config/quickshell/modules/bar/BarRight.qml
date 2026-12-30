import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../services"

RowLayout {
    id: root

    readonly property string barSection: "right"
    spacing: 6

    // Live Privacy indicator (only visible while mic, camera, or screen share is active)
    BarPill {
        visible: PrivacyService.anyActive
        icon: PrivacyService.screenShareActive
            ? "screen_share"
            : (PrivacyService.cameraActive ? "videocam" : "mic")
        alert: true
        active: HostConfig.activePopover === "privacy"
        horizontalPadding: 7

        onLeftClicked: (section) => HostConfig.togglePopover("privacy", section)
    }

    // Notifications bell (DND toggle on right-click, recent history popover on left-click)
    BarPill {
        icon: NotificationStore.bellIcon
        active: HostConfig.activePopover === "notifications"
        badgeDot: NotificationStore.dnd ? NotificationStore.hasCriticalUnread : NotificationStore.unreadCount > 0
        badgeColor: NotificationStore.highestUnreadUrgency === "critical"
            ? Theme.error
            : (NotificationStore.highestUnreadUrgency === "low"
                ? Theme.textOnSurfaceVariant
                : Theme.primary)
        horizontalPadding: 7

        onLeftClicked: (section) => HostConfig.togglePopover("notifications", section)
        onRightClicked: NotificationStore.toggleDnd()
    }

    // Network (icon-only on bar, inline Wi-Fi/Ethernet popover on click)
    BarPill {
        icon: NetworkService.networkIcon
        active: HostConfig.activePopover === "network"
        horizontalPadding: 7

        onLeftClicked: (section) => HostConfig.togglePopover("network", section)
        onRightClicked: {
            if (NetworkService.hasWifiHardware) {
                NetworkService.toggleWifi();
            }
        }
    }

    // Volume (icon X% style)
    BarPill {
        widgetId: "volume"
        icon: AudioService.volumeIcon
        text: AudioService.muted ? "Mute" : (AudioService.volumePercent + "%")
        mono: true
        active: HostConfig.activePopover === "audio"

        onLeftClicked: (section) => HostConfig.togglePopover("audio", section)
        onRightClicked: AudioService.toggleMute()
        onMiddleClicked: AudioService.toggleMute()
        onWheeled: (steps) => AudioService.stepVolume(steps * 0.05)
    }

    // Brightness (laptop-portable, gated by HostConfig.showBrightness)
    BarPill {
        widgetId: "brightness"
        visible: HostConfig.showBrightness
        icon: BrightnessService.brightnessIcon
        text: BrightnessService.percent + "%"
        mono: true
        active: HostConfig.activePopover === "brightness"

        onLeftClicked: (section) => HostConfig.togglePopover("brightness", section)
        onWheeled: (steps) => BrightnessService.step(steps * 0.05)
    }

    // Battery (laptop-portable, icon X% style, gated by HostConfig.showBattery)
    BarPill {
        widgetId: "battery"
        visible: HostConfig.showBattery
        icon: PowerService.batteryIcon
        text: PowerService.percentage + "%"
        mono: true
        alert: PowerService.isLow
        active: HostConfig.activePopover === "battery"

        onLeftClicked: (section) => HostConfig.togglePopover("battery", section)
    }

    // Session / Power menu (crimson danger gradient when active)
    BarPill {
        icon: "power_settings_new"
        active: HostConfig.activePopover === "session"
        activeGradStart: Theme.error
        activeGradEnd: "#ff4d6d"
        activeFgColor: "#ffffff"
        horizontalPadding: 7

        onLeftClicked: (section) => HostConfig.togglePopover("session", section)
    }
}
