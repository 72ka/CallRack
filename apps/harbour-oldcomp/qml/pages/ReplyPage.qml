import QtQuick 2.6
import Sailfish.Silica 1.0
import "../js/mobiquo.js" as Mobiquo

Page {
    id: page
    allowedOrientations: Orientation.All

    property string endpoint
    property string forumId
    property string topicId
    property var threadPage      // back to the thread, to refresh it after sending
    property bool busy: false
    property string error: ""

    function send() {
        if (!bodyField.text) return;
        page.busy = true; page.error = "";
        Mobiquo.replyPost(page.endpoint, page.forumId, page.topicId, "", bodyField.text,
            function (v) {
                page.busy = false;
                if (v && v.result) {
                    if (page.threadPage) page.threadPage.loadLast();
                    pageStack.pop();
                } else {
                    page.error = (v && v.result_text) ? v.result_text : qsTr("Odeslání selhalo");
                }
            },
            function (e) { page.busy = false; page.error = qsTr("Chyba spojení"); });
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height

        Column {
            id: col
            width: page.width
            spacing: Theme.paddingMedium

            PageHeader { title: qsTr("Odpověď") }

            TextArea {
                id: bodyField
                width: parent.width
                label: qsTr("Text příspěvku")
                placeholderText: qsTr("Napiš odpověď…")
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.busy ? qsTr("Odesílám…") : qsTr("Odeslat")
                enabled: !page.busy && bodyField.text.length > 0
                onClicked: page.send()
            }

            Label {
                visible: page.error !== ""
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.errorColor
                font.pixelSize: Theme.fontSizeSmall
                text: page.error
            }
        }
    }
}
