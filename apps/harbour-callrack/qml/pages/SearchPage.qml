import QtQuick 2.6
import Sailfish.Silica 1.0
import ".."
import "../js/callrack.js" as CallRack

Page {
    id: page
    allowedOrientations: Orientation.All

    property string base
    property var apps: []          // full flat catalog
    property var results: []

    function haystack(a) {
        return [a.title, a.summary, a.description, a.category, a.author, a.name]
               .join(" ").toLowerCase();
    }

    // AND over whitespace-separated terms; case-insensitive substring match.
    function doSearch(q) {
        q = (q || "").trim().toLowerCase();
        if (q === "") { page.results = []; return; }
        var terms = q.split(/\s+/);
        var out = [];
        for (var i = 0; i < apps.length; i++) {
            var hs = haystack(apps[i]);
            var ok = true;
            for (var t = 0; t < terms.length; t++)
                if (hs.indexOf(terms[t]) === -1) { ok = false; break; }
            if (ok) out.push(apps[i]);
        }
        page.results = out;
    }

    // Debounce: wait until typing settles before filtering. On a hardware keypad
    // each multi-tap (e.g. "2" ×3 = "c") must cycle within the IME timeout;
    // filtering on every keystroke would relayout the view and commit the
    // half-typed letter early, so the next tap started a new character.
    Timer {
        id: debounce
        interval: 550
        onTriggered: page.doSearch(searchField.text)
    }

    function focusField() { searchField.forceActiveFocus() }
    // Refocus once the page-push transition has settled (a plain forceActiveFocus
    // during the transition gets dropped), so the keypad is always on the field.
    Timer { id: refocusTimer; interval: 400; onTriggered: focusField() }
    Component.onCompleted: focusField()
    onStatusChanged: if (status === PageStatus.Active) { focusField(); refocusTimer.start() }
    // ...and when the app itself becomes active again while this page is on top.
    Connections {
        target: Qt.application
        onActiveChanged: if (Qt.application.active && page.status === PageStatus.Active) focusField()
    }

    // The search field lives OUTSIDE the list, so recomputing results never
    // relayouts or steals focus from it (that was the other half of the bug).
    Column {
        id: top
        width: page.width
        z: 1
        PageHeader { title: qsTr("Search") }
        SearchField {
            id: searchField
            width: page.width
            focus: true
            placeholderText: qsTr("Search apps")
            onTextChanged: debounce.restart()
        }
    }

    SilicaListView {
        id: list
        anchors { top: top.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        model: page.results

        delegate: ListItem {
            width: ListView.view.width
            contentHeight: Theme.itemSizeLarge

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
                    text: (modelData.category ? CatNames.name(modelData.category) : "")
                          + (modelData.summary ? "  ·  " + modelData.summary : "")
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                }
            }
            onClicked: pageStack.push(Qt.resolvedUrl("AppPage.qml"),
                       { base: page.base, app: modelData })
        }

        ViewPlaceholder {
            enabled: page.results.length === 0
            text: qsTr("Search apps")
            hintText: qsTr("Type a name, keyword, category or author")
        }
        VerticalScrollDecorator {}
    }
}
