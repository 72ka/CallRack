import QtQuick 2.6
import Sailfish.Silica 1.0
import harbour.callrack 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    property string base
    property var updates: []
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
        model: page.updates

        header: PageHeader { title: qsTr("Updates") }

        delegate: ListItem {
            width: ListView.view.width
            contentHeight: Theme.itemSizeLarge

            Button {
                id: btn
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                text: qsTr("Update")
                onClicked: inst.installUrl(modelData.rpm)
            }
            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: btn.left; rightMargin: Theme.paddingMedium
                    verticalCenter: parent.verticalCenter
                }
                Label { width: parent.width; truncationMode: TruncationMode.Fade; text: modelData.title }
                Label {
                    width: parent.width
                    text: modelData.from + " → " + modelData.to
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                }
            }
        }

        ViewPlaceholder {
            enabled: page.updates.length === 0
            text: qsTr("Everything is up to date")
        }
        VerticalScrollDecorator {}
    }
}
