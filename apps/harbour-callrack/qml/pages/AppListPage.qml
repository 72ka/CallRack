import QtQuick 2.6
import Sailfish.Silica 1.0
import "../js/callrack.js" as CallRack

Page {
    id: page
    allowedOrientations: Orientation.All

    property string base
    property string category
    property var apps: []

    SilicaListView {
        anchors.fill: parent
        model: page.apps

        header: PageHeader { title: page.category }

        delegate: BackgroundItem {
            width: parent.width
            height: Theme.itemSizeLarge

            Image {
                id: ic
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                width: Theme.iconSizeMedium; height: width
                fillMode: Image.PreserveAspectFit
                source: modelData.icon ? CallRack.url(page.base, modelData.icon) : ""
            }
            Column {
                anchors {
                    left: ic.right; leftMargin: Theme.paddingMedium
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Label {
                    width: parent.width; truncationMode: TruncationMode.Fade
                    text: modelData.title
                }
                Label {
                    width: parent.width; truncationMode: TruncationMode.Fade
                    text: modelData.summary; color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                }
            }
            onClicked: pageStack.push(Qt.resolvedUrl("AppPage.qml"),
                       { base: page.base, app: modelData })
        }
        VerticalScrollDecorator {}
    }
}
