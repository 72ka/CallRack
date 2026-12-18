import QtQuick 2.6
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import "../js/mobiquo.js" as Mobiquo

Page {
    id: page
    allowedOrientations: Orientation.All

    property string endpoint
    property bool busy: false
    property string error: ""

    ConfigurationValue { id: cfgUser; key: "/apps/harbour-oldcomp/user"; defaultValue: "" }
    ConfigurationValue { id: cfgPass; key: "/apps/harbour-oldcomp/pass"; defaultValue: "" }

    Component.onCompleted: {
        // prefill the saved credentials
        if (cfgUser.value) userField.text = cfgUser.value;
        if (cfgPass.value) passField.text = cfgPass.value;
    }

    function doLogin() {
        if (!userField.text || !passField.text) return;
        page.busy = true; page.error = "";
        Mobiquo.login(page.endpoint, userField.text, passField.text,
            function (v) {
                page.busy = false;
                if (v && v.result) {
                    Mobiquo.session.user = userField.text;
                    if (rememberSwitch.checked) {
                        cfgUser.value = userField.text;
                        cfgPass.value = passField.text;
                    } else {
                        cfgUser.value = ""; cfgPass.value = "";
                    }
                    pageStack.pop();
                } else {
                    page.error = (v && v.result_text) ? v.result_text : qsTr("Přihlášení selhalo");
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

            PageHeader { title: qsTr("Přihlášení") }

            TextField {
                id: userField
                width: parent.width
                label: qsTr("Uživatelské jméno")
                placeholderText: qsTr("Uživatelské jméno")
            }
            TextField {
                id: passField
                width: parent.width
                label: qsTr("Heslo")
                placeholderText: qsTr("Heslo")
                echoMode: showSwitch.checked ? TextInput.Normal : TextInput.Password
            }

            TextSwitch {
                id: showSwitch
                text: qsTr("Zobrazit heslo")
            }
            TextSwitch {
                id: rememberSwitch
                text: qsTr("Zůstat přihlášený")
                checked: true
                description: qsTr("Uloží přihlášení do zařízení a příště přihlásí automaticky.")
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.busy ? qsTr("Přihlašuji…") : qsTr("Přihlásit")
                enabled: !page.busy && userField.text.length > 0 && passField.text.length > 0
                onClicked: page.doLogin()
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
