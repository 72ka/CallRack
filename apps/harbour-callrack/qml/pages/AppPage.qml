import QtQuick 2.6
import Sailfish.Silica 1.0
import harbour.callrack 1.0
import "../js/callrack.js" as CallRack

Page {
    id: page
    allowedOrientations: Orientation.All

    property string base
    property var app: ({})

    property bool busy: false
    property string status: ""
    property string rpmUrl: app.rpm ? CallRack.url(page.base, app.rpm) : ""

    Installer {
        id: inst
        onReadyToInstall: {
            page.busy = false;
            page.status = qsTr("Opening the installer…");
            Qt.openUrlExternally("file://" + localPath);
        }
        onFailed: {
            page.busy = false;
            page.status = qsTr("Error: ") + message;
        }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        Column {
            id: col
            width: page.width
            spacing: Theme.paddingMedium

            PageHeader { title: app.title || "" }

            Row {
                x: Theme.horizontalPageMargin
                spacing: Theme.paddingLarge
                Image {
                    width: Theme.iconSizeLarge; height: width
                    fillMode: Image.PreserveAspectFit
                    source: app.icon ? CallRack.url(page.base, app.icon) : ""
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: app.title || ""; font.pixelSize: Theme.fontSizeLarge }
                    Label {
                        text: qsTr("Version ") + (app.version || "") + "  ·  " + (app.arch || "")
                        color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall
                    }
                }
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                enabled: !page.busy && page.rpmUrl !== ""
                text: page.busy ? qsTr("Downloading…") : qsTr("Install")
                onClicked: { page.busy = true; page.status = qsTr("Downloading…"); inst.installUrl(page.rpmUrl); }
            }

            Label {
                visible: page.status !== ""
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor; text: page.status
            }

            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("After the download, confirm the installation in the system dialog. It requires “untrusted software” enabled in Settings. To remove an app, long-press it on the home screen.")
            }

            Image {
                visible: source != ""
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                fillMode: Image.PreserveAspectFit
                source: (app.screenshots && app.screenshots.length) ? CallRack.url(page.base, app.screenshots[0]) : ""
            }

            SectionHeader { text: qsTr("Description") }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeSmall
                text: app.description || app.summary || ""
            }
            Label {
                visible: !!app.homepage
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WrapAnywhere; font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.highlightColor; textFormat: Text.StyledText
                text: "<a href='" + (app.homepage || "") + "'>" + (app.homepage || "") + "</a>"
                onLinkActivated: Qt.openUrlExternally(link)
            }
        }
        VerticalScrollDecorator {}
    }
}
