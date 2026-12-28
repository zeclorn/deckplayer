import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import DeckPlayer

FocusScope {
    id: root
    focus: true
    property double lastPrimaryActionMs: 0
    property double openedAtMs: 0
    property double trackActionAtMs: 0
    property double confirmingExitAtMs: 0
    property string osdText: ""
    property bool osdVisible: false
    property bool controlsVisible: true
    property bool confirmingExit: false

    // While scrubbing, the bar shows the target and mpv follows it
    property bool scrubbing: false
    property int keyRepeats: 0
    property double scrubMs: 0
    property double lastScrubSeekMs: 0
    readonly property double shownMs: scrubbing || settleTimer.running ? scrubMs : player.positionMs
    readonly property bool stickScrub: AppState.playerVisible && player.loaded && ControllerInput.rightX !== 0

    Connections {
        target: AppState

        function onCurrentMediaChanged() {
            root.openedAtMs = Date.now()
            root.lastPrimaryActionMs = root.openedAtMs
            root.confirmingExit = false
            root.forceActiveFocus()
        }

        function onPlayerVisibleChanged() {
            if (AppState.playerVisible && root.visible) {
                root.openedAtMs = Date.now()
                root.lastPrimaryActionMs = root.openedAtMs
                root.confirmingExit = false
                root.forceActiveFocus()
                root.showControls()
            }
        }
    }

    function isInLaunchGuardWindow() {
        return Date.now() - openedAtMs < 300
    }

    function shouldAcceptPrimaryAction() {
        if (isInLaunchGuardWindow()) {
            return false
        }

        const now = Date.now()
        if (now - trackActionAtMs < 450) {
            return false
        }
        if (now - lastPrimaryActionMs < 350) {
            return false
        }
        lastPrimaryActionMs = now
        return true
    }

    function showOsd(text) {
        showControls()
        osdText = text
        osdVisible = true
        osdTimer.restart()
    }

    function togglePauseWithOsd() {
        showControls()
        player.togglePause()
    }

    // Never jumps past the end, because that would close the video
    function seekWithOsd(seconds, fast) {
        if (player.durationMs > 0) {
            scrubMs = Math.max(0, Math.min(player.durationMs - 1500, shownMs + seconds * 1000))
            settleTimer.restart()
            player.seekTo(scrubMs, !fast)
        } else {
            player.seekBy(seconds)
        }
        const size = Math.abs(seconds)
        showOsd((seconds < 0 ? "-" : "+") + (size >= 60 ? size / 60 + " min" : size + " s"))
    }

    // Holding a direction speeds up: 10 s, then 30 s, then 1 min per step
    function seekHeld(direction, repeats) {
        seekWithOsd(direction * (repeats < 4 ? 10 : repeats < 10 ? 30 : 60), repeats > 0)
    }

    function beginScrub() {
        if (!scrubbing) {
            scrubMs = player.positionMs
            scrubbing = true
        }
        showControls()
    }

    function scrubTo(positionMs) {
        scrubMs = Math.max(0, Math.min(player.durationMs - 500, positionMs))
        showControls()
        if (Date.now() - lastScrubSeekMs > 150) {
            lastScrubSeekMs = Date.now()
            player.seekTo(scrubMs, false)
        }
    }

    function endScrub() {
        if (scrubbing) {
            player.seekTo(scrubMs, true)
            settleTimer.restart()
            scrubbing = false
            showControls()
        }
    }

    onStickScrubChanged: stickScrub ? beginScrub() : endScrub()

    // Right stick: full deflection crosses the video in about 15 seconds
    FrameAnimation {
        running: root.stickScrub
        onTriggered: {
            const x = ControllerInput.rightX
            const speed = Math.max(20000, player.durationMs / 15)
            root.scrubTo(root.scrubMs + x * Math.abs(x) * speed * Math.min(frameTime, 0.1))
        }
    }

    Timer {
        id: settleTimer
        interval: 350
    }

    function openAdjacent(delta) {
        savePosition()
        if (!AppState.openAdjacent(delta)) {
            showOsd(delta > 0 ? "Last video in this folder" : "First video in this folder")
        }
    }

    function volumeUpWithOsd() {
        player.volumeUp()
        showOsd("Volume: " + player.volume + "%")
    }

    function volumeDownWithOsd() {
        player.volumeDown()
        showOsd("Volume: " + player.volume + "%")
    }

    function cycleSubtitlesWithOsd() {
        showControls()
        trackActionAtMs = Date.now()
        player.cycleSubtitles()
        trackFeedbackFallbackTimer.feedbackText = "Subtitles"
        trackFeedbackFallbackTimer.restart()
    }

    function cycleAudioWithOsd() {
        showControls()
        trackActionAtMs = Date.now()
        player.cycleAudioTracks()
        trackFeedbackFallbackTimer.feedbackText = "Audio"
        trackFeedbackFallbackTimer.restart()
    }

    function showControls() {
        controlsVisible = true
        controlsFadeTimer.restart()
    }

    function savePosition() {
        if (player.loaded && player.positionMs > 5000 && player.durationMs > 0) {
            const nearEnd = player.positionMs >= player.durationMs * 0.95
            if (nearEnd) {
                AppState.clearPlaybackPosition(AppState.currentMediaPath)
            } else {
                AppState.savePlaybackPosition(AppState.currentMediaPath, player.positionMs)
            }
        }
    }

    function savePositionAndClose() {
        savePosition()
        confirmingExit = false
        exitConfirmTimer.stop()
        AppState.closePlayer()
        player.stop()
    }

    function requestClose(force) {
        if (!force && Date.now() - trackActionAtMs < 450) {
            return
        }

        if (!force && player.loaded && !confirmingExit) {
            confirmingExit = true
            confirmingExitAtMs = Date.now()
            exitConfirmTimer.restart()
            showControls()
            return
        }

        savePositionAndClose()
    }

    Rectangle {
        anchors.fill: parent
        color: "#05080b"
    }

    Timer {
        id: osdTimer
        interval: 1400
        onTriggered: root.osdVisible = false
    }

    Timer {
        id: controlsFadeTimer
        interval: 2400
        onTriggered: root.controlsVisible = player.paused || root.scrubbing
    }

    Timer {
        id: exitConfirmTimer
        interval: 5000
        onTriggered: root.confirmingExit = false
    }

    Timer {
        id: trackFeedbackFallbackTimer
        property string feedbackText: ""
        interval: 160
        onTriggered: root.showOsd(feedbackText)
    }

    Connections {
        target: ControllerInput
        enabled: root.visible && AppState.playerVisible

        function onActionPressed(action) {
            root.showControls()

            if (root.confirmingExit) {
                if (action === "accept" || action === "playPause") {
                    root.savePositionAndClose()
                } else if (action === "cancel" && Date.now() - root.confirmingExitAtMs >= 400) {
                    root.confirmingExit = false
                    exitConfirmTimer.stop()
                }
                return
            }

            if (action === "cancel") {
                root.requestClose()
            } else if (action === "accept" || action === "playPause") {
                if (root.shouldAcceptPrimaryAction()) {
                    root.togglePauseWithOsd()
                }
            } else if (action === "left") {
                root.seekHeld(-1, ControllerInput.repeatCount)
            } else if (action === "right") {
                root.seekHeld(1, ControllerInput.repeatCount)
            } else if (action === "leftShoulder") {
                root.seekWithOsd(-60)
            } else if (action === "rightShoulder") {
                root.seekWithOsd(60)
            } else if (action === "leftTrigger" || action === "rightTrigger") {
                if (ControllerInput.repeatCount === 0) {
                    root.openAdjacent(action === "leftTrigger" ? -1 : 1)
                }
            } else if (action === "up") {
                root.volumeUpWithOsd()
            } else if (action === "down") {
                root.volumeDownWithOsd()
            } else if (action === "x") {
                root.cycleSubtitlesWithOsd()
            } else if (action === "y") {
                root.cycleAudioWithOsd()
            } else if (action === "quit") {
                root.savePositionAndClose()
                Qt.quit()
            }
        }
    }

    Keys.onPressed: event => {
        if (!AppState.playerVisible) {
            return
        }

        root.showControls()

        if (event.key === Qt.Key_Escape || event.key === Qt.Key_Backspace) {
            if (root.confirmingExit) {
                root.confirmingExit = false
                exitConfirmTimer.stop()
            } else {
                root.requestClose()
            }
            event.accepted = true
        } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return
                || event.key === Qt.Key_Enter || event.key === Qt.Key_P) {
            if (root.confirmingExit) {
                root.savePositionAndClose()
            } else if (root.shouldAcceptPrimaryAction()) {
                root.togglePauseWithOsd()
            }
            event.accepted = true
        } else if (event.key === Qt.Key_Left) {
            root.keyRepeats = event.isAutoRepeat ? root.keyRepeats + 1 : 0
            root.seekHeld(-1, root.keyRepeats / 5)
            event.accepted = true
        } else if (event.key === Qt.Key_Right) {
            root.keyRepeats = event.isAutoRepeat ? root.keyRepeats + 1 : 0
            root.seekHeld(1, root.keyRepeats / 5)
            event.accepted = true
        } else if (event.key === Qt.Key_Q) {
            root.seekWithOsd(-60)
            event.accepted = true
        } else if (event.key === Qt.Key_E) {
            root.seekWithOsd(60)
            event.accepted = true
        } else if (event.key === Qt.Key_PageUp) {
            root.openAdjacent(-1)
            event.accepted = true
        } else if (event.key === Qt.Key_PageDown) {
            root.openAdjacent(1)
            event.accepted = true
        } else if (event.key === Qt.Key_Up) {
            root.volumeUpWithOsd()
            event.accepted = true
        } else if (event.key === Qt.Key_Down) {
            root.volumeDownWithOsd()
            event.accepted = true
        } else if (event.key === Qt.Key_X) {
            root.cycleSubtitlesWithOsd()
            event.accepted = true
        } else if (event.key === Qt.Key_Y) {
            root.cycleAudioWithOsd()
            event.accepted = true
        }
    }

    HoverHandler {
        onHoveredChanged: if (hovered) root.showControls()
    }

    TapHandler {
        onTapped: root.showControls()
    }

    MpvVideoItem {
        id: player
        anchors.fill: parent
        mediaPath: AppState.currentMediaPath
        startPositionMs: AppState.playbackStartPositionMs
        requestId: AppState.playbackRequestId

        onPlaybackFinished: {
            AppState.clearPlaybackPosition(AppState.currentMediaPath)
            AppState.closePlayer()
        }

        onPlaybackStopped: {
            if (AppState.playerVisible) {
                AppState.closePlayer()
            }
        }

        onLoadedChanged: {
            if (loaded && AppState.playbackStartPositionMs > 0) {
                root.showOsd("Resuming from " + AppState.formatDuration(AppState.playbackStartPositionMs))
            }
        }

        onPausedChanged: {
            if (AppState.playerVisible && !root.isInLaunchGuardWindow()) {
                root.showOsd(paused ? "Paused" : "Playing")
            }
        }

        onSubtitleTrackLabelChanged: {
            if (AppState.playerVisible && loaded) {
                trackFeedbackFallbackTimer.stop()
                root.showOsd(subtitleTrackLabel)
            }
        }

        onAudioTrackLabelChanged: {
            if (AppState.playerVisible && loaded) {
                trackFeedbackFallbackTimer.stop()
                root.showOsd(audioTrackLabel)
            }
        }
    }

    Item {
        id: overlayChrome
        anchors.fill: parent
        opacity: root.controlsVisible ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation { duration: 220 }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 100
            color: "#cc05080b"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 40
                anchors.rightMargin: 40
                spacing: 18

                Label {
                    text: AppState.currentMediaTitle
                    color: "#f4f7fb"
                    font.pixelSize: 30
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                Button {
                    text: "Back"
                    onClicked: {
                        root.showControls()
                        root.requestClose()
                    }
                }
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 168
            color: "#cc05080b"

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 40
                anchors.rightMargin: 40
                anchors.topMargin: 14
                anchors.bottomMargin: 14
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 22

                    Label {
                        text: AppState.formatDuration(root.shownMs)
                        color: "#f4f7fb"
                        font.pixelSize: 24
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignRight
                        Layout.minimumWidth: 90
                    }

                    SeekBar {
                        Layout.fillWidth: true
                        positionMs: root.shownMs
                        durationMs: player.durationMs
                        highlighted: root.scrubbing
                        onDragStarted: root.beginScrub()
                        onDragged: positionMs => root.scrubTo(positionMs)
                        onDragFinished: root.endScrub()
                    }

                    Label {
                        text: AppState.formatDuration(player.durationMs)
                        color: "#ced9e5"
                        font.pixelSize: 24
                        Layout.minimumWidth: 90
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    Button {
                        focusPolicy: Qt.NoFocus
                        text: player.paused ? "Play" : "Pause"
                        onClicked: root.togglePauseWithOsd()
                    }

                    Button {
                        focusPolicy: Qt.NoFocus
                        text: "-10s"
                        onClicked: root.seekWithOsd(-10)
                    }

                    Button {
                        focusPolicy: Qt.NoFocus
                        text: "+10s"
                        onClicked: root.seekWithOsd(10)
                    }

                    Button {
                        focusPolicy: Qt.NoFocus
                        text: "Vol -"
                        onClicked: root.volumeDownWithOsd()
                    }

                    Button {
                        focusPolicy: Qt.NoFocus
                        text: "Vol +"
                        onClicked: root.volumeUpWithOsd()
                    }

                    Button {
                        focusPolicy: Qt.NoFocus
                        text: "Subtitles"
                        onClicked: root.cycleSubtitlesWithOsd()
                    }

                    Button {
                        focusPolicy: Qt.NoFocus
                        text: "Audio"
                        onClicked: root.cycleAudioWithOsd()
                    }

                    Item {
                        Layout.fillWidth: true
                    }

                    Label {
                        text: "◀ ▶ 10 s (hold = faster)     Right stick Scrub     LB/RB 1 min     LT/RT Previous/next"
                        color: "#93a7bb"
                        font.pixelSize: 17
                    }
                }
            }
        }
    }

    // Exit confirmation overlay
    Rectangle {
        anchors.centerIn: parent
        width: 540
        height: 180
        radius: 24
        color: "#e8101720"
        border.width: 2
        border.color: "#6fa8d0"
        visible: root.confirmingExit

        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: 22
            color: "#b0000000"
        }

        Column {
            anchors.centerIn: parent
            spacing: 20

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Exit playback?"
                color: "#ffffff"
                font.pixelSize: 40
                font.weight: Font.Bold
                style: Text.Outline
                styleColor: "#000000"
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "A  Confirm          B  Cancel"
                color: "#d0e8ff"
                font.pixelSize: 24
                font.weight: Font.Medium
                style: Text.Outline
                styleColor: "#000000"
            }
        }
    }

    // OSD message bubble
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 190
        width: Math.min(parent.width - 80, Math.max(260, osdLabel.implicitWidth + 44))
        height: 58
        radius: 16
        color: "#dd05080b"
        border.width: 1
        border.color: "#385168"
        opacity: root.osdVisible ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation { duration: 140 }
        }

        Label {
            id: osdLabel
            anchors.centerIn: parent
            width: parent.width - 28
            text: root.osdText
            color: "#f4f7fb"
            font.pixelSize: 24
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }
    }
}
