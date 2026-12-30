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
    property bool maintenance: false   // the feed is being rebuilt / is down for maintenance
    property string maintMessage: ""   // optional note from the feed's status.json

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
    ConfigurationValue {
        id: cfgVer
        key: "/apps/harbour-callrack/installedVersions"  // JSON map: app name -> version we installed
        defaultValue: "{}"
    }
    ConfigurationValue {
        id: cfgRisky
        key: "/apps/harbour-callrack/showRisky"   // show the "Risky" category (privileged/system apps)
        defaultValue: false
    }
    property bool showRisky: cfgRisky.value === true
    // The catalog minus the hidden "Risky" category, unless the user opted in. Used
    // everywhere apps are browsed/searched/listed so risky apps stay out of sight by default.
    function pool() {
        if (showRisky) return allApps;
        return allApps.filter(function (a) { return (a.category || "Other") !== "Risky"; });
    }
    function rebuildCats() {
        catModel.clear();
        var g = CallRack.byCategory(pool());
        for (var i = 0; i < g.length; i++)
            catModel.append({ category: g[i].category, count: g[i].apps.length });
    }
    // Names of hidden risky apps (empty when revealed), so the changelog can omit them too.
    function riskyHidden() {
        if (showRisky) return [];
        return allApps.filter(function (a) { return (a.category || "Other") === "Risky"; })
                      .map(function (a) { return a.name; });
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
    // Apps added to the feed in the last week (from the changelog), still in the catalog.
    property var newApps: []

    // Apps the changelog marks "added" within the last 7 days and still present.
    function computeNew(entries) {
        var cutoff = new Date(Date.now() - 7 * 24 * 3600 * 1000).toISOString().slice(0, 10);
        var byName = {};
        var src = pool();
        for (var i = 0; i < src.length; i++)
            byName[src[i].name] = src[i];
        var out = [], seen = {};
        for (var j = 0; j < entries.length; j++) {
            var e = entries[j];
            if (e.change !== "added" || !e.date || e.date < cutoff || seen[e.name])
                continue;
            if (byName[e.name]) { out.push(byName[e.name]); seen[e.name] = true; }
        }
        page.newApps = out;
    }

    Installer {
        id: inst
        onReadyToInstall: Qt.openUrlExternally("file://" + localPath)
    }

    function computeUpdates(apps) {
        var list = [];
        for (var j = 0; j < apps.length; j++) {
            var a = apps[j];
            var raw = inst.installedVersion(a.name, a.detect, a.title, a.android);   // "" = not installed, "?" = version unknown
            // Where the version can't be read back, use what we recorded on install.
            var iv = CallRack.effectiveVersion(raw, cfgVer.value, a.name);
            if (!iv || iv === "?") continue;
            var cv = (a.version || "").split("-")[0];
            if (cv && CallRack.isNewer(cv, iv)) // only a genuinely newer version, never a downgrade
                list.push({ name: a.name, title: a.title || a.name, from: iv, to: cv, source: a.source,
                            rpm: CallRack.url(page.feed, a.rpm), sha256: a.sha256 || "" });
        }
        page.updates = list;
    }

    function openUpdates() {
        pageStack.push(Qt.resolvedUrl("UpdatesPage.qml"), { base: page.feed, updates: page.updates });
    }

    function reload() {
        page.loading = true; page.error = ""; page.maintenance = false; page.maintMessage = ""; page.newApps = []; catModel.clear();
        // Ask the feed first: if it flags maintenance, say so instead of loading.
        CallRack.fetchStatus(page.feed, function (st) {
            if (st && st.maintenance) {
                page.maintenance = true;
                page.maintMessage = st.message || "";
                page.loading = false;
                return;
            }
            CallRack.fetchCatalog(page.feed, function (apps) {
                page.allApps = apps;
                computeUpdates(pool());
                rebuildCats();
                page.installedCount = installedApps().length;
                CallRack.fetchChangelog(page.feed, function (entries) { computeNew(entries); },
                                        function () { page.newApps = []; });
                page.loading = false;
            }, function (e) {
                // Could not reach the feed — likely a rebuild or a hiccup, not a hard failure.
                page.maintenance = true; page.error = e; page.loading = false;
            });
        });
    }

    function appsFor(cat) {
        var out = [];
        for (var i = 0; i < allApps.length; i++)
            if ((allApps[i].category || "Other") === cat) out.push(allApps[i]);
        return out;
    }

    function favoriteApps() {
        var out = [], src = pool();
        for (var i = 0; i < src.length; i++)
            if (favNames.indexOf(src[i].name) >= 0) out.push(src[i]);
        return out;
    }
    function installedApps() {
        var out = [], src = pool();
        for (var i = 0; i < src.length; i++)
            if (inst.installedVersion(src[i].name, src[i].detect, src[i].title, src[i].android) !== "") out.push(src[i]);
        return out;
    }

    Component.onCompleted: reload()
    // Refresh installed/update state when returning (e.g. after installing).
    onStatusChanged: if (status === PageStatus.Active && !loading && allApps.length) {
        rebuildCats();   // the "Show risky apps" setting may have changed
        installedCount = installedApps().length;
        computeUpdates(pool());
    }

    // reusable store row: tinted line icon + bold label + count pill
    Component {
        id: storeRow
        BackgroundItem {
            id: row
            width: parent ? parent.width : 0
            height: Theme.itemSizeSmall
            property string rowKey
            property string rowLabel
            property int rowCount: -1
            property bool hl: highlighted || ListView.isCurrentItem

            Rectangle {   // selected background tint (keypad focus / press)
                anchors.fill: parent; visible: row.hl
                color: Theme.rgba(Theme.highlightColor, 0.12)
            }
            Rectangle {   // left accent bar
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: Theme.paddingSmall / 2; visible: row.hl; color: Theme.highlightColor
            }
            TintIcon {
                id: ic
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                width: Theme.iconSizeSmallPlus; height: width
                src: Style.icon(row.rowKey)
                tint: Theme.highlightColor
            }
            Label {
                anchors { left: ic.right; leftMargin: Theme.paddingLarge
                          right: pill.visible ? pill.left : parent.right; rightMargin: Theme.paddingMedium
                          verticalCenter: parent.verticalCenter }
                text: row.rowLabel; truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeMedium
                color: row.hl ? Theme.highlightColor : Theme.primaryColor
            }
            Rectangle {
                id: pill; visible: row.rowCount >= 0
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                height: cnt.implicitHeight + Theme.paddingSmall
                width: Math.max(height + Theme.paddingSmall, cnt.implicitWidth + Theme.paddingLarge)
                radius: height / 2; color: "transparent"
                border.width: 1
                border.color: Theme.rgba(Theme.highlightColor, row.hl ? 0.9 : 0.4)
                Label {
                    id: cnt; anchors.centerIn: parent; text: row.rowCount
                    color: row.hl ? Theme.highlightColor : Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }

    SilicaListView {
        id: catList
        anchors.fill: parent
        model: catModel
        currentIndex: -1          // don't auto-highlight/scroll onto the first category

        header: Column {
            width: page.width

            // hero: logo + name/tagline + search / refresh
            Item {
                width: parent.width; height: Theme.itemSizeLarge + Theme.paddingMedium
                // open focused on the search icon, scrolled to the very top
                Component.onCompleted: { catList.positionViewAtBeginning(); searchBtn.forceActiveFocus(); }
                Image {
                    id: logo
                    anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                    width: Theme.iconSizeMedium; height: width
                    fillMode: Image.PreserveAspectFit
                    source: "file:///usr/share/icons/hicolor/128x128/apps/harbour-callrack.png"
                }
                IconButton {
                    id: refreshBtn
                    anchors { right: parent.right; rightMargin: Theme.paddingSmall; verticalCenter: parent.verticalCenter }
                    icon.source: "image://theme/icon-m-refresh"
                    onClicked: page.reload()
                }
                IconButton {
                    id: searchBtn
                    focus: true       // initial keypad focus = the search magnifier
                    anchors { right: refreshBtn.left; verticalCenter: parent.verticalCenter }
                    icon.source: "image://theme/icon-m-search"
                    onClicked: pageStack.push(Qt.resolvedUrl("SearchPage.qml"),
                               { base: page.feed, apps: page.pool() })
                }
                Column {
                    anchors { left: logo.right; leftMargin: Theme.paddingMedium
                              right: searchBtn.left; rightMargin: Theme.paddingMedium
                              verticalCenter: parent.verticalCenter }
                    Label {
                        text: "CallRack"; color: Theme.highlightColor
                        font.pixelSize: Theme.fontSizeLarge
                    }
                    Label {
                        width: parent.width; truncationMode: TruncationMode.Fade
                        text: qsTr("Community store")
                        color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall
                    }
                }
            }

            // special rows
            Loader {   // newly added apps (last week); hidden when there are none
                width: parent.width; active: page.newApps.length > 0; sourceComponent: storeRow
                onLoaded: {
                    item.rowKey = "new";
                    item.rowLabel = CatNames.name("New");
                    item.rowCount = Qt.binding(function () { return page.newApps.length; });
                    item.clicked.connect(function () {
                        pageStack.push(Qt.resolvedUrl("AppListPage.qml"),
                            { base: page.feed, category: "New", apps: page.newApps });
                    });
                }
            }
            Loader {
                width: parent.width; active: page.favCount > 0; sourceComponent: storeRow
                onLoaded: {
                    item.rowKey = "favorites";
                    item.rowLabel = CatNames.name("Favorites");
                    item.rowCount = Qt.binding(function () { return page.favCount; });
                    item.clicked.connect(function () {
                        pageStack.push(Qt.resolvedUrl("AppListPage.qml"),
                            { base: page.feed, category: "Favorites", apps: page.favoriteApps() });
                    });
                }
            }
            Loader {
                width: parent.width; active: page.installedCount > 0; sourceComponent: storeRow
                onLoaded: {
                    item.rowKey = "installed";
                    item.rowLabel = CatNames.name("Installed");
                    item.rowCount = Qt.binding(function () { return page.installedCount; });
                    item.clicked.connect(function () {
                        pageStack.push(Qt.resolvedUrl("AppListPage.qml"),
                            { base: page.feed, category: "Installed", apps: page.installedApps() });
                    });
                }
            }
            Loader {
                width: parent.width; active: page.updates.length > 0; sourceComponent: storeRow
                onLoaded: {
                    item.rowKey = "updates";
                    item.rowLabel = CatNames.name("Updates");
                    item.rowCount = Qt.binding(function () { return page.updates.length; });
                    item.clicked.connect(function () { page.openUpdates(); });
                }
            }

            SectionHeader { text: qsTr("Categories") }
        }

        PullDownMenu {
            MenuItem { text: qsTr("About"); onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml")) }
            MenuItem { text: qsTr("Settings"); onClicked: pageStack.push(Qt.resolvedUrl("SettingsPage.qml")) }
            MenuItem {
                visible: page.updates.length > 0
                text: qsTr("Updates (%1)").arg(page.updates.length)
                onClicked: page.openUpdates()
            }
            MenuItem { text: qsTr("Check for updates"); onClicked: page.reload() }
            MenuItem {
                text: qsTr("Search")
                onClicked: pageStack.push(Qt.resolvedUrl("SearchPage.qml"),
                           { base: page.feed, apps: page.pool() })
            }
            MenuItem {
                text: qsTr("Changelog")
                onClicked: pageStack.push(Qt.resolvedUrl("ChangelogPage.qml"),
                           { base: page.feed, apps: page.pool(), hideNames: page.riskyHidden() })
            }
        }

        delegate: BackgroundItem {
            id: d
            width: parent.width
            height: Theme.itemSizeSmall
            property bool hl: highlighted || ListView.isCurrentItem
            onClicked: pageStack.push(Qt.resolvedUrl("AppListPage.qml"),
                       { base: page.feed, category: model.category, apps: page.appsFor(model.category) })

            Rectangle {
                anchors.fill: parent; visible: d.hl
                color: Theme.rgba(Theme.highlightColor, 0.12)
            }
            Rectangle {
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: Theme.paddingSmall / 2; visible: d.hl; color: Theme.highlightColor
            }
            TintIcon {
                id: dic
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                width: Theme.iconSizeSmallPlus; height: width
                src: Style.icon(model.category)
                tint: Theme.highlightColor
            }
            Label {
                anchors { left: dic.right; leftMargin: Theme.paddingLarge
                          right: dpill.left; rightMargin: Theme.paddingMedium
                          verticalCenter: parent.verticalCenter }
                text: CatNames.name(model.category); truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeMedium
                color: d.hl ? Theme.highlightColor : Theme.primaryColor
            }
            Rectangle {
                id: dpill
                anchors { right: parent.right; rightMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                height: dcnt.implicitHeight + Theme.paddingSmall
                width: Math.max(height + Theme.paddingSmall, dcnt.implicitWidth + Theme.paddingLarge)
                radius: height / 2; color: "transparent"
                border.width: 1
                border.color: Theme.rgba(Theme.highlightColor, d.hl ? 0.9 : 0.4)
                Label {
                    id: dcnt; anchors.centerIn: parent; text: model.count
                    color: d.hl ? Theme.highlightColor : Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeSmall
                }
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && catModel.count === 0
            text: page.maintenance ? qsTr("Store under maintenance")
                  : page.error ? qsTr("Connection error") : qsTr("Empty catalog")
            hintText: page.maintenance
                  ? (page.maintMessage !== "" ? page.maintMessage
                     : qsTr("The store is being updated — please try again in a few minutes. Pull down to retry."))
                  : page.error
        }
        VerticalScrollDecorator {}
    }

    BusyIndicator { anchors.centerIn: parent; size: BusyIndicatorSize.Large; running: page.loading }
}
