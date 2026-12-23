import QtQuick 2.0
import Sailfish.Silica 1.0
import org.nemomobile.lipstick 0.1

import es.jaumesingla 1.0

Page {
    id: searchPage
    property string searchString

    // On every open/resume: clear the field, reset the filter, and be ready to
    // type a fresh search.
    function activateFocus(){
        searchField.text = ""
        debounce.stop()
        filterModel.setFilter("")
        searchField.forceActiveFocus()
    }

    Timer {
        id: timeout
        interval: 1000
        running: false
        onTriggered: activateFocus()
    }

    // Debounce the filter: wait until typing settles. On a hardware keypad each
    // multi-tap (e.g. "2" ×3 = "c") must cycle within the IME timeout; filtering
    // on every keystroke relayouts the list and commits the half-typed letter
    // early, so the next tap started a new character instead of cycling.
    Timer {
        id: debounce
        interval: 550
        onTriggered: filterModel.setFilter(searchField.text)
    }

    onStatusChanged: {
        if (status === PageStatus.Active){
            activateFocus()
        }
    }

    // Whenever the app becomes active again (after launching or switching to an
    // app), put the focus back into the search field.
    Connections {
        target: Qt.application
        onStateChanged: {
            if (Qt.application.state === Qt.ApplicationActive && searchPage.status === PageStatus.Active)
                activateFocus()
        }
    }

    CoverActionList {
        id: coverAction

        CoverAction {
            iconSource: "image://theme/icon-cover-search"
            onTriggered: {
                const pageOnStack = pageStack.find(function (p) {
                    return p === searchPage
                })
                pageStack.pop(pageOnStack, PageStackAction.Immediate)
                __silica_applicationwindow_instance.activate()
                activateFocus()
            }
        }

    }

    // The search field lives OUTSIDE the list, so re-filtering never relayouts
    // or steals focus from it (the other half of the multi-tap bug).
    Column {
        id: top
        width: searchPage.width
        z: 1

        SearchField {
            id: searchField
            width: parent.width
            focus: true
            placeholderText: qsTr("Search")
            onTextChanged: debounce.restart()
        }
    }

    SilicaListView {
        id: view

        anchors { top: top.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true

        PullDownMenu {
            MenuItem {
                text: qsTr("About Quick Launch")
                onClicked: pageStack.push(Qt.resolvedUrl("About.qml"))
            }
        }

        model: AppListFilterModel {
            id: filterModel

            sourceModel: AppListModel{
                id: appDb
            }
        }

        currentIndex: -1

        delegate: ListItem {
            id: delegate

            width: parent.width
            contentHeight: Theme.itemSizeLarge

            onClicked: function (){
                launcher.launchApplication()
                __silica_applicationwindow_instance.deactivate()
                timeout.restart()
            }

            LauncherItem {
                id: launcher
                filePath: path
            }

            Row {
                width: parent.width - 2 * x
                x: Theme.horizontalPageMargin
                height: parent.height
                anchors.verticalCenter: parent.verticalCenter
                Image {
                    id: appIcon

                    height: parent.height - 2 * Theme.paddingSmall
                    width: parent.height - 2 * Theme.paddingSmall
                    anchors.verticalCenter: parent.verticalCenter

                    source: icon
                }
                Item {
                    id: spacer

                    width:Theme.paddingMedium
                    height:1

                }
                Column{
                    id: data

                    width: parent.width - appIcon.width

                    anchors.verticalCenter: appIcon.verticalCenter

                    Label{
                        id: text
                        width: parent.width
                        elide: Text.ElideRight
                        text: name
                        color: pressed ? Theme.secondaryHighlightColor:Theme.highlightColor
                        font.pixelSize: Theme.fontSizeMedium
                    }
                }
            }
        }

        VerticalScrollDecorator {}
    }

}
