import QtQuick
import org.kde.layershell as LayerShell

QtObject {
    id: scene
    readonly property int gap: 14
    readonly property int outputWidth: hudState.output ? hudState.output.geometry.width : 0
    readonly property int outputHeight: hudState.output ? hudState.output.geometry.height : 0
    readonly property real fitZoom: Math.max(0.35, Math.min(hudState.zoom,
        (outputWidth - 2 * gap) / [218, 286, 300][hudState.detail],
        (outputHeight - 2 * gap) / [174, 260, 400][hudState.detail]))

    function room(length, cardLength) { return Math.max(0, length - 2 * gap - cardLength) }
    function position(length, cardLength, fraction) { return Math.round(gap + room(length, cardLength) * fraction) }

    property Telemetry source: Telemetry { id: stats; detail: hudState.detail }
    property ThemePalette colors: ThemePalette { id: paletteColors; theme: hudState.theme }

    property Window passiveWindow: Window {
        id: passive
        title: "NeonDial"
        width: passiveCard.implicitWidth
        height: passiveCard.implicitHeight
        visible: hudState.output !== null && !hudState.editing
        color: "transparent"
        flags: Qt.FramelessWindowHint | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus

        LayerShell.Window.scope: "desktop-hud"
        LayerShell.Window.screen: hudState.output
        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft
        LayerShell.Window.margins: hudState.margins(scene.position(scene.outputWidth, width, hudState.xFraction),
                                                    scene.position(scene.outputHeight, height, hudState.yFraction))
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
        LayerShell.Window.activateOnShow: false

        HudCard {
            id: passiveCard
            anchors.fill: parent
            telemetry: stats
            frames: hudState.frames
            themeColors: paletteColors
            detail: hudState.detail
            gtt: hudState.gtt
            zoom: scene.fitZoom
            opacity: hudState.alpha
        }
    }

    // A full-output coordinate space is only needed while editing. Its input
    // region is the card, not the display, so it cannot intercept other clicks.
    property Window editorWindow: Window {
        id: editor
        title: "NeonDial Edit Mode"
        width: scene.outputWidth
        height: scene.outputHeight
        visible: hudState.output !== null && hudState.editing
        color: "transparent"
        property bool maskReady: false
        property string feedback: ""
        flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus |
               (maskReady && hudState.editing ? 0 : Qt.WindowTransparentForInput)

        LayerShell.Window.scope: "desktop-hud-editor"
        LayerShell.Window.screen: hudState.output
        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom |
                                   LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
        LayerShell.Window.activateOnShow: false

        function syncMask() {
            if (!visible) return
            hudState.input_rect(editor, editCard.x, editCard.y, editCard.width, editCard.height)
            maskReady = true
        }
        function deferMask() { Qt.callLater(syncMask) }
        function showFeedback(text) {
            feedback = text
            feedbackTimer.restart()
        }
        onVisibleChanged: {
            if (visible) deferMask()
            else {
                maskReady = false
                feedback = ""
                feedbackTimer.stop()
            }
        }
        Timer { id: feedbackTimer; interval: 1300; onTriggered: editor.feedback = "" }

        HudCard {
            id: editCard
            x: scene.position(editor.width, width, hudState.xFraction)
            y: scene.position(editor.height, height, hudState.yFraction)
            width: implicitWidth
            height: implicitHeight
            telemetry: stats
            frames: hudState.frames
            themeColors: paletteColors
            detail: hudState.detail
            gtt: hudState.gtt
            zoom: scene.fitZoom
            opacity: hudState.alpha
            editing: true
            editHint: editor.feedback || "EDIT MODE"
            onXChanged: editor.deferMask()
            onYChanged: editor.deferMask()
            onWidthChanged: editor.deferMask()
            onHeightChanged: editor.deferMask()
        }

        Rectangle {
            anchors.fill: editCard
            color: "transparent"
            radius: editCard.radius
            border.color: paletteColors.cpu
            border.width: 2
        }

        MouseArea {
            id: gesture
            anchors.fill: editCard
            enabled: editor.maskReady && hudState.editing
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            preventStealing: true
            cursorShape: pressButton === Qt.LeftButton ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            property int pressButton: Qt.NoButton
            property point pressAt: Qt.point(0, 0)
            property point startAt: Qt.point(0, 0)
            property bool dragged: false
            property bool opacityZone: false
            property real wheelRemainder: 0

            function pointOnOutput(event) {
                return mapToItem(editor.contentItem, event.x, event.y)
            }
            onEnabledChanged: if (!enabled) { pressButton = Qt.NoButton; dragged = false; wheelRemainder = 0 }
            onPressed: event => {
                if (pressButton !== Qt.NoButton) return
                pressButton = event.button
                pressAt = pointOnOutput(event)
                startAt = Qt.point(editCard.x, editCard.y)
                dragged = false
            }
            onPositionChanged: event => {
                if (!pressed || pressButton === Qt.NoButton) return
                const point = pointOnOutput(event)
                const dx = point.x - pressAt.x
                const dy = point.y - pressAt.y
                if (!dragged && Math.hypot(dx, dy) < 7) return
                dragged = true
                if (pressButton !== Qt.LeftButton) return
                const w = scene.room(editor.width, editCard.width)
                const h = scene.room(editor.height, editCard.height)
                hudState.move_to(w > 0 ? (startAt.x + dx - scene.gap) / w : 0,
                                 h > 0 ? (startAt.y + dy - scene.gap) / h : 0)
            }
            onReleased: event => {
                if (!enabled || event.button !== pressButton) return
                const inside = event.x >= 0 && event.y >= 0 && event.x < width && event.y < height
                if (dragged) {
                    if (pressButton === Qt.LeftButton) hudState.save_position()
                } else if (inside && pressButton === Qt.RightButton) {
                    hudState.cycle_theme()
                    editor.showFeedback("THEME: " + paletteColors.name.toUpperCase())
                } else if (inside) {
                    hudState.cycle_detail()
                }
                pressButton = Qt.NoButton
                dragged = false
            }
            onCanceled: {
                if (dragged && pressButton === Qt.LeftButton) hudState.save_position()
                pressButton = Qt.NoButton
                dragged = false
            }
            onWheel: event => {
                event.accepted = true
                if (pressed) return
                const overTitle = event.y < editCard.headerHeight
                if (overTitle !== opacityZone) wheelRemainder = 0
                opacityZone = overTitle
                // Qt Wayland transposes wheel axes while Alt is held. Accept
                // the dominant axis, including high-resolution touchpad deltas.
                const a = event.angleDelta
                const p = event.pixelDelta
                const angle = Math.abs(a.y) >= Math.abs(a.x) ? a.y : a.x
                const pixel = Math.abs(p.y) >= Math.abs(p.x) ? p.y : p.x
                wheelRemainder += angle || pixel * 8
                const steps = Math.trunc(wheelRemainder / 120)
                if (steps === 0) return
                wheelRemainder -= steps * 120
                hudState.adjust(steps, overTitle)
                editor.showFeedback((overTitle ? "OPACITY " : "SIZE ") +
                    Math.round(100 * (overTitle ? hudState.alpha : hudState.zoom)) + "%")
            }
        }
    }
}
