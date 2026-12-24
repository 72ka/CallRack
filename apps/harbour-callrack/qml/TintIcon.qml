import QtQuick 2.6
import QtGraphicalEffects 1.0

// A monochrome (white) icon recoloured to `tint` (default: the ambience accent),
// so category icons follow the system theme.
Item {
    property url src
    property color tint: Theme.highlightColor
    Image {
        id: img; anchors.fill: parent; source: src
        fillMode: Image.PreserveAspectFit; visible: false; asynchronous: true
        sourceSize.width: width; sourceSize.height: height
    }
    ColorOverlay { anchors.fill: img; source: img; color: tint }
}
