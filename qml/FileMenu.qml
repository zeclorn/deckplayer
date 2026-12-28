import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DeckPlayer

// Menu for one file, the "are you sure" step, copy progress and result messages.
FocusScope {
    id: root

    readonly property string path: FileOps.menuPath
    readonly property bool open: path.length > 0
    property string confirming: ""   // "", "trash" or "forever"
    property int currentIndex: 0

    readonly property var choices: confirming === ""
        ? [{ id: "move", text: "Move to another folder" },
           { id: "trash", text: "Move to trash" },
           { id: "forever", text: "Delete permanently" },
           { id: "close", text: "Cancel" }]
        : [{ id: "back", text: "No, keep it" },
           { id: "confirm", text: confirming === "trash" ? "Yes, move to trash" : "Yes, delete permanently" }]

    // Views get the same button press after us, so change state when that is over
    function close() {
        Qt.callLater(() => { FileOps.menuPath = "" })
    }

    function choose(id) {
        const file = path
        switch (id) {
        case "move":
            FileOps.pendingPath = file
            AppState.closePhoto()
            close()
            break
        case "trash":
        case "forever":
            confirming = id
            currentIndex = 0
            break
        case "back":
            confirming = ""
            currentIndex = 0
            break
        case "confirm": {
            const forever = confirming === "forever"
            close()
            Qt.callLater(() => forever ? FileOps.deleteForever(file) : FileOps.moveToTrash(file))
            break
        }
        default:
            close()
        }
    }

    function handleAction(action) {
        if (FileOps.busy) {
            if (action === "cancel") {
                FileOps.cancel()
            }
        } else if (action === "up") {
            currentIndex = Math.max(0, currentIndex - 1)
        } else if (action === "down") {
            currentIndex = Math.min(choices.length - 1, currentIndex + 1)
        } else if (action === "accept") {
            choose(choices[currentIndex].id)
        } else if (action === "cancel") {
            choose(confirming === "" ? "close" : "back")
        }
    }

    onOpenChanged: {
        confirming = ""
        currentIndex = 0
        if (open) {
            forceActiveFocus()
        }
    }

    Connections {
        target: ControllerInput
        enabled: root.open || FileOps.busy
        function onActionPressed(action) { root.handleAction(action) }
    }

    Connections {
        target: FileOps
        function onBusyChanged() { if (FileOps.busy) root.forceActiveFocus() }
        function onMessage(text) {
            toastLabel.text = text
            toast.opacity = 1
            toastTimer.restart()
        }
    }

    Keys.onPressed: event => {
        const keys = {
            [Qt.Key_Up]: "up", [Qt.Key_Down]: "down", [Qt.Key_Return]: "accept", [Qt.Key_Enter]: "accept",
            [Qt.Key_Space]: "accept", [Qt.Key_Escape]: "cancel", [Qt.Key_Backspace]: "cancel"
        }
        if ((root.open || FileOps.busy) && keys[event.key]) {
            root.handleAction(keys[event.key])
            event.accepted = true
        }
    }

    // Dims the view and keeps touches away from it
    Rectangle {
        anchors.fill: parent
        visible: root.open || FileOps.busy
        color: "#b0000000"
        MouseArea {
            anchors.fill: parent
            onClicked: if (root.open) root.close()
        }
    }

    Rectangle {
        anchors.centerIn: parent
        visible: root.open || FileOps.busy
        width: Math.min(parent.width - 80, 720)
        height: content.implicitHeight + 56
        radius: 24
        color: "#101922"
        border.width: 2
        border.color: "#31465b"

        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: content
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 28
            spacing: 12

            Label {
                Layout.fillWidth: true
                text: FileOps.busy ? "Moving " + FileOps.fileName(FileOps.pendingPath)
                    : root.confirming === "trash" ? "Move this file to the trash?"
                    : root.confirming === "forever" ? "Delete this file permanently? You can't undo this."
                    : FileOps.fileName(root.path)
                color: "#f4f7fb"
                font.pixelSize: 28
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Label {
                Layout.fillWidth: true
                visible: root.confirming !== "" && !FileOps.busy
                text: FileOps.fileName(root.path)
                color: "#ced9e5"
                font.pixelSize: 22
                elide: Text.ElideMiddle
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.topMargin: 10
                visible: FileOps.busy
                implicitHeight: 14
                radius: 7
                color: "#55ced9e5"
                Rectangle {
                    width: Math.max(parent.height, parent.width * FileOps.progress)
                    height: parent.height
                    radius: 7
                    color: "#3f8cff"
                }
            }

            Label {
                visible: FileOps.busy
                text: Math.round(FileOps.progress * 100) + "%     B Cancel"
                color: "#93a7bb"
                font.pixelSize: 20
            }

            Repeater {
                model: FileOps.busy ? [] : root.choices

                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    readonly property bool current: root.currentIndex === index
                    readonly property bool dangerous: modelData.id === "forever"
                        || (modelData.id === "confirm" && root.confirming === "forever")

                    Layout.fillWidth: true
                    implicitHeight: 64
                    radius: 16
                    color: current ? (dangerous ? "#d64545" : "#3f8cff") : "#182635"

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 22
                        text: modelData.text
                        color: parent.current ? "#ffffff" : parent.dangerous ? "#ff8a8a" : "#f1f5fa"
                        font.pixelSize: 24
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.choose(modelData.id)
                    }
                }
            }
        }
    }

    Rectangle {
        id: toast
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 40
        width: Math.min(parent.width - 80, toastLabel.implicitWidth + 56)
        height: 60
        radius: 16
        color: "#ee101922"
        border.width: 1
        border.color: "#3f8cff"
        opacity: 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 160 } }

        Label {
            id: toastLabel
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 40)
            color: "#f4f7fb"
            font.pixelSize: 22
            elide: Text.ElideMiddle
        }

        Timer {
            id: toastTimer
            interval: 3500
            onTriggered: toast.opacity = 0
        }
    }
}
