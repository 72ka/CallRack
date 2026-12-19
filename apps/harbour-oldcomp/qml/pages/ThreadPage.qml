import QtQuick 2.6
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/mobiquo.js" as Mobiquo

Page {
    id: page
    allowedOrientations: Orientation.All

    property string endpoint
    property string topicId
    property string topicTitle
    property string forumId: ""
    property bool canReply: false
    property bool startAtLast: false     // from active topics -> jump straight to the last page
    property int pageSize: 10
    property int total: 0                // total_post_num
    property int pageIndex: 0            // 0-based
    property bool loading: true
    property string error: ""
    readonly property int pageCount: total > 0 ? Math.ceil(total / pageSize) : 1

    ListModel { id: postModel }

    // reading font size (persisted)
    ConfigurationValue {
        id: cfgFont
        key: "/apps/harbour-oldcomp/fontSize"
        defaultValue: Theme.fontSizeSmall
    }
    property int fontPx: cfgFont.value
    function biggerFont() { cfgFont.value = Math.min(Theme.fontSizeExtraLarge, page.fontPx + 3) }
    function smallerFont() { cfgFont.value = Math.max(Theme.fontSizeExtraSmall, page.fontPx - 3) }

    function loadPage(p) {
        if (p < 0) p = 0;
        page.loading = true; page.error = "";
        var start = p * page.pageSize;
        Mobiquo.getThread(page.endpoint, page.topicId, start, start + page.pageSize - 1,
            function (v) {
                page.loading = false;
                if (v && v.result === false) { page.error = v.result_text || qsTr("Nelze načíst"); return; }
                page.total = v.total_post_num || 0;
                if (v.forum_id) page.forumId = String(v.forum_id);
                page.canReply = (v.can_reply === true || v.can_reply === 1);
                if (v.topic_title) page.topicTitle = v.topic_title;
                page.pageIndex = p;
                postModel.clear();
                var ps = v.posts || [];
                for (var i = 0; i < ps.length; i++) {
                    var po = ps[i];
                    postModel.append({
                        author: po.post_author_name || "",
                        time: Mobiquo.formatTime(po.post_time || ""),
                        content: po.post_content || ""
                    });
                }
                postView.positionViewAtBeginning();
            },
            function (e) { page.error = e; page.loading = false; });
    }

    // find the total count (1 post) and jump to the last page
    function loadLast() {
        page.loading = true;
        Mobiquo.getThread(page.endpoint, page.topicId, 0, 0,
            function (v) {
                var tot = (v && v.total_post_num) ? v.total_post_num : 0;
                var last = tot > 0 ? Math.floor((tot - 1) / page.pageSize) : 0;
                loadPage(last);
            },
            function (e) { loadPage(0); });
    }

    function refresh() { loadPage(page.pageIndex) }

    Component.onCompleted: {
        if (page.startAtLast) loadLast();
        else loadPage(0);
    }

    SilicaListView {
        id: postView
        anchors.fill: parent
        model: postModel
        spacing: Theme.paddingLarge

        // keypad shortcuts while reading: 3 = bigger font, 6 = smaller font
        focus: true
        Keys.onPressed: {
            if (event.key === Qt.Key_3) { page.biggerFont(); event.accepted = true; }
            else if (event.key === Qt.Key_6) { page.smallerFont(); event.accepted = true; }
        }

        header: PageHeader {
            title: page.topicTitle
            description: qsTr("Strana %1/%2").arg(page.pageIndex + 1).arg(page.pageCount)
                         + (page.total ? ("  ·  " + page.total + qsTr(" příspěvků")) : "")
        }

        PullDownMenu {
            MenuItem { text: qsTr("Větší písmo"); onClicked: page.biggerFont() }
            MenuItem { text: qsTr("Menší písmo"); onClicked: page.smallerFont() }
            MenuItem {
                visible: page.canReply && Mobiquo.session.user !== ""
                text: qsTr("Odpovědět")
                onClicked: pageStack.push(Qt.resolvedUrl("ReplyPage.qml"),
                           { endpoint: page.endpoint, forumId: page.forumId,
                             topicId: page.topicId, threadPage: page })
            }
            MenuItem {
                visible: page.pageIndex > 0
                text: qsTr("První strana")
                onClicked: page.loadPage(0)
            }
            MenuItem {
                visible: page.pageIndex > 0
                text: qsTr("Předchozí strana")
                onClicked: page.loadPage(page.pageIndex - 1)
            }
            MenuItem { text: qsTr("Nahoru"); onClicked: pageStack.pop() }
        }

        PushUpMenu {
            MenuItem {
                visible: page.pageIndex < page.pageCount - 1
                text: qsTr("Další strana")
                onClicked: page.loadPage(page.pageIndex + 1)
            }
            MenuItem {
                visible: page.pageIndex < page.pageCount - 1
                text: qsTr("Poslední strana")
                onClicked: page.loadPage(page.pageCount - 1)
            }
        }

        delegate: Column {
            id: postCol
            width: parent.width
            spacing: Theme.paddingSmall
            property string rawContent: model.content

            Row {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingMedium
                Label { text: model.author; color: Theme.highlightColor; font.pixelSize: Theme.fontSizeSmall }
                Label {
                    text: model.time; color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Column {
                id: body
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingSmall

                Repeater {
                    model: Mobiquo.postParts(postCol.rawContent)
                    delegate: Item {
                        width: body.width
                        height: modelData.t === "img" ? pimg.height : ptxt.height
                        Label {
                            id: ptxt
                            visible: modelData.t === "text"
                            width: parent.width
                            text: modelData.t === "text" ? modelData.v : ""
                            textFormat: Text.RichText
                            wrapMode: Text.Wrap
                            font.pixelSize: page.fontPx
                            onLinkActivated: Qt.openUrlExternally(link)
                        }
                        Image {
                            id: pimg
                            visible: modelData.t === "img"
                            source: modelData.t === "img" ? modelData.v : ""
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            // fit to width, scale down only (don't upscale small images)
                            width: (implicitWidth > 0 && implicitWidth > body.width) ? body.width : implicitWidth
                            height: implicitWidth > 0 ? width * (implicitHeight / implicitWidth) : 0
                        }
                    }
                }
            }

            Separator {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                color: Theme.secondaryHighlightColor
            }
        }

        ViewPlaceholder {
            enabled: !page.loading && postModel.count === 0
            text: page.error ? qsTr("Chyba") : qsTr("Prázdné")
            hintText: page.error
        }
        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && postModel.count === 0
    }
}
