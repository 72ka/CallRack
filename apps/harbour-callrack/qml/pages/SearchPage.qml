import QtQuick 2.6
import Sailfish.Silica 1.0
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
    function search(q) {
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

    SilicaListView {
        id: list
        anchors.fill: parent
        model: page.results

        header: SearchField {
            id: searchField
            width: page.width
            placeholderText: qsTr("Search apps")
            // No input hints: on the keypad, ImhNoPredictiveText breaks multi-tap
            // composition (repeated taps on a key must cycle its letters, not emit
            // a new character). Let the field behave like any normal text field.
            onTextChanged: page.search(text)
            Component.onCompleted: forceActiveFocus()
        }

        delegate: ListItem {
            width: ListView.view.width
            contentHeight: Theme.itemSizeLarge

            Image {
                id: ic
                anchors { left: parent.left; leftMargin: Theme.horizontalPageMargin; verticalCenter: parent.verticalCenter }
                width: Theme.iconSizeMedium; height: width
                fillMode: Image.PreserveAspectFit
                source: modelData.icon ? CallRack.url(page.base, modelData.icon) : ""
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
                    text: (modelData.category || "") + (modelData.summary ? "  ·  " + modelData.summary : "")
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
