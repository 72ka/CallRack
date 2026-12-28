import QtQuick 2.6
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import harbour.callrack 1.0
import "../js/callrack.js" as CallRack

Page {
    id: page
    allowedOrientations: Orientation.All

    ConfigurationValue {
        id: cfgApk
        key: "/apps/harbour-callrack/apkVersions"  // JSON map: APK app name -> installed version
        defaultValue: "{}"
    }

    property string base
    property var updates: []
    property string pendingFile: ""
    property var queue: []          // "Update all" installs these one after another
    property bool downloading: false
    property real dlReceived: 0
    property real dlTotal: 0
    property string currentTitle: ""

    Installer {
        id: inst
        onDownloadProgress: {
            page.dlReceived = received;
            page.dlTotal = total;
        }
        onReadyToInstall: {
            page.downloading = false;
            page.pendingFile = localPath;
            Qt.openUrlExternally("file://" + localPath);
        }
        onFailed: page.downloading = false
    }

    function startOne(u) {
        page.currentTitle = u.title || "";
        page.downloading = true;
        page.dlReceived = 0;
        page.dlTotal = 0;
        // Record the version we're updating an Android app to (it has no readable version).
        if (u.source === "apk" && u.name)
            cfgApk.value = CallRack.apkRemember(cfgApk.value, u.name, u.to);
        inst.installUrl(u.rpm, u.sha256 || "");
    }

    function updateAll() { queue = page.updates.slice(); installNext(); }
    function installNext() {
        if (queue.length > 0)
            startOne(queue.shift());
    }

    onStatusChanged: if (status === PageStatus.Active) {
        if (pendingFile !== "") { inst.removeDownload(pendingFile); pendingFile = ""; }
        if (queue.length > 0) installNext();   // continue a batch update after the installer closed
    }

    SilicaListView {
        anchors.fill: parent
        model: page.updates

        header: Column {
            width: page.width
            PageHeader { title: qsTr("Updates") }
            ProgressBar {
                visible: page.downloading
                width: parent.width
                indeterminate: page.dlTotal <= 0
                minimumValue: 0
                maximumValue: page.dlTotal > 0 ? page.dlTotal : 1
                value: page.dlReceived
                label: page.currentTitle !== "" ? qsTr("Downloading %1…").arg(page.currentTitle) : qsTr("Downloading…")
                valueText: page.dlTotal > 0
                    ? (page.dlReceived / 1048576).toFixed(1) + " / " + (page.dlTotal / 1048576).toFixed(1) + qsTr(" MB")
                    : (page.dlReceived / 1048576).toFixed(1) + qsTr(" MB")
            }
        }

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
            onClicked: page.startOne(modelData)

            Button {
                id: btn
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                text: qsTr("Update")
                onClicked: page.startOne(modelData)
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
