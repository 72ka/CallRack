import QtQuick 2.6
import Sailfish.Silica 1.0
import "../js/callrack.js" as CallRack

Page {
    id: page
    allowedOrientations: Orientation.All

    property string base
    property var apps: []          // current catalog, to resolve taps -> AppPage
    property var hideNames: []     // app names to omit (hidden "Risky" apps when not enabled)
    property var entries: []
    property bool loading: true
    property string error: ""

    property var byName: ({})
    function indexApps() {
        var m = {};
        for (var i = 0; i < apps.length; i++) m[apps[i].name] = apps[i];
        byName = m;
    }

    Component.onCompleted: {
        indexApps();
        CallRack.fetchChangelog(base, function (e) {
            // Drop changelog entries for hidden "Risky" apps, so they don't leak here.
            page.entries = (page.hideNames.length === 0) ? e
                : e.filter(function (m) { return page.hideNames.indexOf(m.name) < 0; });
            page.loading = false;
        }, function (err) { page.error = err; page.loading = false; });
    }

    function tagColor(c) {
        return c === "added" ? "#5ad18a"
             : c === "removed" ? "#e0566a"
             : Theme.highlightColor;   // updated
    }
    function tagText(c) {
        return c === "added" ? qsTr("Added")
             : c === "removed" ? qsTr("Removed")
             : qsTr("Updated");
    }
    function detail(m) {
        if (m.change === "updated") return (m.from || "") + " → " + (m.to || "");
        if (m.change === "added") return "v" + (m.version || "");
        return "";
    }

    SilicaListView {
        anchors.fill: parent
        model: page.entries
        header: PageHeader { title: qsTr("Changelog") }

        delegate: ListItem {
            width: ListView.view.width
            contentHeight: dcol.height + 2 * Theme.paddingMedium
            property bool known: !!page.byName[modelData.name]
            enabled: known
            onClicked: if (known) pageStack.push(Qt.resolvedUrl("AppPage.qml"),
                       { base: page.base, app: page.byName[modelData.name] })

            Column {
                id: dcol
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                spacing: 2

                // top line: change tag (left) + date (right)
                Item {
                    width: parent.width
                    height: tag.height
                    Label {
                        id: tag
                        anchors.left: parent.left
                        text: page.tagText(modelData.change)
                        color: page.tagColor(modelData.change)
                        font.pixelSize: Theme.fontSizeExtraSmall
                        font.bold: true
                    }
                    Label {
                        anchors.right: parent.right
                        text: modelData.date || ""
                        color: Theme.secondaryColor
                        font.pixelSize: Theme.fontSizeExtraSmall
                    }
                }
                Label {
                    width: parent.width; truncationMode: TruncationMode.Fade
                    text: modelData.title || modelData.name
                    color: known ? Theme.primaryColor : Theme.secondaryColor
                }
                Label {
                    width: parent.width; truncationMode: TruncationMode.Fade
                    visible: text !== ""
                    text: page.detail(modelData)
                    color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall
                }
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && page.entries.length === 0
            text: page.error ? qsTr("Connection error") : qsTr("No changes yet")
            hintText: page.error
        }
        VerticalScrollDecorator {}
    }

    BusyIndicator { anchors.centerIn: parent; size: BusyIndicatorSize.Large; running: page.loading }
}
