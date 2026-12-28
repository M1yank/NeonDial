import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card
    required property Telemetry telemetry
    required property string frames
    required property ThemePalette themeColors
    required property int detail
    required property string gtt
    required property real zoom
    property bool editing: false
    property string editHint: "EDIT MODE"
    readonly property real headerHeight: pad + header.height + readings.spacing / 2
    readonly property real pad: 10 * zoom
    readonly property real statGap: 7 * zoom
    readonly property int labelSize: Math.max(8, Math.round(13 * zoom))
    readonly property int valueSize: Math.max(9, Math.round(13 * zoom))
    readonly property real labelWidth: Math.ceil(labelMetrics.advanceWidth)

    implicitWidth: Math.ceil(Math.max([218, 286, 300][detail] * zoom,
                                     2 * pad + labelWidth + statGap + valueMetrics.advanceWidth))
    implicitHeight: Math.ceil(readings.implicitHeight + 2 * pad)
    radius: 12 * zoom
    color: themeColors.background
    gradient: Gradient {
        GradientStop { position: 0; color: card.themeColors.background }
        GradientStop { position: 1; color: card.themeColors.base }
    }
    border.color: editing ? themeColors.cpu : themeColors.border
    border.width: editing ? 2 : 1

    TextMetrics {
        id: labelMetrics
        text: card.detail === 0 ? "FPS / ms" : "Shared GPU (GTT)"
        font.family: "Noto Sans"
        font.weight: Font.DemiBold
        font.pixelSize: card.labelSize
    }
    TextMetrics {
        id: valueMetrics
        text: "~120 FPS · 16.7 ms"
        font.family: "Hack"
        font.weight: Font.Bold
        font.pixelSize: card.valueSize
    }

    component HudLabel: Text {
        color: card.themeColors.muted
        font.family: "Noto Sans"
        font.weight: Font.DemiBold
        font.pixelSize: card.labelSize
        elide: Text.ElideRight
    }

    component HudValue: Text {
        color: card.themeColors.text
        font.family: "Hack"
        font.weight: Font.Bold
        font.pixelSize: card.valueSize
        minimumPixelSize: Math.max(6, Math.round(9 * card.zoom))
        fontSizeMode: Text.HorizontalFit
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
    }

    component Stat: RowLayout {
        id: stat
        required property string name
        required property string reading
        property color accent: card.themeColors.muted
        spacing: card.statGap
        HudLabel {
            text: stat.name
            color: stat.accent
            Layout.preferredWidth: card.labelWidth
            Layout.minimumWidth: card.labelWidth
        }
        HudValue {
            text: stat.reading
            color: stat.accent
            Layout.fillWidth: true
            Layout.minimumWidth: 0
        }
    }

    component LoadMeter: ColumnLayout {
        id: meter
        required property string name
        required property real load
        required property string reading
        required property color accent
        spacing: 3 * card.zoom
        Stat {
            Layout.fillWidth: true
            name: meter.name
            accent: meter.accent
            reading: meter.reading
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(2, 4 * card.zoom)
            color: card.themeColors.track
            radius: height / 2
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, (meter.load || 0) / 100))
                height: parent.height
                color: meter.accent
                radius: height / 2
            }
        }
    }

    ColumnLayout {
        id: readings
        anchors.fill: parent
        anchors.margins: card.pad
        spacing: 4 * card.zoom

        RowLayout {
            id: header
            Layout.fillWidth: true
            spacing: 7 * card.zoom
            Rectangle {
                Layout.preferredWidth: 7 * card.zoom
                Layout.preferredHeight: 7 * card.zoom
                radius: width / 2
                color: card.themeColors.cpu
            }
            HudLabel {
                text: "NEONDIAL"
                color: card.themeColors.text
                font.weight: Font.ExtraBold
                font.letterSpacing: 0.9 * card.zoom
                font.pixelSize: Math.max(10, Math.round(14 * card.zoom))
                Layout.fillWidth: true
            }
            Rectangle {
                color: card.themeColors.badge
                radius: 4 * card.zoom
                implicitWidth: Math.min(modeText.implicitWidth + 12 * card.zoom, 119 * card.zoom)
                implicitHeight: modeText.implicitHeight + 4 * card.zoom
                HudLabel {
                    id: modeText
                    anchors.fill: parent
                    anchors.leftMargin: 5 * card.zoom
                    anchors.rightMargin: 5 * card.zoom
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: card.editing ? card.editHint : ["COMPACT", "STANDARD", "DETAILED"][card.detail]
                    color: card.editing ? card.themeColors.cpu : card.themeColors.text
                    font.pixelSize: Math.max(8, Math.round(10 * card.zoom))
                }
            }
        }
        LoadMeter { Layout.fillWidth: true; name: "CPU"; load: card.telemetry.cpuLoad; reading: card.telemetry.cpuSummary; accent: card.themeColors.cpu }
        LoadMeter { Layout.fillWidth: true; name: "GPU"; load: card.telemetry.gpuLoad; reading: card.telemetry.gpuSummary; accent: card.themeColors.gpu }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: card.themeColors.divider }
        Stat { Layout.fillWidth: true; name: "FPS / ms"; reading: card.frames; accent: card.themeColors.frames }
        Stat { Layout.fillWidth: true; name: "Battery"; reading: card.detail === 0 ? card.telemetry.batteryPercent : card.telemetry.batterySummary; accent: card.themeColors.battery }
        Stat { Layout.fillWidth: true; visible: card.detail >= 1; name: "APU power"; reading: card.telemetry.apuWatts; accent: card.themeColors.battery }
        Stat { Layout.fillWidth: true; visible: card.detail >= 1; name: "System RAM"; reading: card.telemetry.ram; accent: card.themeColors.memory }
        Stat { Layout.fillWidth: true; visible: card.detail >= 1; name: "Reserved VRAM"; reading: card.telemetry.vram; accent: card.themeColors.gpu }
        Stat { Layout.fillWidth: true; visible: card.detail >= 1; name: "Shared GPU (GTT)"; reading: card.gtt; accent: card.themeColors.memory }
        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; visible: card.detail === 2; color: card.themeColors.divider }
        Stat { Layout.fillWidth: true; visible: card.detail === 2; name: "Swap"; reading: card.telemetry.swap }
        Stat { Layout.fillWidth: true; visible: card.detail === 2; name: "Clocks CPU/GPU"; reading: card.telemetry.clocks }
        Stat { Layout.fillWidth: true; visible: card.detail === 2; name: "Fans CPU/GPU"; reading: card.telemetry.fans }
        Stat { Layout.fillWidth: true; visible: card.detail === 2; name: "Disk I/O"; reading: card.telemetry.disk }
        Stat { Layout.fillWidth: true; visible: card.detail === 2; name: "Network"; reading: card.telemetry.network }
    }
}
