import QtQuick 2.6
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/mobiquo.js" as Mobiquo

Page {
    id: page
    allowedOrientations: Orientation.All

    property string endpoint: "https://www.oldcomp.cz/mobiquo/mobiquo.php"
    property bool loading: true
    property string error: ""
    property string loggedUser: ""

    onStatusChanged: if (status === PageStatus.Active) loggedUser = Mobiquo.session.user

    ConfigurationValue { id: cfgUser; key: "/apps/harbour-oldcomp/user"; defaultValue: "" }
    ConfigurationValue { id: cfgPass; key: "/apps/harbour-oldcomp/pass"; defaultValue: "" }

    ListModel { id: forumModel }

    function flatten(list, depth) {
        for (var i = 0; i < list.length; i++) {
            var f = list[i];
            forumModel.append({
                fid: String(f.forum_id),
                name: f.forum_name || "?",
                depth: depth,
                subOnly: f.sub_only === true || f.sub_only === 1
            });
            if (f.child && f.child.length) flatten(f.child, depth + 1);
        }
    }

    function reload() {
        loading = true; error = ""; forumModel.clear();
        Mobiquo.getForum(endpoint, function (list) {
            flatten(list, 0);
            loading = false;
        }, function (e) {
            error = e; loading = false;
        });
    }

    Component.onCompleted: {
        // saved login -> log in automatically, then load the forums
        if (Mobiquo.session.user === "" && cfgUser.value && cfgPass.value) {
            Mobiquo.login(page.endpoint, cfgUser.value, cfgPass.value,
                function (v) {
                    if (v && v.result) { Mobiquo.session.user = cfgUser.value; page.loggedUser = cfgUser.value; }
                    reload();
                },
                function (e) { reload(); });
        } else {
            reload();
        }
    }

    SilicaListView {
        anchors.fill: parent
        model: forumModel

        header: Column {
            width: page.width
            PageHeader { title: "OldComp" }
            BackgroundItem {
                id: activeItem
                width: parent.width
                Label {
                    anchors {
                        left: parent.left; leftMargin: Theme.horizontalPageMargin
                        right: parent.right; rightMargin: Theme.horizontalPageMargin
                        verticalCenter: parent.verticalCenter
                    }
                    text: qsTr("⚡ Aktivní témata")
                    color: activeItem.highlighted ? Theme.highlightColor : Theme.primaryColor
                    font.pixelSize: Theme.fontSizeMedium
                }
                onClicked: pageStack.push(Qt.resolvedUrl("TopicListPage.qml"),
                           { endpoint: page.endpoint, activeTopics: true })
            }
        }

        PullDownMenu {
            MenuItem {
                text: page.loggedUser ? qsTr("Odhlásit (%1)").arg(page.loggedUser) : qsTr("Přihlásit")
                onClicked: {
                    if (page.loggedUser) {
                        Mobiquo.logout(page.endpoint, function () {}, function () {});
                        Mobiquo.session.user = "";
                        page.loggedUser = "";
                        cfgUser.value = ""; cfgPass.value = "";
                    } else {
                        pageStack.push(Qt.resolvedUrl("LoginPage.qml"), { endpoint: page.endpoint });
                    }
                }
            }
            MenuItem { text: qsTr("Obnovit"); onClicked: page.reload() }
            MenuItem { text: qsTr("O aplikaci"); onClicked: pageStack.push(Qt.resolvedUrl("AboutPage.qml")) }
        }

        delegate: BackgroundItem {
            id: item
            width: parent.width
            height: model.subOnly ? Theme.itemSizeExtraSmall : Theme.itemSizeSmall
            enabled: !model.subOnly

            MarqueeLabel {
                anchors {
                    left: parent.left
                    leftMargin: Theme.horizontalPageMargin + model.depth * Theme.paddingLarge
                    right: parent.right; rightMargin: Theme.horizontalPageMargin
                    verticalCenter: parent.verticalCenter
                }
                text: model.name
                active: item.ListView.isCurrentItem || item.highlighted
                color: model.subOnly ? Theme.highlightColor
                                     : (item.highlighted ? Theme.highlightColor : Theme.primaryColor)
                font.pixelSize: model.subOnly ? Theme.fontSizeExtraSmall : Theme.fontSizeMedium
                font.bold: model.subOnly
            }

            onClicked: pageStack.push(Qt.resolvedUrl("TopicListPage.qml"),
                                      { endpoint: page.endpoint, forumId: model.fid, forumName: model.name })
        }

        ViewPlaceholder {
            enabled: !page.loading && forumModel.count === 0
            text: page.error ? qsTr("Chyba připojení") : qsTr("Prázdné")
            hintText: page.error
        }

        VerticalScrollDecorator {}
    }

    BusyIndicator {
        anchors.centerIn: parent
        size: BusyIndicatorSize.Large
        running: page.loading
    }
}
