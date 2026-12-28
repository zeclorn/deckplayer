import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DeckPlayer

FocusScope {
    id: root
    focus: true

    property real zoom: 1
    property real panX: 0
    property real panY: 0
    property int turns: 0
    property bool infoVisible: true
    property double openedAtMs: 0
    readonly property real maxZoom: 8
    readonly property bool active: AppState.photoVisible
    readonly property string source: active && AppState.currentPhotoPath.length > 0
        ? "image://photo/" + encodeURIComponent(AppState.currentPhotoPath) : ""

    function showInfo() {
        infoVisible = true
        infoTimer.restart()
    }

    function resetView() {
        zoom = 1
        panX = 0
        panY = 0
        turns = 0
    }

    function clampPan() {
        const w = turns % 2 ? base.paintedHeight : base.paintedWidth
        const h = turns % 2 ? base.paintedWidth : base.paintedHeight
        const mx = Math.max(0, (w * zoom - width) / 2)
        const my = Math.max(0, (h * zoom - height) / 2)
        panX = Math.max(-mx, Math.min(mx, panX))
        panY = Math.max(-my, Math.min(my, panY))
    }

    function setZoom(value) {
        const next = Math.max(1, Math.min(maxZoom, value))
        panX *= next / zoom
        panY *= next / zoom
        zoom = next
        clampPan()
        showInfo()
    }

    function panBy(dx, dy) {
        panX += dx
        panY += dy
        clampPan()
    }

    function step(delta) {
        AppState.openAdjacent(delta)
        showInfo()
    }

    // One table for controller actions and keys
    function handleAction(action) {
        if (Date.now() - openedAtMs < 250) {
            return
        }
        const zoomed = zoom > 1.01
        const stepX = width * 0.15
        const stepY = height * 0.15
        switch (action) {
        case "cancel": AppState.closePhoto(); break
        case "accept": setZoom(zoomed ? 1 : 3); break
        case "left": zoomed ? panBy(stepX, 0) : step(-1); break
        case "right": zoomed ? panBy(-stepX, 0) : step(1); break
        case "up": if (zoomed) panBy(0, stepY); break
        case "down": if (zoomed) panBy(0, -stepY); break
        case "leftShoulder": step(-1); break
        case "rightShoulder": step(1); break
        case "leftTrigger": setZoom(zoom / 1.35); break
        case "rightTrigger": setZoom(zoom * 1.35); break
        case "x": turns = (turns + 1) % 4; clampPan(); showInfo(); break
        case "y": infoVisible ? infoVisible = false : showInfo(); break
        case "playPause": Qt.callLater(() => { FileOps.menuPath = AppState.currentPhotoPath }); break
        case "quit": Qt.quit(); break
        }
    }

    onActiveChanged: if (active) {
        openedAtMs = Date.now()
        forceActiveFocus()
        showInfo()
    }

    Connections {
        target: FileOps
        function onMenuPathChanged() { if (root.active && FileOps.menuPath === "") root.forceActiveFocus() }
    }

    Connections {
        target: AppState
        function onCurrentPhotoChanged() { root.resetView() }
    }

    Connections {
        target: ControllerInput
        enabled: root.active && FileOps.menuPath === ""
        function onActionPressed(action) { root.handleAction(action) }
    }

    Keys.onPressed: event => {
        const keys = {
            [Qt.Key_Escape]: "cancel", [Qt.Key_Backspace]: "cancel",
            [Qt.Key_Return]: "accept", [Qt.Key_Enter]: "accept", [Qt.Key_Space]: "accept",
            [Qt.Key_Left]: "left", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down",
            [Qt.Key_Q]: "leftShoulder", [Qt.Key_E]: "rightShoulder",
            [Qt.Key_Minus]: "leftTrigger", [Qt.Key_Plus]: "rightTrigger", [Qt.Key_Equal]: "rightTrigger",
            [Qt.Key_X]: "x", [Qt.Key_Y]: "y",
            [Qt.Key_M]: "playPause", [Qt.Key_Delete]: "playPause"
        }
        if (keys[event.key]) {
            root.handleAction(keys[event.key])
            event.accepted = true
        }
    }

    // Smooth panning with the right stick
    FrameAnimation {
        running: root.active && root.zoom > 1.01
            && (ControllerInput.rightX !== 0 || ControllerInput.rightY !== 0)
        onTriggered: root.panBy(-ControllerInput.rightX * 1500 * frameTime,
                                -ControllerInput.rightY * 1500 * frameTime)
    }

    Timer {
        id: infoTimer
        interval: 3000
        onTriggered: root.infoVisible = false
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    Item {
        id: canvas
        anchors.centerIn: parent
        width: root.turns % 2 ? root.height : root.width
        height: root.turns % 2 ? root.width : root.height
        rotation: root.turns * 90
        scale: root.zoom
        transform: Translate { x: root.panX; y: root.panY }

        Image {
            id: base
            anchors.fill: parent
            source: root.source
            sourceSize: Qt.size(1920, 1920)
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            retainWhileLoading: true
            cache: false
            mipmap: true
        }

        // Full resolution, only when zoomed in
        Image {
            anchors.fill: parent
            source: root.zoom > 1.01 ? root.source : ""
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
            mipmap: true
            visible: status === Image.Ready
        }
    }

    PinchHandler {
        target: null
        property real startZoom: 1
        onActiveChanged: if (active) startZoom = root.zoom
        onActiveScaleChanged: if (active) root.setZoom(startZoom * activeScale)
    }

    DragHandler {
        id: drag
        target: null
        property point last
        onActiveChanged: {
            if (active) {
                last = Qt.point(0, 0)
            } else if (root.zoom <= 1.01 && Math.abs(last.x) > 80) {
                root.step(last.x < 0 ? 1 : -1)
            }
        }
        onActiveTranslationChanged: {
            if (!active) {
                return
            }
            if (root.zoom > 1.01) {
                root.panBy(activeTranslation.x - last.x, activeTranslation.y - last.y)
            }
            last = Qt.point(activeTranslation.x, activeTranslation.y)
        }
    }

    TapHandler {
        onSingleTapped: root.showInfo()
        onDoubleTapped: root.setZoom(root.zoom > 1.01 ? 1 : 3)
    }

    BusyIndicator {
        anchors.centerIn: parent
        running: base.status === Image.Loading
    }

    Label {
        anchors.centerIn: parent
        visible: root.active && base.status === Image.Error
        text: "This photo can't be opened"
        color: "#f4f7fb"
        font.pixelSize: 28
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 92
        color: "#cc05080b"
        opacity: root.infoVisible ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 200 } }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 40
            anchors.rightMargin: 40
            spacing: 24

            ColumnLayout {
                spacing: 2
                Layout.fillWidth: true
                Layout.minimumWidth: 260
                Label {
                    text: AppState.currentPhotoTitle
                    color: "#f4f7fb"
                    font.pixelSize: 24
                    font.weight: Font.DemiBold
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                }
                Label {
                    text: AppState.currentPhotoPosition + (root.zoom > 1.01 ? "   ·   " + root.zoom.toFixed(1) + "x" : "")
                    color: "#93a7bb"
                    font.pixelSize: 18
                }
            }

            Label {
                text: "◀ ▶ Photo     A Zoom     LT/RT Zoom level     X Rotate     Menu Move/delete     B Back"
                color: "#93a7bb"
                font.pixelSize: 18
            }

            Button {
                text: "Back"
                focusPolicy: Qt.NoFocus
                onClicked: AppState.closePhoto()
            }
        }
    }
}
