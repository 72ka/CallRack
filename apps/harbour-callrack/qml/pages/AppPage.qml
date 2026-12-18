import QtQuick 2.6
import Sailfish.Silica 1.0
import harbour.callrack 1.0
import "../js/callrack.js" as CallRack

Page {
    id: page
    allowedOrientations: Orientation.All

    property string base
    property var app: ({})

    property string installedId: ""
    property string installedVersion: ""
    property bool busy: false
    property bool operating: false
    property string status: ""

    property bool installed: installedId !== ""
    property string catalogShort: (app.version || "").split("-")[0]
    property bool canUpgrade: installed && !!app.rpm && installedVersion !== catalogShort
    property string rpmUrl: app.rpm ? CallRack.url(page.base, app.rpm) : ""

    function refreshState() {
        installedId = ""; installedVersion = "";
        if (app.name) pk.resolve(app.name);
    }

    PackageKit {
        id: pk
        onPackageFound: {
            if (info === 1) { page.installedId = packageId; page.installedVersion = packageId.split(";")[1]; }
        }
        onFinished: {
            if (page.operating) {
                page.operating = false; page.busy = false;
                page.status = success ? qsTr("Hotovo") : (qsTr("Chyba: ") + message);
                refreshState();
            }
        }
    }

    Component.onCompleted: refreshState()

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
                        text: qsTr("Verze ") + (app.version || "") + "  ·  " + (app.arch || "")
                        color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall
                    }
                    Label {
                        visible: page.installed
                        text: qsTr("Nainstalováno: ") + page.installedVersion
                        color: Theme.highlightColor; font.pixelSize: Theme.fontSizeExtraSmall
                    }
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingMedium
                Button {
                    visible: !page.installed
                    enabled: !page.busy && page.rpmUrl !== ""
                    text: page.busy ? qsTr("Instaluji…") : qsTr("Instalovat")
                    onClicked: { page.busy = true; page.operating = true; page.status = ""; pk.installUrl(page.rpmUrl); }
                }
                Button {
                    visible: page.canUpgrade
                    enabled: !page.busy
                    text: page.busy ? qsTr("Aktualizuji…") : qsTr("Aktualizovat")
                    onClicked: { page.busy = true; page.operating = true; page.status = ""; pk.installUrl(page.rpmUrl); }
                }
                Button {
                    visible: page.installed
                    enabled: !page.busy
                    text: page.busy ? qsTr("Odebírám…") : qsTr("Odebrat")
                    onClicked: { page.busy = true; page.operating = true; page.status = ""; pk.removePackage(page.installedId); }
                }
            }

            Label {
                visible: page.status !== ""
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor; text: page.status
            }

            Image {
                visible: source != ""
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                fillMode: Image.PreserveAspectFit
                source: (app.screenshots && app.screenshots.length) ? CallRack.url(page.base, app.screenshots[0]) : ""
            }

            SectionHeader { text: qsTr("Popis") }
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
