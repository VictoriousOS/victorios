/* The Victorious themes' startup screen: the theme's wallpaper, dimmed, with the VictoriOS
 * flag breathing in the middle and a row of stars lighting up as Plasma starts. */
import QtQuick

Rectangle {
    id: root
    color: "#04050f"
    property int stage

    onStageChanged: {
        if (stage == 2) { intro.running = true }
    }

    Image {
        anchors.fill: parent
        source: "images/background.png"
        fillMode: Image.PreserveAspectCrop
        opacity: 0.55
    }

    Item {
        id: content
        anchors.fill: parent
        opacity: 0
        OpacityAnimator on opacity { id: intro; from: 0; to: 1; duration: 800; easing.type: Easing.InOutQuad; running: false }

        Image {
            id: flag
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -40
            source: "images/flag.svg"
            sourceSize.width: 160
            sourceSize.height: 160
            SequentialAnimation on scale {
                loops: Animation.Infinite
                NumberAnimation { from: 0.94; to: 1.06; duration: 1400; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.06; to: 0.94; duration: 1400; easing.type: Easing.InOutSine }
            }
        }
        Text {
            anchors.top: flag.bottom
            anchors.topMargin: 18
            anchors.horizontalCenter: parent.horizontalCenter
            text: "VictoriOS"
            color: "#e8ecff"
            font.pixelSize: 30
            font.weight: Font.DemiBold
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: parent.height * 0.12
            spacing: 14
            Repeater {
                model: 6
                Rectangle {
                    width: 8; height: 8; radius: 4
                    color: index < root.stage ? "#f5c66b" : "#3a3f6b"
                    Behavior on color { ColorAnimation { duration: 400 } }
                }
            }
        }
    }
}
