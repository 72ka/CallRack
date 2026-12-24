import QtQuick 2.6
import Sailfish.Silica 1.0

// Fullscreen screenshot viewer: tap to go back, swipe or D-pad left/right to
// move between screenshots.
Page {
    id: page
    allowedOrientations: Orientation.All

    property var shots: []      // list of full image URLs
    property int index: 0

    Rectangle { anchors.fill: parent; color: "black" }

    SilicaListView {
        id: view
        anchors.fill: parent
        focus: true
        orientation: ListView.Horizontal
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: width * 3
        model: page.shots

        Component.onCompleted: positionViewAtIndex(page.index, ListView.Contain)
        Keys.onLeftPressed: decrementCurrentIndex()
        Keys.onRightPressed: incrementCurrentIndex()

        delegate: Item {
            width: view.width
            height: view.height
            Image {
                anchors.fill: parent
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                source: modelData
            }
            // tap anywhere closes; the Flickable still gets drags (swipe) first
            MouseArea { anchors.fill: parent; onClicked: pageStack.pop() }
        }
    }
}
