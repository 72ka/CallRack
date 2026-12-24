import QtQuick 2.6
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import harbour.callrack 1.0
import ".."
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
    ConfigurationValue {
        id: cfgFav
        key: "/apps/harbour-callrack/favorites"    // comma-separated app names
        defaultValue: ""
    }
    property var favNames: (cfgFav.value || "").split(",").filter(function (s) { return s !== ""; })
    property int favCount: favoriteApps().length
    property int installedCount: 0

    ListModel { id: catModel }
    property var allApps: []

    property string feed: cfgFeed.value || "https://72ka.github.io/CallRack"

    // Available updates across all installed apps: [{name,title,from,to,rpm}].
    // Scales to many apps: one catalog fetch + a cheap local .desktop read each.
    property var updates: []

    Installer {
        id: inst
        onReadyToInstall: Qt.openUrlExternally("file://" + localPath)
    }

    function computeUpdates(apps) {
        var list = [];
        for (var j = 0; j < apps.length; j++) {
            var a = apps[j];
            var iv = inst.installedVersion(a.name);   // "" = not installed, "?" = version unknown
            if (!iv || iv === "?") continue;
            var cv = (a.version || "").split("-")[0];
            if (cv && cv !== iv)
                list.push({ name: a.name, title: a.title || a.name, from: iv, to: cv,
                            rpm: CallRack.url(page.feed, a.rpm), sha256: a.sha256 || "" });
        }
        page.updates = list;
    }

    function openUpdates() {
        pageStack.push(Qt.resolvedUrl("UpdatesPage.qml"), { base: page.feed, updates: page.updates });
    }

    function reload() {
        page.loading = true; page.error = ""; catModel.clear();
        CallRack.fetchCatalog(page.feed, function (apps) {
            page.allApps = apps;
            computeUpdates(apps);
            var groups = CallRack.byCategory(apps);
            for (var i = 0; i < groups.length; i++)
                catModel.append({ category: groups[i].category, count: groups[i].apps.length });
            page.installedCount = installedApps().length;
            page.loading = false;
        }, function (e) { page.error = e; page.loading = false; });
    }

    function appsFor(cat) {
        var out = [];
        for (var i = 0; i < allApps.length; i++)
            if ((allApps[i].category || "Other") === cat) out.push(allApps[i]);
        return out;
    }

    function favoriteApps() {
        var out = [];
        for (var i = 0; i < allApps.length; i++)
            if (favNames.indexOf(allApps[i].name) >= 0) out.push(allApps[i]);
        return out;
    }
    function installedApps() {
        var out = [];
        for (var i = 0; i < allApps.length; i++)
            if (inst.installedVersion(allApps[i].name) !== "") out.push(allApps[i]);
        return out;
    }

    Component.onCompleted: reload()
    // Refresh installed/update state when returning (e.g. after installing).
    onStatusChanged: if (status === PageStatus.Active && !loading && allApps.length) {
        installedCount = installedApps().length;
        computeUpdates(allApps);
    }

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
                visible: page.updates.length > 0
                width: parent.width
                height: page.updates.length > 0 ? Theme.itemSizeMedium : 0
                onClicked: page.openUpdates()
                Label {
                    anchors.centerIn: parent
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    font.bold: true
                    color: Theme.highlightColor
                    text: qsTr("Updates available: %1").arg(page.updates.length)
                }
            }

            BackgroundItem {
                id: bgFav
                visible: page.favCount > 0
                width: parent.width
                height: visible ? Theme.itemSizeSmall : 0
                onClicked: pageStack.push(Qt.resolvedUrl("AppListPage.qml"),
                           { base: page.feed, category: "Favorites", apps: page.favoriteApps() })
                Label {
                    anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: "★ " + CatNames.name("Favorites")
                    color: bgFav.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: page.favCount; color: Theme.secondaryColor
                }
            }
            BackgroundItem {
                id: bgInst
                visible: page.installedCount > 0
                width: parent.width
                height: visible ? Theme.itemSizeSmall : 0
                onClicked: pageStack.push(Qt.resolvedUrl("AppListPage.qml"),
                           { base: page.feed, category: "Installed", apps: page.installedApps() })
                Label {
                    anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: CatNames.name("Installed")
                    color: bgInst.highlighted ? Theme.highlightColor : Theme.primaryColor
                }
                Label {
                    anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    text: page.installedCount; color: Theme.secondaryColor
                }
            }

            Item { width: 1; height: Theme.paddingLarge }
        }

        PullDownMenu {
            MenuItem { text: qsTr("About"); onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml")) }
            MenuItem {
                visible: page.updates.length > 0
                text: qsTr("Updates (%1)").arg(page.updates.length)
                onClicked: page.openUpdates()
            }
            MenuItem { text: qsTr("Check for updates"); onClicked: page.reload() }
            MenuItem {
                text: qsTr("Search")
                onClicked: pageStack.push(Qt.resolvedUrl("SearchPage.qml"),
                           { base: page.feed, apps: page.allApps })
            }
            MenuItem {
                text: qsTr("Changelog")
                onClicked: pageStack.push(Qt.resolvedUrl("ChangelogPage.qml"),
                           { base: page.feed, apps: page.allApps })
            }
        }

        delegate: BackgroundItem {
            width: parent.width
            Label {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                text: CatNames.name(model.category)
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
