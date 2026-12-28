import QtQuick
import org.kde.ksysguard.sensors as Sensors

Item {
    id: telemetry
    visible: false
    property int detail: 1
    readonly property bool expanded: detail >= 1
    readonly property bool detailed: detail === 2
    readonly property string batteryRoot: "@BATTERY_ROOT@"

    // KDE still publishes on its shared 500 ms cadence. These limits prevent
    // the HUD from reformatting or redrawing on every backend update.
    component FastReading: Sensors.Sensor { updateRateLimit: 950 }
    component NormalReading: Sensors.Sensor { updateRateLimit: 1950 }
    component BatteryReading: Sensors.Sensor { updateRateLimit: 4950 }

    function value(sensor) {
        const v = sensor.value
        return typeof v === "number" && isFinite(v) ? v : NaN
    }
    function number(sensor, digits, suffix, divisor = 1) {
        const v = value(sensor) / divisor
        return isFinite(v) ? v.toFixed(digits) + suffix : "—"
    }
    function memory(used, total) {
        const gib = 1073741824
        const a = value(used) / gib
        const b = value(total) / gib
        return isFinite(a) && isFinite(b) ? a.toFixed(1) + " / " + b.toFixed(1) + " GiB" : "—"
    }
    function rate(sensor) {
        const b = value(sensor)
        if (!isFinite(b)) return "—"
        if (b < 1024) return b.toFixed(0) + " B/s"
        if (b < 1048576) return (b / 1024).toFixed(1) + " KiB/s"
        return (b / 1048576).toFixed(1) + " MiB/s"
    }
    function batteryPower() {
        const watts = value(batteryRate)
        if (!isFinite(watts)) return "—"
        if (Math.abs(watts) < 0.05) return "0.0 W"
        return (watts < 0 ? "↓ " : "↑ ") + Math.abs(watts).toFixed(1) + " W"
    }

    readonly property real cpuLoad: value(cpuUsage)
    readonly property real gpuLoad: value(gpuUsage)
    readonly property string cpuSummary: number(cpuUsage, 0, "%") + "   " + number(cpuTemp, 0, "°C")
    readonly property string gpuSummary: number(gpuUsage, 0, "%") + "   " + number(gpuTemp, 0, "°C")
    readonly property string batteryPercent: number(batteryCharge, 0, "%")
    readonly property string batterySummary: batteryPercent + "   " + batteryPower()
    readonly property string apuWatts: number(apuPower, 1, " W")
    readonly property string ram: memory(ramUsed, ramTotal)
    readonly property string vram: memory(vramUsed, vramTotal)
    readonly property string swap: memory(swapUsed, swapTotal)
    readonly property string clocks: number(cpuClock, 2, "", 1000) + " / " + number(gpuClock, 2, " GHz", 1000)
    readonly property string fans: number(cpuFan, 0, "") + " / " + number(gpuFan, 0, " RPM")
    readonly property string disk: "R " + rate(diskRead) + "   W " + rate(diskWrite)
    readonly property string network: "↓ " + rate(netDown) + "   ↑ " + rate(netUp)

    FastReading { id: cpuUsage; sensorId: "cpu/all/usage" }
    NormalReading { id: cpuTemp; sensorId: "cpu/all/maximumTemperature" }
    FastReading { id: gpuUsage; sensorId: "gpu/all/usage" }
    NormalReading { id: gpuTemp; sensorId: "gpu/gpu0/temperature" }
    NormalReading { id: apuPower; sensorId: "gpu/gpu0/power1"; enabled: telemetry.expanded }
    NormalReading { id: ramUsed; sensorId: "memory/physical/used"; enabled: telemetry.expanded }
    NormalReading { id: ramTotal; sensorId: "memory/physical/total"; enabled: telemetry.expanded }
    NormalReading { id: vramUsed; sensorId: "gpu/all/usedVram"; enabled: telemetry.expanded }
    NormalReading { id: vramTotal; sensorId: "gpu/all/totalVram"; enabled: telemetry.expanded }
    BatteryReading {
        id: batteryCharge
        sensorId: telemetry.batteryRoot ? telemetry.batteryRoot + "/chargePercentage" : ""
        enabled: telemetry.batteryRoot !== ""
    }
    BatteryReading {
        id: batteryRate
        sensorId: telemetry.batteryRoot ? telemetry.batteryRoot + "/chargeRate" : ""
        enabled: telemetry.expanded && telemetry.batteryRoot !== ""
    }
    NormalReading { id: swapUsed; sensorId: "memory/swap/used"; enabled: telemetry.detailed }
    NormalReading { id: swapTotal; sensorId: "memory/swap/total"; enabled: telemetry.detailed }
    NormalReading { id: cpuClock; sensorId: "cpu/all/averageFrequency"; enabled: telemetry.detailed }
    NormalReading { id: gpuClock; sensorId: "gpu/gpu0/coreFrequency"; enabled: telemetry.detailed }
    NormalReading { id: cpuFan; sensorId: "lmsensors/asus-isa-0000/fan1"; enabled: telemetry.detailed }
    NormalReading { id: gpuFan; sensorId: "lmsensors/asus-isa-0000/fan2"; enabled: telemetry.detailed }
    FastReading { id: diskRead; sensorId: "disk/all/read"; enabled: telemetry.detailed }
    FastReading { id: diskWrite; sensorId: "disk/all/write"; enabled: telemetry.detailed }
    FastReading { id: netDown; sensorId: "network/all/download"; enabled: telemetry.detailed }
    FastReading { id: netUp; sensorId: "network/all/upload"; enabled: telemetry.detailed }
}
