import QtQuick 2.6
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0

Page {
    id: page
    allowedOrientations: Orientation.All

    ConfigurationValue {
        id: cfgRisky
        key: "/apps/harbour-callrack/showRisky"
        defaultValue: false
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        Column {
            id: col
            width: page.width
            spacing: Theme.paddingMedium

            PageHeader { title: qsTr("Settings") }

            TextSwitch {
                text: qsTr("Show risky apps")
                description: qsTr("Reveal the “Risky” category: apps that need elevated privileges or change the system (install scripts, system files, or a disabled sandbox). Off by default — turn it on only if you know what you're doing, and install such apps only from a developer you trust.")
                checked: cfgRisky.value === true
                automaticCheck: false
                onClicked: cfgRisky.value = !(cfgRisky.value === true)
            }
        }
    }
}
