import QtQuick 2.6
import Sailfish.Silica 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        Column {
            id: col
            width: page.width
            spacing: Theme.paddingMedium

            PageHeader { title: qsTr("O aplikaci") }

            Label {
                x: Theme.horizontalPageMargin
                text: "OldComp"
                font.pixelSize: Theme.fontSizeExtraLarge
                color: Theme.highlightColor
            }
            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("Nativní klient fóra oldcomp.cz (phpBB/Tapatalk) pro Commodore Callback.")
            }

            SectionHeader { text: qsTr("Autor") }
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
                text: qsTr("YouTube kanál:") + " Andrew Tesla"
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

            SectionHeader { text: qsTr("Podpořit") }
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
                        text: qsTr("Přispět přes PayPal")
                        color: parent.parent.highlighted ? Theme.highlightColor : Theme.primaryColor
                    }
                }
            }
        }
        VerticalScrollDecorator {}
    }
}
