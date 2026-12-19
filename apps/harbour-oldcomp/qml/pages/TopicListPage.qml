import QtQuick 2.6
import Sailfish.Silica 1.0
import "../js/mobiquo.js" as Mobiquo

Page {
    id: page
    allowedOrientations: Orientation.All

    property string endpoint
    property string forumId
    property string forumName
    property bool activeTopics: false
    property bool loading: true
    property string error: ""
    property int total: 0
    property int pageSize: 20

    ListModel { id: topicModel }

    function loadMore() {
        var start = topicModel.count;
        if (page.total > 0 && start >= page.total) return;
        page.loading = true;
        var onOk = function (v) {
            page.loading = false;
            if (v && v.result === false) {          // e.g. not logged in / no permission to search
                page.error = v.result_text || qsTr("Nelze načíst");
                return;
            }
            var ts = (v && v.topics) ? v.topics : (Array.isArray(v) ? v : []);
            for (var i = 0; i < ts.length; i++) {
                var t = ts[i];
                topicModel.append({
                    tid: String(t.topic_id),
                    title: t.topic_title || "?",
                    author: t.topic_author_name || "",
                    replies: t.reply_number || 0,
                    views: t.view_number || 0,
                    sticky: t.is_sticky === true || t.is_sticky === 1
                });
            }
            if (v && v.total_topic_num)
                page.total = v.total_topic_num;
            else                                     // get_latest_topic may not return a total count
                page.total = (ts.length < page.pageSize) ? topicModel.count : topicModel.count + 1;
        };
        var onErr = function (e) { page.error = e; page.loading = false; };
        if (page.activeTopics)
            Mobiquo.getLatestTopic(page.endpoint, start, start + page.pageSize - 1, onOk, onErr);
        else
            Mobiquo.getTopic(page.endpoint, page.forumId, start, start + page.pageSize - 1, onOk, onErr);
    }

    Component.onCompleted: loadMore()

    SilicaListView {
        anchors.fill: parent
        model: topicModel

        header: PageHeader {
            title: page.activeTopics ? qsTr("Aktivní témata") : page.forumName
            description: (!page.activeTopics && page.total) ? (page.total + qsTr(" témat")) : ""
        }

        PullDownMenu {
            MenuItem { text: qsTr("Nahoru"); onClicked: pageStack.pop() }
        }
        PushUpMenu {
            enabled: topicModel.count < page.total
            MenuItem { text: qsTr("Načíst další"); onClicked: page.loadMore() }
        }

        delegate: BackgroundItem {
            id: titem
            width: parent.width
            height: Theme.itemSizeMedium
            Column {
                anchors {
                    left: parent.left; leftMargin: Theme.horizontalPageMargin
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                MarqueeLabel {
                    width: parent.width
                    text: (model.sticky ? "📌 " : "") + model.title
                    active: titem.ListView.isCurrentItem || titem.highlighted
                    font.pixelSize: Theme.fontSizeSmall
                }
                Label {
                    width: parent.width
                    text: model.author + "  ·  " + model.replies + qsTr(" odp.") + "  ·  " + model.views + "×"
                    truncationMode: TruncationMode.Fade
                    color: Theme.secondaryColor
                    font.pixelSize: Theme.fontSizeExtraSmall
                }
            }
            onClicked: pageStack.push(Qt.resolvedUrl("ThreadPage.qml"),
                                      { endpoint: page.endpoint, topicId: model.tid,
                                        topicTitle: model.title, startAtLast: page.activeTopics })
        }

        ViewPlaceholder {
            enabled: !page.loading && topicModel.count === 0
            text: page.error ? qsTr("Chyba") : qsTr("Žádná témata")
            hintText: page.error
        }
        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading && topicModel.count === 0
    }
}
