import QtQuick 2.6
import Sailfish.Silica 1.0
import harbour.callrack 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    Installer { id: inst }
    property string appVersion: inst.installedVersion("harbour-callrack")

    // Open at the top: on the keypad the donate button would otherwise grab focus and
    // the flickable would scroll down to it. Keep focus on a dummy at the top, and pin
    // the scroll position whenever the page becomes active.
    onStatusChanged: if (status === PageStatus.Active) { flick.contentY = 0; focusTop.forceActiveFocus(); }

    SilicaFlickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge
        Component.onCompleted: { contentY = 0; focusTop.forceActiveFocus(); }

        Column {
            id: col
            width: page.width
            spacing: Theme.paddingMedium

            // Holds keypad focus at the top so the page does not jump to the donate button.
            Item { id: focusTop; width: 1; height: 1; focus: true }

            PageHeader { title: qsTr("About") }

            Label {
                x: Theme.horizontalPageMargin
                text: "CallRack"
                font.pixelSize: Theme.fontSizeExtraLarge
                color: Theme.highlightColor
            }
            Label {
                x: Theme.horizontalPageMargin
                visible: page.appVersion !== "" && page.appVersion !== "?"
                text: qsTr("Version ") + page.appVersion
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("CallRack is a homebrew app repository for the Commodore Callback 8020 (Sailfish OS) — a store client that browses the catalog and installs apps with one tap.")
            }

            SectionHeader { text: qsTr("Disclaimer") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.highlightColor
                text: qsTr("Installing anything from here is at your own risk! These are unofficial apps, not reviewed or endorsed by Commodore or Jolla. The author takes no responsibility for anything.")
            }

            SectionHeader { text: qsTr("Author") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                text: "Jan Heřman (72ka)"
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("YouTube channel:") + " Andrew Tesla"
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WrapAnywhere
                color: Theme.highlightColor
                textFormat: Text.StyledText
                text: "<a href=\"mailto:2hp@seznam.cz\">2hp@seznam.cz</a>"
                onLinkActivated: Qt.openUrlExternally(link)
            }

            SectionHeader { text: qsTr("Plans") }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("Apps from all creators will be added here over time.")
            }

            SectionHeader { text: qsTr("Support") }

            BackgroundItem {
                width: parent.width
                height: Theme.itemSizeMedium
                onClicked: Qt.openUrlExternally("https://paypal.me/andrewtesla")
                Row {
                    x: Theme.horizontalPageMargin
                    width: parent.width - 2 * Theme.horizontalPageMargin
                    height: parent.height
                    spacing: Theme.paddingMedium
                    Image {
                        width: Theme.iconSizeMedium; height: width
                        anchors.verticalCenter: parent.verticalCenter
                        fillMode: Image.PreserveAspectFit
                        source: Qt.resolvedUrl("../img/paypal.svg")
                        sourceSize.width: Theme.iconSizeMedium
                        sourceSize.height: Theme.iconSizeMedium
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Donate via PayPal")
                        color: parent.parent.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                }
            }
        }
        VerticalScrollDecorator {}
    }
}
