import QtQuick
import QtQuick.Controls

// Progress bar: shows the position, and can be dragged by touch or mouse.
Item {
    id: root
    property double positionMs: 0
    property double durationMs: 0
    property bool highlighted: false
    readonly property alias dragging: area.pressed
    readonly property real progress: durationMs > 0 ? Math.max(0, Math.min(1, positionMs / durationMs)) : 0

    signal dragStarted()
    signal dragged(double positionMs)
    signal dragFinished()

    implicitHeight: 40

    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.highlighted || root.dragging ? 14 : 8
        radius: height / 2
        color: "#55ced9e5"
        Behavior on height { NumberAnimation { duration: 120 } }

        Rectangle {
            width: Math.max(parent.height, parent.width * root.progress)
            height: parent.height
            radius: parent.radius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "#2f6df2" }
                GradientStop { position: 1; color: "#4aa6ff" }
            }
        }
    }

    Rectangle {
        width: root.highlighted || root.dragging ? 30 : 20
        height: width
        radius: width / 2
        color: "#ffffff"
        border.width: 3
        border.color: "#4aa6ff"
        x: root.progress * track.width - width / 2
        anchors.verticalCenter: parent.verticalCenter
        Behavior on width { NumberAnimation { duration: 120 } }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -12
        enabled: root.durationMs > 0
        preventStealing: true

        function report(mouseX) {
            const x = Math.max(0, Math.min(root.width, mouseX - 12))
            root.dragged(x / root.width * root.durationMs)
        }

        onPressed: mouse => { root.dragStarted(); report(mouse.x) }
        onPositionChanged: mouse => { if (pressed) report(mouse.x) }
        onReleased: root.dragFinished()
        onCanceled: root.dragFinished()
    }
}
