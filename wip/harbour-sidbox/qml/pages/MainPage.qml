import QtQuick 2.6
import Sailfish.Silica 1.0
import harbour.sidbox 1.0

Page {
    id: page
    allowedOrientations: Orientation.All
    focus: true

    SidEngine { id: sid }

    // keypad: 1/2/3 toggle tracks, 7/8/9 cycle patterns, 4/6 tempo, 5 play/stop, 0 panic
    Keys.onPressed: {
        switch (event.key) {
        case Qt.Key_1: sid.toggleTrack(0); event.accepted = true; break;
        case Qt.Key_2: sid.toggleTrack(1); event.accepted = true; break;
        case Qt.Key_3: sid.toggleTrack(2); event.accepted = true; break;
        case Qt.Key_7: sid.cyclePattern(0); event.accepted = true; break;
        case Qt.Key_8: sid.cyclePattern(1); event.accepted = true; break;
        case Qt.Key_9: sid.cyclePattern(2); event.accepted = true; break;
        case Qt.Key_4: sid.changeBpm(-5); event.accepted = true; break;
        case Qt.Key_6: sid.changeBpm(5); event.accepted = true; break;
        case Qt.Key_5: if (sid.playing) sid.stop(); else sid.start(); event.accepted = true; break;
        case Qt.Key_0: sid.panic(); event.accepted = true; break;
        }
    }

    Column {
        width: page.width
        spacing: Theme.paddingLarge

        PageHeader { title: "SIDbox" }

        Row {
            x: Theme.horizontalPageMargin
            spacing: Theme.paddingLarge
            Button {
                text: sid.playing ? qsTr("Stop") : qsTr("Play")
                onClicked: sid.playing ? sid.stop() : sid.start()
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: sid.bpm + " BPM"
                font.pixelSize: Theme.fontSizeLarge
            }
            IconButton { icon.source: "image://theme/icon-m-remove"; onClicked: sid.changeBpm(-5); anchors.verticalCenter: parent.verticalCenter }
            IconButton { icon.source: "image://theme/icon-m-add"; onClicked: sid.changeBpm(5); anchors.verticalCenter: parent.verticalCenter }
        }

        // step indicator
        Row {
            x: Theme.horizontalPageMargin
            spacing: 2
            Repeater {
                model: 16
                Rectangle {
                    width: (page.width - 2 * Theme.horizontalPageMargin - 15 * 2) / 16
                    height: width
                    radius: 2
                    color: index === sid.step ? Theme.highlightColor
                          : (index % 4 === 0 ? Theme.secondaryHighlightColor : Theme.secondaryColor)
                    opacity: index === sid.step ? 1.0 : 0.4
                }
            }
        }

        // tracks
        Repeater {
            model: [ { n: qsTr("Drums"), t: 0 }, { n: qsTr("Bass"), t: 1 }, { n: qsTr("Lead"), t: 2 } ]
            delegate: ListItem {
                width: page.width
                contentHeight: Theme.itemSizeSmall
                property bool on: modelData.t === 0 ? sid.drums : (modelData.t === 1 ? sid.bass : sid.lead)
                property int pat: modelData.t === 0 ? sid.drumPattern : (modelData.t === 1 ? sid.bassPattern : sid.leadPattern)
                onClicked: sid.toggleTrack(modelData.t)
                Label {
                    anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: modelData.n
                    color: on ? Theme.highlightColor : Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeLarge
                }
                Label {
                    anchors { right: patBtn.left; rightMargin: Theme.paddingMedium; verticalCenter: parent.verticalCenter }
                    text: on ? qsTr("on") : qsTr("off")
                    color: Theme.secondaryColor
                }
                Button {
                    id: patBtn
                    anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: qsTr("Pattern ") + (pat + 1)
                    onClicked: sid.cyclePattern(modelData.t)
                }
            }
        }

        Label {
            x: Theme.horizontalPageMargin
            width: parent.width - 2 * Theme.horizontalPageMargin
            wrapMode: Text.WordWrap
            font.pixelSize: Theme.fontSizeExtraSmall
            color: Theme.secondaryColor
            text: qsTr("Keypad: 1/2/3 tracks · 7/8/9 patterns · 4/6 tempo · 5 play/stop · 0 panic")
        }
    }
}
