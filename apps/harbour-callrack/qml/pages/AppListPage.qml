import QtQuick 2.6
import Sailfish.Silica 1.0
import harbour.callrack 1.0
import ".."
import "../js/callrack.js" as CallRack

Page {
    id: page
    allowedOrientations: Orientation.All

    property string base
    property string category
    property var apps: []
    property string pendingFile: ""

    Installer {
        id: inst
        onReadyToInstall: {
            page.pendingFile = localPath;
            Qt.openUrlExternally("file://" + localPath);
        }
    }

    onStatusChanged: if (status === PageStatus.Active && pendingFile !== "") {
        inst.removeDownload(pendingFile); pendingFile = "";
    }

    SilicaListView {
        anchors.fill: parent
        model: page.apps

        header: PageHeader { title: CatNames.name(page.category) }

        delegate: ListItem {
            width: ListView.view.width
            contentHeight: Theme.itemSizeLarge

            menu: ContextMenu {
                MenuItem {
                    text: qsTr("Install")
                    onClicked: if (modelData.rpm) inst.installUrl(CallRack.url(page.base, modelData.rpm), modelData.sha256 || "")
                }
            }

            Item {
                id: ic
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                width: Theme.iconSizeMedium; height: width
                Image {
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectFit
                    source: modelData.icon ? CallRack.url(page.base, modelData.icon) : ""
                    visible: !!modelData.icon
                }
                // No publisher icon yet: stand in with the category's line icon.
                TintIcon {
                    anchors.fill: parent
                    visible: !modelData.icon
                    src: Style.icon(modelData.category)
                    tint: Theme.highlightColor
                }
            }
            Column {
                anchors {
                    left: ic.right; leftMargin: Theme.paddingMedium
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                Row {
                    width: parent.width
                    spacing: Theme.paddingSmall
                    Label {
                        width: parent.width - (badge.visible ? badge.width + parent.spacing : 0)
                        truncationMode: TruncationMode.Fade
                        text: modelData.title
                    }
                    Label {
                        id: badge
                        anchors.verticalCenter: parent.verticalCenter
                        visible: modelData.source === "apk"
                        text: "Android"
                        color: "#8bc34a"
                        font.pixelSize: Theme.fontSizeExtraSmall
                    }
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
