import QtQuick 2.6
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import harbour.callrack 1.0
import "../js/callrack.js" as CallRack

Page {
    id: page
    allowedOrientations: Orientation.All

    property bool loading: true
    property string error: ""

    ConfigurationValue {
        id: cfgFeed
        key: "/apps/harbour-callrack/feed"
        defaultValue: "https://72ka.github.io/CallRack"
    }

    ListModel { id: catModel }
    property var allApps: []

    property string feed: cfgFeed.value || "https://72ka.github.io/CallRack"

    // self-update: is a newer CallRack in the catalog than the installed one?
    property bool updateAvailable: false
    property string updateVer: ""
    property string updateRpmUrl: ""

    Installer {
        id: inst
        onReadyToInstall: Qt.openUrlExternally("file://" + localPath)
    }

    function checkSelfUpdate(apps) {
        page.updateAvailable = false;
        for (var j = 0; j < apps.length; j++) {
            if (apps[j].name === "harbour-callrack") {
                var cv = (apps[j].version || "").split("-")[0];
                var iv = inst.installedVersion("harbour-callrack");
                if (iv && iv !== "?" && cv && cv !== iv) {
                    page.updateVer = cv;
                    page.updateRpmUrl = CallRack.url(page.feed, apps[j].rpm);
                    page.updateAvailable = true;
                }
                break;
            }
        }
    }

    function reload() {
        page.loading = true; page.error = ""; catModel.clear();
        CallRack.fetchCatalog(page.feed, function (apps) {
            page.allApps = apps;
            checkSelfUpdate(apps);
            var groups = CallRack.byCategory(apps);
            for (var i = 0; i < groups.length; i++)
                catModel.append({ category: groups[i].category, count: groups[i].apps.length });
            page.loading = false;
        }, function (e) { page.error = e; page.loading = false; });
    }

    function appsFor(cat) {
        var out = [];
        for (var i = 0; i < allApps.length; i++)
            if ((allApps[i].category || "Other") === cat) out.push(allApps[i]);
        return out;
    }

    Component.onCompleted: reload()

    SilicaListView {
        anchors.fill: parent
        model: catModel

        header: Column {
            width: page.width
            PageHeader { title: "CallRack" }
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Theme.iconSizeExtraLarge; height: width
                fillMode: Image.PreserveAspectFit
                source: "file:///usr/share/icons/hicolor/172x172/apps/harbour-callrack.png"
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
                text: qsTr("Community app store for the Commodore Callback.")
            }

            BackgroundItem {
                visible: page.updateAvailable
                width: parent.width
                height: page.updateAvailable ? Theme.itemSizeMedium : 0
                onClicked: if (page.updateRpmUrl) inst.installUrl(page.updateRpmUrl)
                Label {
                    anchors.centerIn: parent
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    font.bold: true
                    color: parent.highlighted ? Theme.highlightColor : Theme.highlightColor
                    text: qsTr("Update CallRack to version %1").arg(page.updateVer)
                }
            }

            Item { width: 1; height: Theme.paddingLarge }
        }

        PullDownMenu {
            MenuItem { text: qsTr("About"); onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml")) }
            MenuItem { text: qsTr("Refresh"); onClicked: page.reload() }
        }

        delegate: BackgroundItem {
            width: parent.width
            Label {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                text: model.category
                color: highlighted ? Theme.highlightColor : Theme.primaryColor
            }
            Label {
                anchors {
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                text: model.count
                color: Theme.secondaryColor
            }
            onClicked: pageStack.push(Qt.resolvedUrl("AppListPage.qml"),
                       { base: page.feed, category: model.category, apps: page.appsFor(model.category) })
        }

        ViewPlaceholder {
            enabled: !page.loading && catModel.count === 0
            text: page.error ? qsTr("Connection error") : qsTr("Empty catalog")
            hintText: page.error
        }
        VerticalScrollDecorator {}
    }

    BusyIndicator { anchors.centerIn: parent; size: BusyIndicatorSize.Large; running: page.loading }
}
