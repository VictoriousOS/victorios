/* VictoriOS installer slideshow: a night sky with a few words about what's coming.
 * Drawn in QML (no images), in the VictoriOS Hub's colors. */
import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation
{
    id: presentation

    Timer {
        interval: 12000
        running: true
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }

    // the sky behind every slide
    Rectangle {
        anchors.fill: parent
        z: -1
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#1b1f4b" }
            GradientStop { position: 0.55; color: "#0a0c24" }
            GradientStop { position: 1.0; color: "#04050f" }
        }
        Repeater {
            model: 90
            Rectangle {
                property real seed: (index * 7919) % 1000 / 1000
                x: ((index * 389) % 997) / 997 * parent.width
                y: ((index * 613) % 991) / 991 * parent.height
                width: seed > 0.9 ? 3 : (seed > 0.6 ? 2 : 1)
                height: width
                radius: width / 2
                color: seed > 0.85 ? "#f5c66b" : "#e8ecff"
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.25; duration: 900 + index * 37 % 1500 }
                    NumberAnimation { to: 1.0; duration: 900 + index * 53 % 1500 }
                }
            }
        }
    }

    component Card: Slide {
        property string title
        property string body
        Column {
            anchors.centerIn: parent
            width: parent.width * 0.7
            spacing: 18
            Text {
                width: parent.width
                text: title
                color: "#f5c66b"
                font.pixelSize: 34
                font.bold: true
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }
            Text {
                width: parent.width
                text: body
                color: "#e8ecff"
                font.pixelSize: 18
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                lineHeight: 1.25
            }
        }
    }

    Card {
        title: "Welcome to VictoriOS"
        body: "A desktop that works the way you're used to from Windows: a real Start menu, taskbar, Control Panel and setup wizards, on a solid Kubuntu 26.04 LTS base."
    }
    Card {
        title: "Games, ready when you are"
        body: "Steam with Proton, Heroic, Lutris, Xbox controller drivers, MangoHud and Gamescope: pick them on the Features page, or any time later in the VictoriOS Hub."
    }
    Card {
        title: "Your Windows programs"
        body: "Wine runs many .exe and .msi files with a double-click. WinBoat shows programs from a real Windows as normal windows. ONLYOFFICE, Teams, OneDrive and Edge are a click away."
    }
    Card {
        title: "Every app store, together"
        body: "Apps from Ubuntu, Flathub and the Snap Store all show up in Discover. Firefox and Thunderbird are real packages, and Waterfox is your browser."
    }
    Card {
        title: "Yours, for free"
        body: "No activation, no ads, no telemetry. VictoriOS is free and open source software."
    }
}
