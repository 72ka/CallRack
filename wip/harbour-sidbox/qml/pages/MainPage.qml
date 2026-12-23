import QtQuick 2.6
import Sailfish.Silica 1.0
import harbour.sidbox 1.0

Page {
    id: page
    allowedOrientations: Orientation.All
    focus: true

    SidEngine { id: sid }

    // Keypad: 1/2/3 toggle drums/bass/lead · 4/5/6 chords · 7/8 drum/bass pattern
    //         9 next chord set · 0 panic
    // D-pad: left/right cycle chord sets · center play/stop · tempo on screen.
    Keys.onPressed: {
        switch (event.key) {
        case Qt.Key_1: sid.toggleTrack(0); event.accepted = true; break;
        case Qt.Key_2: sid.toggleTrack(1); event.accepted = true; break;
        case Qt.Key_3: sid.toggleTrack(2); event.accepted = true; break;
        case Qt.Key_4: sid.setChord(0); event.accepted = true; break;
        case Qt.Key_5: sid.setChord(1); event.accepted = true; break;
        case Qt.Key_6: sid.setChord(2); event.accepted = true; break;
        case Qt.Key_7: sid.cyclePattern(0); event.accepted = true; break;
        case Qt.Key_8: sid.cyclePattern(1); event.accepted = true; break;
        case Qt.Key_9: sid.cycleChordSet(1); event.accepted = true; break;
        case Qt.Key_0: sid.panic(); event.accepted = true; break;
        case Qt.Key_Left:  sid.cycleChordSet(-1); event.accepted = true; break;
        case Qt.Key_Right: sid.cycleChordSet(1);  event.accepted = true; break;
        case Qt.Key_Select:
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (sid.playing) sid.stop(); else sid.start();
            event.accepted = true; break;
        }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        Column {
            id: col
            width: page.width
            spacing: Theme.paddingLarge

            PageHeader { title: "SIDbox" }

            // transport + tempo (on screen)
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

            // ---- chords ----
            SectionHeader { text: qsTr("Chords") }

            Row {
                x: Theme.horizontalPageMargin
                spacing: Theme.paddingMedium
                IconButton {
                    icon.source: "image://theme/icon-m-left"
                    onClicked: sid.cycleChordSet(-1)
                    anchors.verticalCenter: parent.verticalCenter
                }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: page.width - 2 * Theme.horizontalPageMargin - 2 * Theme.itemSizeSmall - 2 * Theme.paddingMedium
                    horizontalAlignment: Text.AlignHCenter
                    text: sid.chordSetName
                    font.pixelSize: Theme.fontSizeLarge
                    color: Theme.highlightColor
                }
                IconButton {
                    icon.source: "image://theme/icon-m-right"
                    onClicked: sid.cycleChordSet(1)
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Row {
                x: Theme.horizontalPageMargin
                spacing: Theme.paddingMedium
                Repeater {
                    model: 3
                    Button {
                        property var names: sid.chordNames.split(/\s+/)
                        width: (page.width - 2 * Theme.horizontalPageMargin - 2 * Theme.paddingMedium) / 3
                        text: (index + 4) + ": " + (names[index] || "")
                        color: index === sid.chord ? Theme.highlightColor : Theme.primaryColor
                        onClicked: sid.setChord(index)
                    }
                }
            }

            // ---- tracks ----
            SectionHeader { text: qsTr("Tracks") }

            Repeater {
                model: [ { n: qsTr("Drums"), t: 0, pat: true },
                         { n: qsTr("Bass"),  t: 1, pat: true },
                         { n: qsTr("Lead (chords)"), t: 2, pat: false } ]
                delegate: ListItem {
                    width: page.width
                    contentHeight: Theme.itemSizeSmall
                    property bool on: modelData.t === 0 ? sid.drums : (modelData.t === 1 ? sid.bass : sid.lead)
                    property int patno: modelData.t === 0 ? sid.drumPattern : sid.bassPattern
                    onClicked: sid.toggleTrack(modelData.t)
                    Label {
                        anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        text: modelData.n
                        color: on ? Theme.highlightColor : Theme.secondaryColor
                        font.pixelSize: Theme.fontSizeLarge
                    }
                    Button {
                        visible: modelData.pat
                        anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                        text: qsTr("Pattern ") + (patno + 1)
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
                text: qsTr("Keypad: 1/2/3 tracks · 4/5/6 chords · 7/8 drum/bass pattern · 9/◄► chord set · 0 panic · D-pad center play/stop")
            }
        }
        VerticalScrollDecorator {}
    }
}
