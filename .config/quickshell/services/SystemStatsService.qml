pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    // Poll heavy stats (nvidia-smi, sensors, df) ONLY while System Monitoring tab is visible
    property bool active: HostConfig.homeVisible && HostConfig.homeSection === "stats"

    // Host metadata
    property string userName: Quickshell.env("USER") || "user"
    property string hostName: ""
    property string kernelVersion: ""
    property string hyprlandVersion: ""
    property string uptimeText: ""

    // CPU
    property string cpuName: ""
    property int cpuCores: 0
    property int cpuThreads: 0
    property int cpuPercent: 0
    property int cpuTempC: -1
    property real _prevCpuTotal: 0
    property real _prevCpuIdle: 0
    // Forget the last visit, or the first reading would be the average since then
    onActiveChanged: if (active) _prevCpuTotal = 0

    // RAM
    property real ramUsedGb: 0
    property real ramTotalGb: 0
    property int ramPercent: 0

    // GPU (NVIDIA via nvidia-smi, fallback to sysfs DRM for Intel/AMD iGPU laptops)
    property bool hasGpu: false
    property string gpuName: ""
    property int gpuPercent: 0
    property int gpuTempC: -1
    property real gpuVramUsedGb: 0
    property real gpuVramTotalGb: 0
    property int gpuVramPercent: 0

    // Disks (deduplicated '/' and '/home')
    property var disks: []

    readonly property string _collectorScript: [
        "export LC_ALL=C",
        "set -u",
        // Host & uptime
        "printf 'HOST|%s\\n' \"$(uname -n 2>/dev/null || echo linux)\"",
        "awk '{s=int($1); d=int(s/86400); h=int((s%86400)/3600); m=int((s%3600)/60); if(d>0) printf \"UP|%dd %dh %dm\\n\", d, h, m; else if(h>0) printf \"UP|%dh %dm\\n\", h, m; else printf \"UP|%dm\\n\", m}' /proc/uptime 2>/dev/null",
        // CPU jiffies (for delta across ticks, plus optional quick sample on first read)
        "awk '/^cpu /{t=0; for(i=2;i<=NF;i++) t+=$i; idle=$5+$6; printf \"CPU|%.0f|%.0f\\n\", t, idle; exit}' /proc/stat 2>/dev/null",
        // CPU temperature: lm_sensors (k10temp Tctl / coretemp Package / zenpower) then sysfs thermal_zone
        "cpu_t=-1",
        "if command -v sensors >/dev/null 2>&1; then",
        "  t=$(sensors -u 2>/dev/null | awk '",
        "    /^k10temp|^zenpower|^coretemp|^cpu_thermal/{sec=1; next}",
        "    /^$/{sec=0}",
        "    sec && /Tctl:/{want=1; next}",
        "    sec && /Package id 0:/{want=1; next}",
        "    sec && want && /temp[0-9]+_input:/{printf \"%d\", $2+0.5; found=1; exit}",
        "    sec && /temp1_input:/ && fallback==\"\"{fallback=sprintf(\"%d\", $2+0.5)}",
        "    END{if(!found && fallback!=\"\") print fallback}",
        "  ')",
        "  [ -n \"$t\" ] && cpu_t=$t",
        "fi",
        "if [ \"$cpu_t\" = \"-1\" ]; then",
        "  for z in /sys/class/thermal/thermal_zone*; do",
        "    [ -r \"$z/type\" ] && [ -r \"$z/temp\" ] || continue",
        "    ty=$(cat \"$z/type\" 2>/dev/null)",
        "    case \"$ty\" in x86_pkg_temp|k10temp|acpitz|coretemp|TCPU) v=$(cat \"$z/temp\" 2>/dev/null); [ -n \"$v\" ] && cpu_t=$((v / 1000)); break ;; esac",
        "  done",
        "fi",
        "printf 'CPUTEMP|%s\\n' \"$cpu_t\"",
        // RAM from /proc/meminfo
        "awk '/^MemTotal:/{tot=$2} /^MemAvailable:/{avail=$2} END{if(tot>0){used=tot-avail; printf \"RAM|%.2f|%.2f|%d\\n\", used/1048576, tot/1048576, int((used*100/tot)+0.5)}}' /proc/meminfo 2>/dev/null",
        // GPU: NVIDIA first, else sysfs DRM card
        "nv=",
        "if command -v nvidia-smi >/dev/null 2>&1; then",
        "  nv=$(timeout 2 nvidia-smi --query-gpu=name,utilization.gpu,temperature.gpu,memory.used,memory.total --format=csv,noheader,nounits 2>/dev/null | head -n1)",
        "fi",
        "if [ -n \"$nv\" ]; then",
        "  printf 'GPUNV|%s\\n' \"$nv\"",
        "else",
        "  for c in /sys/class/drm/card[0-9]/device; do",
        "    [ -r \"$c/gpu_busy_percent\" ] || continue",
        "    busy=$(cat \"$c/gpu_busy_percent\" 2>/dev/null)",
        "    gt=-1",
        "    for h in \"$c\"/hwmon/hwmon*/temp1_input; do [ -r \"$h\" ] && { v=$(cat \"$h\" 2>/dev/null); [ -n \"$v\" ] && gt=$((v/1000)); break; }; done",
        "    vu=0; vt=0",
        "    [ -r \"$c/mem_info_vram_used\" ] && [ -r \"$c/mem_info_vram_total\" ] && { vu=$(($(cat \"$c/mem_info_vram_used\")/1048576)); vt=$(($(cat \"$c/mem_info_vram_total\")/1048576)); }",
        "    printf 'GPUSYS|Integrated GPU|%s|%s|%s|%s\\n' \"$busy\" \"$gt\" \"$vu\" \"$vt\"",
        "    break",
        "  done",
        "fi",
        // Disks: '/' and '/home' deduplicated by target mountpoint
        "df -B1 / /home 2>/dev/null | awk 'NR>1 && !seen[$6]++ {used=$3/1073741824; tot=$2/1073741824; pct=($2>0)?int(($3*100/$2)+0.5):0; printf \"DISK|%s|%.1f|%.1f|%d\\n\", $6, used, tot, pct}'"
    ].join("\n")

    function _shortCpuName(raw: string): string {
        if (!raw) return "CPU";
        return raw
            .replace(/\(R\)|\(TM\)|\(tm\)/g, "")
            .replace(/^\d+(st|nd|rd|th)\s+Gen\s+/i, "")
            .replace(/\s+\d+-Core\s+Processor$/i, "")
            .replace(/\s+Processor$/i, "")
            .replace(/\s+CPU\s*@.*$/i, "")
            .replace(/\s+(with|w\/)\s+Radeon.*$/i, "")
            .replace(/^AMD\s+/i, "")
            .replace(/^Intel\s+Core\s+/i, "Core ")
            .replace(/\s+/g, " ")
            .trim();
    }

    function _shortGpuName(raw: string): string {
        if (!raw) return "GPU";
        return raw
            .replace(/^NVIDIA\s+/i, "")
            .replace(/^GeForce\s+/i, "")
            .replace(/^AMD\s+Radeon\s+/i, "Radeon ")
            .trim();
    }

    function _parseOutput(raw: string): void {
        const lines = raw.trim().split("\n");
        const nextDisks = [];
        let sawGpu = false;

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (line.length === 0) continue;
            const parts = line.split("|");
            const tag = parts[0];

            if (tag === "HOST" && parts.length >= 2) {
                hostName = parts[1].trim();
            } else if (tag === "UP" && parts.length >= 2) {
                uptimeText = parts[1].trim();
            } else if (tag === "CPU" && parts.length >= 3) {
                const total = parseFloat(parts[1]);
                const idle = parseFloat(parts[2]);
                if (!isNaN(total) && !isNaN(idle)) {
                    if (_prevCpuTotal > 0 && total > _prevCpuTotal) {
                        const dt = total - _prevCpuTotal;
                        const di = idle - _prevCpuIdle;
                        cpuPercent = Math.max(0, Math.min(100, Math.round(((dt - di) / dt) * 100)));
                    }
                    _prevCpuTotal = total;
                    _prevCpuIdle = idle;
                }
            } else if (tag === "CPUTEMP" && parts.length >= 2) {
                const t = parseInt(parts[1], 10);
                cpuTempC = isNaN(t) ? -1 : t;
            } else if (tag === "RAM" && parts.length >= 4) {
                const u = parseFloat(parts[1]);
                const tot = parseFloat(parts[2]);
                const p = parseInt(parts[3], 10);
                if (!isNaN(u) && !isNaN(tot)) {
                    ramUsedGb = u;
                    ramTotalGb = tot;
                    ramPercent = isNaN(p) ? 0 : Math.max(0, Math.min(100, p));
                }
            } else if (tag === "GPUNV" && parts.length >= 2) {
                const fields = parts[1].split(",").map(s => s.trim());
                if (fields.length >= 5) {
                    sawGpu = true;
                    gpuName = _shortGpuName(fields[0]);
                    const util = parseFloat(fields[1]);
                    const temp = parseFloat(fields[2]);
                    const vUsedMib = parseFloat(fields[3]);
                    const vTotMib = parseFloat(fields[4]);
                    gpuPercent = isNaN(util) ? 0 : Math.max(0, Math.min(100, Math.round(util)));
                    gpuTempC = isNaN(temp) ? -1 : Math.round(temp);
                    gpuVramUsedGb = isNaN(vUsedMib) ? 0 : Number((vUsedMib / 1024).toFixed(1));
                    gpuVramTotalGb = isNaN(vTotMib) ? 0 : Number((vTotMib / 1024).toFixed(1));
                    gpuVramPercent = (!isNaN(vTotMib) && vTotMib > 0 && !isNaN(vUsedMib))
                        ? Math.max(0, Math.min(100, Math.round((vUsedMib / vTotMib) * 100)))
                        : 0;
                }
            } else if (tag === "GPUSYS" && parts.length >= 6) {
                sawGpu = true;
                gpuName = parts[1].trim() || "GPU";
                const util = parseInt(parts[2], 10);
                const temp = parseInt(parts[3], 10);
                const vUsedMib = parseFloat(parts[4]);
                const vTotMib = parseFloat(parts[5]);
                gpuPercent = isNaN(util) ? 0 : Math.max(0, Math.min(100, util));
                gpuTempC = isNaN(temp) ? -1 : temp;
                gpuVramUsedGb = isNaN(vUsedMib) ? 0 : Number((vUsedMib / 1024).toFixed(1));
                gpuVramTotalGb = isNaN(vTotMib) ? 0 : Number((vTotMib / 1024).toFixed(1));
                gpuVramPercent = (!isNaN(vTotMib) && vTotMib > 0 && !isNaN(vUsedMib))
                    ? Math.max(0, Math.min(100, Math.round((vUsedMib / vTotMib) * 100)))
                    : 0;
            } else if (tag === "DISK" && parts.length >= 5) {
                const mount = parts[1].trim();
                const u = parseFloat(parts[2]);
                const tot = parseFloat(parts[3]);
                const p = parseInt(parts[4], 10);
                if (mount.length > 0 && !isNaN(u) && !isNaN(tot)) {
                    nextDisks.push({
                        mount: mount,
                        usedGb: u,
                        totalGb: tot,
                        percent: isNaN(p) ? 0 : Math.max(0, Math.min(100, p))
                    });
                }
            }
        }

        hasGpu = sawGpu;
        if (nextDisks.length > 0) {
            disks = nextDisks;
        }
    }

    // One-shot static host info (runs once at startup so banner has instant metadata)
    Process {
        id: staticInfoProc
        command: [
            "sh", "-c",
            "export LC_ALL=C; "
            + "printf 'USER|%s\\n' \"${USER:-$(id -un 2>/dev/null || echo user)}\"; "
            + "printf 'HOST|%s\\n' \"$(uname -n 2>/dev/null || echo linux)\"; "
            + "printf 'KERNEL|%s\\n' \"$(uname -r 2>/dev/null || echo unknown)\"; "
            + "cpu=$(awk -F: '/^model name/{gsub(/^[ \\t]+/,\"\",$2); print $2; exit}' /proc/cpuinfo 2>/dev/null); "
            + "printf 'CPU_MODEL|%s\\n' \"$cpu\"; "
            + "cores=$(lscpu -p=CORE,SOCKET 2>/dev/null | awk -F, '!/^#/{seen[$1\",\"$2]=1} END{c=0; for(k in seen) c++; print c}'); "
            + "threads=$(nproc 2>/dev/null || echo 0); "
            + "printf 'CPU_TOPO|%s|%s\\n' \"${cores:-0}\" \"${threads:-0}\"; "
            + "hv=$(hyprctl version -j 2>/dev/null | sed -n 's/.*\"version\"[[:space:]]*:[[:space:]]*\"\\([^\"]*\\)\".*/\\1/p' | head -n1); "
            + "[ -z \"$hv\" ] && hv=$(hyprctl version 2>/dev/null | sed -n 's/.*Hyprland[[:space:]]\\+\\([0-9][^[:space:],]*\\).*/\\1/p' | head -n1); "
            + "printf 'HYPR|%s\\n' \"${hv:-unknown}\""
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].trim().split("|");
                    if (parts.length < 2) continue;
                    const tag = parts[0];
                    const val = parts[1].trim();
                    if (tag === "USER" && val.length > 0) root.userName = val;
                    else if (tag === "HOST" && val.length > 0) root.hostName = val;
                    else if (tag === "KERNEL" && val.length > 0) root.kernelVersion = val;
                    else if (tag === "CPU_MODEL" && val.length > 0) root.cpuName = root._shortCpuName(val);
                    else if (tag === "CPU_TOPO" && parts.length >= 3) {
                        const c = parseInt(parts[1], 10);
                        const t = parseInt(parts[2], 10);
                        if (!isNaN(c) && c > 0) root.cpuCores = c;
                        if (!isNaN(t) && t > 0) root.cpuThreads = t;
                    }
                    else if (tag === "HYPR" && val.length > 0) root.hyprlandVersion = val;
                }
            }
        }
    }

    Process {
        id: statsProc
        command: ["sh", "-c", root._collectorScript]
        stdout: StdioCollector {
            onStreamFinished: {
                const hadPrevCpu = root._prevCpuTotal > 0;
                root._parseOutput(text);
                // On the very first sample, take a quick 280ms follow-up so CPU % populates immediately
                if (!hadPrevCpu && root.active) {
                    fastDeltaTimer.restart();
                }
            }
        }
    }

    Timer {
        id: fastDeltaTimer
        interval: 280
        repeat: false
        onTriggered: {
            if (root.active && !statsProc.running) {
                statsProc.running = true;
            }
        }
    }

    Timer {
        id: pollTimer
        interval: 2500
        repeat: true
        running: root.active
        triggeredOnStart: true
        onTriggered: {
            if (!statsProc.running) {
                statsProc.running = true;
            }
        }
    }

    Process {
        id: uptimeProc
        command: [
            "awk",
            "{s=int($1); d=int(s/86400); h=int((s%86400)/3600); m=int((s%3600)/60); if(d>0) printf \"%dd %dh %dm\\n\", d, h, m; else if(h>0) printf \"%dh %dm\\n\", h, m; else printf \"%dm\\n\", m}",
            "/proc/uptime"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim();
                if (v.length > 0) root.uptimeText = v;
            }
        }
    }

    function refreshUptime(): void {
        if (!uptimeProc.running) {
            uptimeProc.running = true;
        }
    }
}
