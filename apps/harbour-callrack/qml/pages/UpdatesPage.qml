import QtQuick 2.6
import Sailfish.Silica 1.0
import harbour.callrack 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    property string base
    property var updates: []
    property string pendingFile: ""
    property var queue: []          // "Update all" installs these one after another

    Installer {
        id: inst
        onReadyToInstall: {
            page.pendingFile = localPath;
            Qt.openUrlExternally("file://" + localPath);
        }
    }

    function updateAll() { queue = page.updates.slice(); installNext(); }
    function installNext() {
        if (queue.length > 0) {
            var u = queue.shift();
            inst.installUrl(u.rpm, u.sha256 || "");
        }
    }

    onStatusChanged: if (status === PageStatus.Active) {
        if (pendingFile !== "") { inst.removeDownload(pendingFile); pendingFile = ""; }
        if (queue.length > 0) installNext();   // continue a batch update after the installer closed
    }

    SilicaListView {
        anchors.fill: parent
        model: page.updates

        header: PageHeader { title: qsTr("Updates") }

        PullDownMenu {
            MenuItem {
                visible: page.updates.length > 1
                text: qsTr("Update all")
                onClicked: page.updateAll()
            }
        }

        delegate: ListItem {
            width: ListView.view.width
            contentHeight: Theme.itemSizeLarge
            // keypad: the per-row Button is not in the D-pad focus chain, so make the
            // whole row the action — highlight it with the D-pad and press center.
            onClicked: inst.installUrl(modelData.rpm, modelData.sha256 || "")

            Button {
                id: btn
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                text: qsTr("Update")
                onClicked: inst.installUrl(modelData.rpm, modelData.sha256 || "")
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
