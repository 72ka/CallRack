#ifndef CALLRACK_INSTALLER_H
#define CALLRACK_INSTALLER_H

#include <QObject>
#include <QString>
#include <QVariant>
#include <QNetworkAccessManager>

// Downloads an RPM into the user's Downloads folder and hands it to the system
// package installer (via QML Qt.openUrlExternally on the emitted path). A
// sandboxed harbour app cannot talk to PackageKit on the system bus directly,
// so we reuse the same flow as tapping a downloaded RPM. The device must have
// "untrusted software" enabled.
class Installer : public QObject
{
    Q_OBJECT
public:
    explicit Installer(QObject *parent = nullptr);

    // download the RPM from url; emits readyToInstall(path) or failed(msg).
    // If sha256 is given, the download is verified against it before install.
    Q_INVOKABLE void installUrl(const QString &url, const QString &sha256 = QString());

    // Install an app together with the feed packages it depends on. `items` is an
    // ordered list of {url, sha256} maps, dependencies first and the app last. All
    // are downloaded (and checksum-verified), then installed in one go by the
    // privileged helper (pkcon install-local), which resolves the dependencies
    // among them. Emits installProgress() while downloading, installing() once the
    // helper takes over, and bundleFinished() at the end. Needs CallRack Helper.
    Q_INVOKABLE void installBundle(const QVariantList &items, const QString &key);

    // Installed state, read from files the sandbox can see. Returns "" = not
    // installed, "?" = installed but version unknown, otherwise the installed
    // version (from the X-CallRack-Version key that our build injects).
    //
    // Order of checks: (1) the catalog's optional "detect" hint — a list of
    // absolute paths/globs the app leaves on disk, for headless helpers and
    // other apps under non-standard paths; (2) the name-based guess
    // (/usr/share/applications/<name>.desktop, /usr/bin/<name>, /usr/share/<name>);
    // (3) the Android launchers. Android App Support installs an APK as an
    // apkd_launcher_*.desktop in ~/.local/share/applications (never
    // <name>.desktop) whose Exec= line carries a stable app id (e.g.
    // app.callback.lights); we match `apkId` against it, falling back to the
    // display name `title`. All of detect/title/apkId are optional; omitting
    // them keeps the plain name-based behaviour.
    Q_INVOKABLE QString installedVersion(const QString &name, const QVariant &detect = QVariant(),
                                         const QString &title = QString(),
                                         const QString &apkId = QString());

    // Diagnostic: what the "detect" hints parse to and which paths the (sandboxed) app can
    // actually see. Surfaced on the app page to pin down why something isn't recognised.
    Q_INVOKABLE QString detectReport(const QVariant &detect) const;

    // Launch an already-installed app. We find its launcher .desktop (the same way
    // installedVersion() finds it: name-based, the catalog "detect" hints, or an
    // Android apkd launcher), read its Exec= line and start it detached. This needs
    // the app to be able to spawn another process, so CallRack itself runs with
    // Sandboxing=Disabled. Emits launchFailed() if the app can't be located or started.
    Q_INVOKABLE void launch(const QString &name, const QVariant &detect = QVariant(),
                            const QString &title = QString(), const QString &apkId = QString());

    // Delete a file we downloaded (called after the installer has been dismissed).
    // For safety it only removes files inside the Downloads directory.
    Q_INVOKABLE void removeDownload(const QString &path);

    // Ask the privileged callrack-helper to uninstall a package. A sandboxed app
    // cannot remove packages itself, so we drop a request file in Downloads that the
    // helper watches; it only removes packages that are in the CallRack feed. Emits
    // removeFinished(). Does nothing useful if the helper is not installed.
    Q_INVOKABLE void requestRemove(const QString &pkg);

    // Uninstall `app` and then its feed dependencies `deps` (in removal order). The
    // helper drops any dependency that is still needed by something else, so shared
    // libraries survive. Reports via removeFinished(). Needs CallRack Helper 1.3+.
    Q_INVOKABLE void requestRemoveBundle(const QString &app, const QStringList &deps);

    // True if callrack-helper is installed (so install-with-deps and removal can work).
    // Its binary lives in /usr/libexec (which the name-based guess doesn't check), so
    // look for the files it actually installs.
    Q_INVOKABLE bool helperInstalled()
    {
        QVariantList where;
        where << QStringLiteral("/usr/libexec/callrack-helper")
              << QStringLiteral("/usr/lib/systemd/system/callrack-helper.service")
              << QStringLiteral("/usr/share/applications/callrack-helper.desktop");
        return !installedVersion(QStringLiteral("callrack-helper"), where).isEmpty();
    }

    // The installed helper's version: "" if not installed, "?" if installed but the
    // version can't be read, otherwise e.g. "1.2". Used to require a new enough helper
    // before a dependency install (older helpers ignore the request and time out).
    Q_INVOKABLE QString helperVersion();

signals:
    void downloadProgress(qint64 received, qint64 total);
    void readyToInstall(const QString &localPath);
    void failed(const QString &message);
    void removeFinished(bool ok, const QString &message);
    void installProgress(int index, int count); // downloading file `index` of `count`
    void installing();                           // downloads done, helper now installing
    void bundleFinished(bool ok, const QString &message);
    void launchFailed(const QString &message);   // couldn't open an installed app

private:
    QString downloadsDir() const;
    // Try the catalog's "detect" hints. Returns the version ("?" if installed but
    // the version is unknown), or a null QString when no hint is present or matches.
    QString detectByHints(const QVariant &detect) const;
    // Look for an installed Android (APK) launcher: one whose Exec= contains
    // `apkId` (preferred, reliable) or, failing that, whose display name equals
    // `title`. Returns "?" if found, or "" if not (or both hints are empty).
    QString apkdInstalled(const QString &apkId, const QString &title) const;

    void fetchNext();        // download the next bundle item, or hand over to the helper
    void requestInstall();   // ask the helper to install the downloaded bundle
    // The launcher .desktop to start for an installed app, or "" if none is found.
    QString launchDesktop(const QString &name, const QVariant &detect,
                          const QString &title, const QString &apkId) const;

    QNetworkAccessManager m_nam;
    QString m_lastPath;      // previous download, cleaned up on the next install

    // installBundle() state: the queue of files to fetch, and where they landed.
    QStringList m_bundleUrls;
    QStringList m_bundleSha;
    QStringList m_bundlePaths;
    int m_bundleIndex = 0;
    QString m_bundleKey;
};

#endif
