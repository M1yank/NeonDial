import QtQuick

QtObject {
    required property string theme
    readonly property var palettes: ({
        midnight: {
            name: "Midnight", background: "#f3213049", base: "#ee101725", text: "#f3f6fc", muted: "#b6c0d0",
            cpu: "#78f1d1", gpu: "#ffbc84", frames: "#92c7ff", battery: "#d7f989", memory: "#cab5ff",
            border: "#677487", badge: "#394763", track: "#3d4e68", divider: "#455263"
        },
        oled: {
            name: "OLED", background: "#000000", base: "#000000", text: "#ffffff", muted: "#c7d0db",
            cpu: "#8bffaf", gpu: "#70deff", frames: "#ffb8ef", battery: "#ffdf6d", memory: "#cbb7ff",
            border: "#586473", badge: "#222831", track: "#2d333b", divider: "#424b56"
        },
        frost: {
            name: "Frost", background: "#ffdcecff", base: "#faf5f9ff", text: "#17273b", muted: "#42536c",
            cpu: "#00685c", gpu: "#963f06", frames: "#164b9e", battery: "#526200", memory: "#6743a4",
            border: "#90a4ba", badge: "#c6daf4", track: "#c3d5e9", divider: "#a6b8ca"
        },
        amber: {
            name: "Amber", background: "#fa3a2814", base: "#f51d160c", text: "#fff4d6", muted: "#d7bb8d",
            cpu: "#ffce65", gpu: "#ff9867", frames: "#ffe992", battery: "#cce58b", memory: "#ffbca2",
            border: "#9c7741", badge: "#594024", track: "#654525", divider: "#72532e"
        },
        violet: {
            name: "Violet", background: "#fa35254d", base: "#f51e162b", text: "#f9f1ff", muted: "#d0bfdf",
            cpu: "#c9acff", gpu: "#ff97d0", frames: "#95e5ff", battery: "#d4ed93", memory: "#dfbaff",
            border: "#9372b9", badge: "#523967", track: "#584268", divider: "#654c79"
        },
        neon: {
            name: "Neon", background: "#fa26204c", base: "#f50d1425", text: "#f7f3ff", muted: "#c6bfdf",
            cpu: "#59f1ff", gpu: "#ff8fdd", frames: "#b9ff74", battery: "#ffe37b", memory: "#b4a1ff",
            border: "#9979ef", badge: "#503778", track: "#48376e", divider: "#6a52a0"
        }
    })
    readonly property var selected: palettes[theme] || palettes.midnight
    readonly property string name: selected.name
    readonly property color background: selected.background
    readonly property color base: selected.base
    readonly property color badge: selected.badge
    readonly property color text: selected.text
    readonly property color muted: selected.muted
    readonly property color cpu: selected.cpu
    readonly property color gpu: selected.gpu
    readonly property color frames: selected.frames
    readonly property color battery: selected.battery
    readonly property color memory: selected.memory
    readonly property color border: selected.border
    readonly property color track: selected.track
    readonly property color divider: selected.divider
}
