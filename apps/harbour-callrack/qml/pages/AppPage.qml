import QtQuick 2.6
import Sailfish.Silica 1.0
import Nemo.Configuration 1.0
import harbour.callrack 1.0
import ".."
import "../js/callrack.js" as CallRack

Page {
    id: page
    allowedOrientations: Orientation.All

    property string base
    property var app: ({})

    property bool busy: false
    property string status: ""
    property string rpmUrl: app.rpm ? CallRack.url(page.base, app.rpm) : ""
    property string pendingFile: ""   // downloaded file to delete once the installer closes
    property bool downloading: false  // a download is in progress (shows the progress bar)
    property real dlReceived: 0       // bytes fetched so far
    property real dlTotal: 0          // total bytes, 0 until the server says
    property var shotUrls: (app.screenshots || []).map(function (s) { return CallRack.url(page.base, s); })
    // Download size (the RPM plus any feed dependencies), for a heads-up before installing.
    property real dlBytes: CallRack.totalDownload(app)
    property string dlSizeText: CallRack.humanSize(page.dlBytes)

    // "" = not installed, "?" = installed (version unknown), else installed version
    property string installedVer: ""
    property string catalogVer: (app.version || "").split("-")[0]
    property bool isInstalled: installedVer !== ""
    property bool versionUnknown: isInstalled && installedVer === "?"
    property bool canUpdate: isInstalled && installedVer !== "?" && CallRack.isNewer(catalogVer, installedVer)
    // Uninstalling from inside CallRack needs the (optional) CallRack Helper.
    property bool helperAvailable: false
    property bool canUninstall: isInstalled && app.source !== "apk" && app.name !== "harbour-callrack"
    property bool hasDeps: !!(app.deps && app.deps.length > 0)
    property bool canRemoveDeps: false   // helper new enough (1.3+) to remove orphaned libraries
    property string detectDbg: ""        // diagnostic: detect-hint parse + which paths are visible

    // Versions the client has installed, for apps whose version it can't read back
    // (APKs, third-party RPMs without an X-CallRack-Version marker). One JSON map.
    ConfigurationValue {
        id: cfgVer
        key: "/apps/harbour-callrack/installedVersions"
        defaultValue: "{}"
    }

    function refresh() {
        var raw = app.name ? inst.installedVersion(app.name, app.detect, app.title, app.android) : "";
        // A real detected version wins; for "?" (installed, unreadable) use our record.
        installedVer = CallRack.effectiveVersion(raw, cfgVer.value, app.name);
        detectDbg = (app.name && app.detect) ? ("raw='" + raw + "'  " + inst.detectReport(app.detect)) : "";
        if (raw === "" && CallRack.rememberedVersion(cfgVer.value, app.name) !== "")
            cfgVer.value = CallRack.forgetInstalled(cfgVer.value, app.name);  // gone: drop stale record
        helperAvailable = inst.helperInstalled();
        var hv = inst.helperVersion();
        canRemoveDeps = (hv !== "" && hv !== "?" && CallRack.verCmp(hv, "1.3") >= 0);
    }

    ConfigurationValue {
        id: cfgFav
        key: "/apps/harbour-callrack/favorites"
        defaultValue: ""
    }
    // Hidden: off for everyone. Enable on a device to reveal the detect diagnostic:
    //   dconf write /apps/harbour-callrack/debug true
    ConfigurationValue {
        id: cfgDebug
        key: "/apps/harbour-callrack/debug"
        defaultValue: false
    }
    function favList() { return (cfgFav.value || "").split(",").filter(function (s) { return s !== ""; }); }
    property bool isFav: app.name ? favList().indexOf(app.name) >= 0 : false
    function toggleFav() {
        if (!app.name) return;
        var l = favList(); var i = l.indexOf(app.name);
        if (i >= 0) l.splice(i, 1); else l.push(app.name);
        cfgFav.value = l.join(",");
    }

    function startInstall() {
        page.busy = true;
        page.downloading = true;
        page.dlReceived = 0;
        page.dlTotal = 0;
        var deps = app.deps || [];
        if (deps.length > 0) {
            // Needs extra packages: install them together via the helper.
            if (!page.helperAvailable) {
                page.busy = false;
                page.downloading = false;
                page.status = qsTr("This app also needs %1 other package(s). Install “CallRack Helper” (in System) first, so they can be installed together.").arg(deps.length);
                return;
            }
            // An older helper doesn't understand the install request and would just
            // time out, so require 1.2+ and ask the user to update it instead.
            var hv = inst.helperVersion();
            if (hv !== "" && hv !== "?" && CallRack.verCmp(hv, "1.2") < 0) {
                page.busy = false;
                page.downloading = false;
                page.status = qsTr("Update “CallRack Helper” first — version 1.2 or newer is needed to install apps with dependencies.");
                return;
            }
            var items = [];
            for (var i = 0; i < deps.length; i++)
                items.push({ url: CallRack.url(page.base, deps[i].rpm), sha256: deps[i].sha256 || "" });
            items.push({ url: page.rpmUrl, sha256: app.sha256 || "" });  // the app last
            page.status = qsTr("Downloading…");
            page.rememberVersion();
            inst.installBundle(items, app.name);
        } else {
            page.status = qsTr("Downloading…");
            page.rememberVersion();
            inst.installUrl(page.rpmUrl, app.sha256 || "");
        }
    }

    // Record the version we're installing, so apps whose version can't be read back
    // still show one; refresh() only trusts it once the app is actually detected.
    function rememberVersion() {
        if (app.name && page.catalogVer)
            cfgVer.value = CallRack.rememberInstalled(cfgVer.value, app.name, page.catalogVer);
    }

    Installer {
        id: inst
        onDownloadProgress: {
            page.dlReceived = received;
            page.dlTotal = total;
        }
        onReadyToInstall: {
            page.busy = false;
            page.downloading = false;
            page.status = qsTr("Opening the installer…");
            page.pendingFile = localPath;
            Qt.openUrlExternally("file://" + localPath);
        }
        onFailed: {
            page.busy = false;
            page.downloading = false;
            page.status = qsTr("Error: ") + message;
        }
        onInstallProgress: page.status = qsTr("Downloading %1/%2…").arg(index).arg(count)
        onInstalling: {
            page.downloading = false;   // nothing more to download; the helper takes over
            page.status = qsTr("Installing… this can take a while.");
        }
        onBundleFinished: {
            page.busy = false;
            page.downloading = false;
            if (ok) { page.status = qsTr("Installed."); page.refresh(); }
            else page.status = qsTr("Could not install: ") + message;
        }
        onRemoveFinished: {
            page.busy = false;
            if (ok) { page.status = qsTr("Uninstalled."); page.refresh(); }
            else page.status = qsTr("Could not uninstall: ") + message;
        }
        onLaunchFailed: page.status = qsTr("Could not open the app: ") + message
    }

    Component.onCompleted: refresh()
    onStatusChanged: {
        if (status === PageStatus.Active) {
            refresh();                     // re-check after returning from the installer
            if (pendingFile !== "") {      // installer dismissed: clean up the download
                inst.removeDownload(pendingFile);
                pendingFile = "";
            }
        }
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: col.height + Theme.paddingLarge

        PullDownMenu {
            MenuItem {
                visible: page.canUninstall
                // Offer to take the app's libraries with it when it has some and the
                // helper is new enough to remove only the ones nothing else needs.
                text: (page.hasDeps && page.canRemoveDeps) ? qsTr("Uninstall (incl. libraries)")
                                                           : qsTr("Uninstall")
                onClicked: {
                    if (!page.helperAvailable) {
                        page.status = qsTr("Install “CallRack Helper” first to uninstall apps.");
                        return;
                    }
                    page.busy = true;
                    page.status = qsTr("Uninstalling…");
                    if (page.hasDeps && page.canRemoveDeps) {
                        var names = [];
                        for (var i = (app.deps.length - 1); i >= 0; i--)   // app's consumers first
                            if (app.deps[i].name) names.push(app.deps[i].name);
                        inst.requestRemoveBundle(app.name, names);
                    } else {
                        inst.requestRemove(app.name);   // app only (no deps, or older helper)
                    }
                }
            }
            MenuItem {
                text: page.isFav ? qsTr("Remove from favorites") : qsTr("Add to favorites")
                onClicked: page.toggleFav()
            }
        }

        Column {
            id: col
            width: page.width
            spacing: Theme.paddingMedium

            PageHeader { title: app.title || "" }

            Row {
                x: Theme.horizontalPageMargin
                spacing: Theme.paddingLarge
                Item {
                    width: Theme.iconSizeLarge; height: width
                    Image {
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectFit
                        source: app.icon ? CallRack.url(page.base, app.icon) : ""
                        visible: !!app.icon
                    }
                    // No publisher icon yet: stand in with the category's line icon.
                    TintIcon {
                        anchors.fill: parent
                        visible: !app.icon
                        src: Style.icon(app.category)
                        tint: Theme.highlightColor
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Label { text: app.title || ""; font.pixelSize: Theme.fontSizeLarge }
                    Label {
                        text: qsTr("Version ") + (app.version || "") + "  ·  " + (app.arch || "")
                        color: Theme.secondaryColor; font.pixelSize: Theme.fontSizeExtraSmall
                    }
                    Label {
                        text: app.source === "apk" ? qsTr("Android app (App Support)") : qsTr("Sailfish app")
                        color: app.source === "apk" ? "#8bc34a" : Theme.secondaryColor
                        font.pixelSize: Theme.fontSizeExtraSmall
                    }
                }
            }

            Label {
                // Diagnostic, hidden behind the debug dconf flag (off for everyone by default).
                visible: cfgDebug.value && page.detectDbg !== "" && !page.isInstalled
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WrapAnywhere
                font.pixelSize: Theme.fontSizeExtraSmall; font.family: "monospace"
                color: Theme.secondaryHighlightColor
                text: page.detectDbg
            }

            Label {
                visible: !!app.author
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeSmall
                text: qsTr("Author: ") + (app.author || "")
            }
            Label {
                visible: !!(app.requires && app.requires.length > 0)
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Requires: ") + (app.requires ? app.requires.join(", ") : "")
            }

            Label {
                visible: page.versionUnknown
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.fontSizeSmall
                font.bold: true
                color: Theme.highlightColor
                text: qsTr("Installed, but I can't tell its version — tap Install to be sure you have the latest.")
            }

            Column {
                visible: app.category === "Risky"
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * Theme.horizontalPageMargin
                spacing: Theme.paddingSmall
                Label {
                    width: parent.width; wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeSmall; font.bold: true
                    color: "#ff5722"
                    text: qsTr("⚠ Risky app")
                }
                Label {
                    width: parent.width; wrapMode: Text.WordWrap
                    font.pixelSize: Theme.fontSizeExtraSmall
                    color: Theme.secondaryHighlightColor
                    text: qsTr("This app needs elevated privileges or changes the system (install scripts, system files, or a disabled sandbox). Install it only if you trust the developer.")
                }
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingMedium

                Button {
                    visible: !page.isInstalled || page.versionUnknown
                    enabled: !page.busy && page.rpmUrl !== ""
                    text: page.busy ? qsTr("Downloading…") : qsTr("Install")
                    onClicked: page.startInstall()
                }
                Button {
                    visible: page.isInstalled && !page.versionUnknown && !page.canUpdate
                    enabled: false
                    text: qsTr("Installed")
                }
                Button {
                    visible: page.canUpdate
                    enabled: !page.busy && page.rpmUrl !== ""
                    text: page.busy ? qsTr("Downloading…") : qsTr("Update")
                    onClicked: page.startInstall()
                }
                // Launch the installed app (not CallRack itself).
                Button {
                    visible: page.isInstalled && app.name !== "harbour-callrack"
                    enabled: !page.busy
                    text: qsTr("Open")
                    onClicked: inst.launch(app.name, app.detect, app.title, app.android)
                }
            }

            // A heads-up about how much will be downloaded, shown while an install or
            // update is still pending (not once the app is up to date).
            Label {
                visible: page.dlSizeText !== "" && (!page.isInstalled || page.versionUnknown || page.canUpdate)
                anchors.horizontalCenter: parent.horizontalCenter
                font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("Download: %1").arg(page.dlSizeText)
                      + (page.hasDeps ? qsTr(" (incl. %1 extra package(s))").arg(app.deps.length) : "")
            }

            ProgressBar {
                visible: page.downloading
                width: parent.width
                indeterminate: page.dlTotal <= 0
                minimumValue: 0
                maximumValue: page.dlTotal > 0 ? page.dlTotal : 1
                value: page.dlReceived
                label: qsTr("Downloading…")
                valueText: page.dlTotal > 0
                    ? (page.dlReceived / 1048576).toFixed(1) + " / " + (page.dlTotal / 1048576).toFixed(1) + qsTr(" MB")
                    : (page.dlReceived / 1048576).toFixed(1) + qsTr(" MB")
            }

            Label {
                visible: app.source !== "apk" && app.name !== "harbour-callrack" && !page.helperAvailable
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.highlightColor
                text: page.isInstalled
                    ? qsTr("To uninstall this app from here, install “CallRack Helper” (in System).")
                    : qsTr("Tip: install “CallRack Helper” to be able to uninstall apps you get here.")
            }

            Label {
                visible: page.status !== ""
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor; text: page.status
            }

            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: qsTr("After the download, confirm the installation in the system dialog. It requires “untrusted software” enabled in Settings. To remove an app, long-press it on the home screen.")
            }

            // screenshots: swipe horizontally through all of them
            SilicaListView {
                visible: !!(app.screenshots && app.screenshots.length > 0)
                width: page.width
                height: visible ? Math.round(page.height * 0.42) : 0
                leftMargin: Theme.horizontalPageMargin
                rightMargin: Theme.horizontalPageMargin
                orientation: ListView.Horizontal
                spacing: Theme.paddingMedium
                clip: true
                model: app.screenshots || []
                delegate: Image {
                    height: ListView.view.height
                    width: height * 0.75
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    source: CallRack.url(page.base, modelData)
                    MouseArea {
                        anchors.fill: parent
                        onClicked: pageStack.push(Qt.resolvedUrl("FullscreenImage.qml"),
                                   { shots: page.shotUrls, index: index })
                    }
                }
            }

            SectionHeader { text: qsTr("Description") }
            Label {
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeSmall
                text: app.description || app.summary || ""
            }

            SectionHeader { visible: !!app.changelog; text: qsTr("What's new") }
            Label {
                visible: !!app.changelog
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WordWrap; font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.secondaryColor
                text: app.changelog || ""
            }
            Label {
                visible: !!app.homepage
                x: Theme.horizontalPageMargin; width: parent.width - 2 * Theme.horizontalPageMargin
                wrapMode: Text.WrapAnywhere; font.pixelSize: Theme.fontSizeExtraSmall
                color: Theme.highlightColor; textFormat: Text.StyledText
                text: "<a href='" + (app.homepage || "") + "'>" + (app.homepage || "") + "</a>"
                onLinkActivated: Qt.openUrlExternally(link)
            }
        }
        VerticalScrollDecorator {}
    }
}
