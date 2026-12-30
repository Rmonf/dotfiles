import QtQuick
import QtQuick.Layouts
import "../../config"
import "../../components"
import "../../services"

ColumnLayout {
    id: root

    spacing: Constants.spaceMd

    readonly property var primaryDisk: (SystemStatsService.disks && SystemStatsService.disks.length > 0)
        ? SystemStatsService.disks[0]
        : null
    readonly property var secondaryDisk: (SystemStatsService.disks && SystemStatsService.disks.length > 1)
        ? SystemStatsService.disks[1]
        : null

    // Top Hero Summary Tiles (persistent items — zero recreation on poll)
    RowLayout {
        Layout.fillWidth: true
        spacing: Constants.spaceMd

        HomeStatHero {
            readonly property string topo: (SystemStatsService.cpuCores > 0 && SystemStatsService.cpuThreads > 0)
                ? (SystemStatsService.cpuCores + "-Core · " + SystemStatsService.cpuThreads + " Threads")
                : ""
            icon: "memory"
            name: SystemStatsService.cpuName.length > 0 ? SystemStatsService.cpuName : "CPU"
            percent: SystemStatsService.cpuPercent
            detail: {
                const temp = SystemStatsService.cpuTempC >= 0 ? (SystemStatsService.cpuTempC + "°C") : "";
                if (temp && topo) return temp + " · " + topo;
                if (temp) return temp + " package";
                if (topo) return topo;
                return "Load";
            }
        }

        HomeStatHero {
            icon: "memory_alt"
            name: "Memory"
            percent: SystemStatsService.ramPercent
            detail: SystemStatsService.ramTotalGb > 0
                ? (SystemStatsService.ramUsedGb.toFixed(1) + " / " + SystemStatsService.ramTotalGb.toFixed(1) + " GB")
                : "—"
        }

        HomeStatHero {
            visible: SystemStatsService.hasGpu
            icon: "developer_board"
            name: SystemStatsService.gpuName.length > 0 ? SystemStatsService.gpuName : "GPU"
            percent: SystemStatsService.gpuPercent
            detail: SystemStatsService.gpuTempC >= 0
                ? (SystemStatsService.gpuTempC + "°C · " + SystemStatsService.gpuVramUsedGb.toFixed(1) + "G VRAM")
                : (SystemStatsService.gpuVramUsedGb.toFixed(1) + " / " + SystemStatsService.gpuVramTotalGb.toFixed(1) + " GB")
        }
    }

    // Resource Usage Bars Card (persistent HomeMetricRow items glide smoothly in place)
    GlassCard {
        variant: "well"
        Layout.fillWidth: true
        Layout.fillHeight: true
        padding: Constants.spaceMd

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            HomeMetricRow {
                icon: "memory"
                label: SystemStatsService.cpuName.length > 0 ? SystemStatsService.cpuName : "CPU"
                percent: SystemStatsService.cpuPercent
                badge: SystemStatsService.cpuTempC >= 0 ? (SystemStatsService.cpuTempC + "°C") : ""
            }

            HomeMetricRow {
                icon: "memory_alt"
                label: "RAM"
                percent: SystemStatsService.ramPercent
                detail: SystemStatsService.ramTotalGb > 0
                    ? (SystemStatsService.ramUsedGb.toFixed(1) + " / " + SystemStatsService.ramTotalGb.toFixed(1) + " GB")
                    : ""
            }

            HomeMetricRow {
                visible: SystemStatsService.hasGpu
                icon: "developer_board"
                label: SystemStatsService.gpuName.length > 0 ? SystemStatsService.gpuName : "GPU"
                percent: SystemStatsService.gpuPercent
                badge: SystemStatsService.gpuTempC >= 0 ? (SystemStatsService.gpuTempC + "°C") : ""
            }

            HomeMetricRow {
                visible: SystemStatsService.hasGpu && SystemStatsService.gpuVramTotalGb > 0
                icon: "sd_storage"
                label: "VRAM"
                percent: SystemStatsService.gpuVramPercent
                detail: SystemStatsService.gpuVramUsedGb.toFixed(1) + " / " + SystemStatsService.gpuVramTotalGb.toFixed(1) + " GB"
            }

            HomeMetricRow {
                visible: root.primaryDisk !== null
                icon: "hard_drive"
                label: root.primaryDisk ? ("Disk (" + root.primaryDisk.mount + ")") : "Disk"
                percent: root.primaryDisk ? root.primaryDisk.percent : 0
                detail: root.primaryDisk ? (root.primaryDisk.usedGb.toFixed(1) + " / " + root.primaryDisk.totalGb.toFixed(1) + " GB") : ""
            }

            HomeMetricRow {
                visible: root.secondaryDisk !== null
                icon: "hard_drive"
                label: root.secondaryDisk ? ("Disk (" + root.secondaryDisk.mount + ")") : "Disk"
                percent: root.secondaryDisk ? root.secondaryDisk.percent : 0
                detail: root.secondaryDisk ? (root.secondaryDisk.usedGb.toFixed(1) + " / " + root.secondaryDisk.totalGb.toFixed(1) + " GB") : ""
            }
        }
    }

    // 2x2 System Info Grid Card (persistent tiles)
    GlassCard {
        variant: "well"
        Layout.fillWidth: true
        padding: Constants.spaceMd

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            rowSpacing: Constants.spaceSm
            columnSpacing: Constants.spaceMd

            HomeInfoTile {
                icon: "computer"
                label: "Host"
                value: SystemStatsService.userName + "@" + (SystemStatsService.hostName || "linux")
            }

            HomeInfoTile {
                icon: "schedule"
                label: "Uptime"
                value: SystemStatsService.uptimeText || "—"
            }

            HomeInfoTile {
                icon: "layers"
                label: "Hyprland"
                value: SystemStatsService.hyprlandVersion || "—"
            }

            HomeInfoTile {
                icon: "terminal"
                label: "Kernel"
                value: SystemStatsService.kernelVersion || "—"
            }
        }
    }
}
