import QtQuick 2.6
import Sailfish.Silica 1.0

// A single-line label that, when its text is wider than the available width,
// waits ~1 s and then scrolls smoothly to the end (and back), so the whole
// line can be read. When it fits, it behaves like a normal left-aligned label.
Item {
    id: root
    property alias text: label.text
    property alias color: label.color
    property alias font: label.font
    property bool active: true          // set false to disable scrolling
    property int speed: 60              // px per second
    clip: true
    implicitHeight: label.height
    height: implicitHeight

    readonly property bool overflow: label.implicitWidth > root.width && root.width > 0
    readonly property bool scrolling: root.active && root.overflow

    Label {
        id: label
        wrapMode: Text.NoWrap
        x: 0
        anchors.verticalCenter: parent.verticalCenter
    }

    // keep it put when not scrolling
    Binding { target: label; property: "x"; value: 0; when: !root.scrolling }

    onScrollingChanged: { anim.stop(); if (scrolling) anim.restart() }
    onWidthChanged: { anim.stop(); if (scrolling) anim.restart() }

    SequentialAnimation {
        id: anim
        running: false
        loops: Animation.Infinite
        PauseAnimation { duration: 1000 }
        NumberAnimation {
            target: label; property: "x"; from: 0
            to: Math.min(0, root.width - label.implicitWidth)
            duration: Math.max(300, (label.implicitWidth - root.width) * 1000 / root.speed)
            easing.type: Easing.Linear
        }
        PauseAnimation { duration: 1500 }
        NumberAnimation {
            target: label; property: "x"; to: 0
            duration: 500; easing.type: Easing.InOutQuad
        }
        PauseAnimation { duration: 500 }
    }
}
