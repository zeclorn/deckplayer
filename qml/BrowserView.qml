import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DeckPlayer

FocusScope {
    id: root
    focus: true
    property double lastSingleStepMoveMs: 0
    property double lastAcceptMs: 0
    property double lastCancelMs: 0

    function activateCurrentEntry() {
        const now = Date.now()
        if (now - lastAcceptMs < 350) {
            return
        }
        lastAcceptMs = now

        if (!browserList.currentItem) {
            return
        }

        AppState.openEntry(
            browserList.currentItem.path,
            browserList.currentItem.isDirectory,
            browserList.currentItem.isPlayable
        )
    }

    readonly property bool fileMenuActive: FileOps.menuPath !== "" || FileOps.busy

    // X or Menu: opens the file menu, or stops a move that waits for a folder
    function menuAction() {
        if (FileOps.pendingPath !== "") {
            FileOps.pendingPath = ""
            return
        }
        const item = browserList.currentItem
        if (item && !item.isDirectory) {
            const path = item.path
            Qt.callLater(() => { FileOps.menuPath = path })
        }
    }

    function goBackFromBrowser() {
        const now = Date.now()
        if (now - lastCancelMs < 350) {
            return
        }
        lastCancelMs = now
        AppState.goBack()
    }

    function ensureListFocus() {
        browserList.forceActiveFocus()
        if (browserList.count > 0 && browserList.currentIndex < 0) {
            browserList.currentIndex = 0
            browserList.positionViewAtBeginning()
        }
    }

    // Back from a viewer: select the file that was open last
    function returnTo(path) {
        lastAcceptMs = Date.now()
        lastCancelMs = Date.now()
        const row = AppState.browserModel.indexOfPath(path)
        if (row >= 0) {
            browserList.currentIndex = row
            browserList.positionViewAtIndex(row, ListView.Contain)
        }
        ensureListFocus()
    }

    function moveSelection(delta) {
        if (browserList.count <= 0) {
            return
        }

        if (Math.abs(delta) === 1) {
            const now = Date.now()
            if (now - lastSingleStepMoveMs < 140) {
                return
            }
            lastSingleStepMoveMs = now
        }

        const nextIndex = Math.max(0, Math.min(browserList.count - 1, browserList.currentIndex + delta))
        browserList.currentIndex = nextIndex
        browserList.positionViewAtIndex(nextIndex, ListView.Contain)
    }

    Component.onCompleted: if (!AppState.playerVisible) ensureListFocus()
    onVisibleChanged: if (visible && !AppState.playerVisible) ensureListFocus()

    Connections {
        target: AppState

        function onPlayerVisibleChanged() {
            if (!AppState.playerVisible) {
                root.returnTo(AppState.currentMediaPath)
            }
        }

        function onPhotoVisibleChanged() {
            if (!AppState.photoVisible) {
                root.returnTo(AppState.currentPhotoPath)
            }
        }
    }

    Connections {
        target: ControllerInput
        enabled: root.visible && !AppState.playerVisible && !AppState.photoVisible && !root.fileMenuActive

        function onActionPressed(action) {
            if (action === "up") {
                root.moveSelection(-1)
            } else if (action === "down") {
                root.moveSelection(1)
            } else if (action === "accept") {
                root.activateCurrentEntry()
            } else if (action === "cancel") {
                root.goBackFromBrowser()
            } else if (action === "leftShoulder") {
                root.moveSelection(-8)
            } else if (action === "rightShoulder") {
                root.moveSelection(8)
            } else if (action === "x" || action === "playPause") {
                root.menuAction()
            } else if (action === "y") {
                FileOps.movePendingTo(AppState.browserModel.currentPath)
            } else if (action === "quit") {
                Qt.quit()
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#162433" }
            GradientStop { position: 1.0; color: "#0b1016" }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 32
        spacing: 20

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            Label {
                text: "Browse"
                color: "#f4f7fb"
                font.pixelSize: 34
                font.weight: Font.DemiBold
            }

            Item {
                Layout.fillWidth: true
            }

            CheckBox {
                text: "Show hidden"
                palette.windowText: "#ced9e5"
                checked: AppState.showHidden
                onToggled: AppState.showHidden = checked
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 60
            radius: 16
            color: "#182635"
            border.width: 1
            border.color: "#31465b"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20

                Label {
                    text: AppState.browserModel.currentPath
                    color: "#ced9e5"
                    elide: Text.ElideMiddle
                    Layout.fillWidth: true
                    font.pixelSize: 22
                }

                Button {
                    text: "Up"
                    enabled: AppState.browserModel.canGoUp()
                    focusPolicy: Qt.NoFocus
                    onClicked: AppState.navigateUp()
                }
            }
        }

        Connections {
            target: FileOps
            function onMenuPathChanged() { if (root.visible && !root.fileMenuActive) root.ensureListFocus() }
            function onBusyChanged() { if (root.visible && !root.fileMenuActive) root.ensureListFocus() }
        }

        Connections {
            target: AppState.browserModel
            property int row: 0

            // Stay at the same place in the list when a file was moved or deleted
            function onAboutToRefresh() { row = browserList.currentIndex }
            function onRefreshed() {
                browserList.currentIndex = Math.min(Math.max(row, 0), browserList.count - 1)
                if (browserList.currentIndex >= 0) {
                    browserList.positionViewAtIndex(browserList.currentIndex, ListView.Contain)
                }
            }

            function onCurrentPathChanged() {
                browserList.currentIndex = browserList.count > 0 ? 0 : -1
                browserList.positionViewAtBeginning()
                root.ensureListFocus()
            }
        }

        ListView {
            id: browserList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: AppState.browserModel
            focus: true
            currentIndex: -1
            keyNavigationWraps: false
            boundsBehavior: Flickable.StopAtBounds
            spacing: 10

            onCountChanged: {
                if (count > 0 && currentIndex < 0) {
                    currentIndex = 0
                } else if (count === 0) {
                    currentIndex = -1
                }
            }

            Keys.onUpPressed: event => {
                if (AppState.playerVisible) {
                    return
                }
                root.moveSelection(-1)
                event.accepted = true
            }

            Keys.onDownPressed: event => {
                if (AppState.playerVisible) {
                    return
                }
                root.moveSelection(1)
                event.accepted = true
            }

            Keys.onPressed: event => {
                if (AppState.playerVisible) {
                    return
                }

                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                        || event.key === Qt.Key_Space || event.key === Qt.Key_D) {
                    root.activateCurrentEntry()
                    event.accepted = true
                } else if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Escape
                        || event.key === Qt.Key_A) {
                    root.goBackFromBrowser()
                    event.accepted = true
                } else if (event.key === Qt.Key_M || event.key === Qt.Key_Delete) {
                    root.menuAction()
                    event.accepted = true
                } else if (event.key === Qt.Key_V) {
                    FileOps.movePendingTo(AppState.browserModel.currentPath)
                    event.accepted = true
                } else if (event.key === Qt.Key_PageDown) {
                    root.moveSelection(10)
                    event.accepted = true
                } else if (event.key === Qt.Key_PageUp) {
                    root.moveSelection(-10)
                    event.accepted = true
                } else if (event.key === Qt.Key_Q) {
                    root.moveSelection(-8)
                    event.accepted = true
                } else if (event.key === Qt.Key_E) {
                    root.moveSelection(8)
                    event.accepted = true
                } else if (event.key === Qt.Key_W) {
                    root.moveSelection(-1)
                    event.accepted = true
                } else if (event.key === Qt.Key_S) {
                    root.moveSelection(1)
                    event.accepted = true
                } else if (event.key === Qt.Key_Home && count > 0) {
                    currentIndex = 0
                    positionViewAtBeginning()
                    event.accepted = true
                } else if (event.key === Qt.Key_End && count > 0) {
                    currentIndex = count - 1
                    positionViewAtEnd()
                    event.accepted = true
                }
            }

            delegate: Rectangle {
                required property string name
                required property string path
                required property bool isDirectory
                required property bool isPlayable
                required property string kind
                required property int index

                width: browserList.width
                height: 72
                radius: 18
                color: ListView.isCurrentItem ? "#3f8cff" : "#162433"
                border.width: 1
                border.color: ListView.isCurrentItem ? "#90bbff" : "#243443"

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 22
                    anchors.rightMargin: 22
                    spacing: 18

                    Image {
                        visible: kind === "photo" || kind === "raw"
                        Layout.preferredWidth: 84
                        Layout.preferredHeight: 60
                        source: visible ? "image://photo/" + encodeURIComponent(path) : ""
                        sourceSize: Qt.size(168, 168)
                        fillMode: Image.PreserveAspectCrop
                        clip: true
                        asynchronous: true
                    }

                    Label {
                        visible: kind !== "photo" && kind !== "raw"
                        text: isDirectory ? "\u25b8" : "\u25ba"
                        color: ListView.isCurrentItem ? "#0b1016" : "#88c6ff"
                        font.pixelSize: 22
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Label {
                            text: name
                            color: ListView.isCurrentItem ? "#08111b" : "#f1f5fa"
                            font.pixelSize: 24
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Label {
                            text: isDirectory ? "Folder" : kind === "raw" ? "Raw photo" : kind === "photo" ? "Photo" : "Video"
                            color: ListView.isCurrentItem ? "#16304d" : "#93a7bb"
                            font.pixelSize: 16
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onPressed: {
                        browserList.currentIndex = index
                        browserList.forceActiveFocus()
                    }
                    onPressAndHold: {
                        if (!isDirectory && FileOps.pendingPath === "") {
                            FileOps.menuPath = path
                        }
                    }
                    onClicked: {
                        browserList.currentIndex = index
                        browserList.forceActiveFocus()
                        AppState.openEntry(path, isDirectory, isPlayable)
                    }
                }
            }

            ScrollBar.vertical: ScrollBar {}
        }

        Rectangle {
            Layout.fillWidth: true
            visible: FileOps.pendingPath !== ""
            implicitHeight: 72
            radius: 16
            color: "#1d3a5f"
            border.width: 1
            border.color: "#3f8cff"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 16

                Label {
                    Layout.fillWidth: true
                    text: "Moving " + FileOps.fileName(FileOps.pendingPath) + ". Open the target folder, then press Y."
                    color: "#f4f7fb"
                    font.pixelSize: 22
                    elide: Text.ElideMiddle
                }

                Button {
                    text: "Move here (Y)"
                    focusPolicy: Qt.NoFocus
                    onClicked: FileOps.movePendingTo(AppState.browserModel.currentPath)
                }

                Button {
                    text: "Cancel (X)"
                    focusPolicy: Qt.NoFocus
                    onClicked: FileOps.pendingPath = ""
                }
            }
        }

        Label {
            text: "Controls: D-pad/stick/arrows or W/S move, A/Enter/D opens, B/Escape/A goes back, X or M moves/deletes, LB/RB or Q/E jump, Select exits"
            color: "#93a7bb"
            font.pixelSize: 18
        }
    }
}
