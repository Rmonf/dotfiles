import QtQuick
import Quickshell
import "../../../config"
import "../../../components"

Item {
    id: root

    property int popoverTopOffset: 48
    property int barEdgeMargin: 16
    property var barWindows: []

    // Lazy-loads each PanelWindow popover on demand and unloads cleanly after fade-out
    component PopoverSlot: Item {
        id: slot
        required property var host           // BarPopovers: its ids are out of reach in an inline component
        property string popoverName: ""
        property string align: "right"
        property bool isOpen: HostConfig.activePopover === popoverName
        property bool entered: false
        property Component popoverComponent: null

        onIsOpenChanged: {
            if (isOpen) {
                unloadTimer.stop();
                loader.active = true;
                Qt.callLater(() => {
                    if (slot.isOpen) slot.entered = true;
                });
            } else {
                slot.entered = false;
                // If switching directly to another popover or opening Home, unload immediately
                // so HyprlandFocusGrab and blur never conflict or ghost.
                if (HostConfig.activePopover.length > 0 || HostConfig.homeVisible) {
                    unloadTimer.stop();
                    loader.active = false;
                } else {
                    unloadTimer.restart();
                }
            }
        }

        Connections {
            target: HostConfig
            function onHomeVisibleChanged() {
                if (HostConfig.homeVisible && loader.active) {
                    slot.entered = false;
                    unloadTimer.stop();
                    loader.active = false;
                }
            }
        }

        Timer {
            id: unloadTimer
            interval: 210
            repeat: false
            onTriggered: {
                if (!slot.isOpen) {
                    loader.active = false;
                }
            }
        }

        LazyLoader {
            id: loader
            active: false
            component: slot.popoverComponent

            // Runs inside `active = true`, before the popover is ever shown
            onItemChanged: {
                const p = item as GlassPopover;
                if (!p) return;
                p.align = slot.align;
                p.barEdgeMargin = Qt.binding(() => slot.host.barEdgeMargin);
                p.topOffset = Qt.binding(() => slot.host.popoverTopOffset);
                p.barWindows = Qt.binding(() => slot.host.barWindows);
                p.open = Qt.binding(() => slot.entered);
                p.dismissRequested.connect(HostConfig.closePopovers);
            }
        }
    }

    PopoverSlot {
        host: root
        popoverName: "media"
        align: "left"
        popoverComponent: Component { MediaPopover {} }
    }

    PopoverSlot {
        host: root
        popoverName: "audio"
        popoverComponent: Component { AudioPopover {} }
    }

    PopoverSlot {
        host: root
        popoverName: "network"
        popoverComponent: Component { NetworkPopover {} }
    }

    PopoverSlot {
        host: root
        popoverName: "session"
        popoverComponent: Component { SessionPopover {} }
    }

    PopoverSlot {
        host: root
        popoverName: "brightness"
        popoverComponent: Component { BrightnessPopover {} }
    }

    PopoverSlot {
        host: root
        popoverName: "battery"
        popoverComponent: Component { BatteryPopover {} }
    }

    PopoverSlot {
        host: root
        popoverName: "notifications"
        popoverComponent: Component { NotificationsPopover {} }
    }

    PopoverSlot {
        host: root
        popoverName: "privacy"
        popoverComponent: Component { PrivacyPopover {} }
    }
}
