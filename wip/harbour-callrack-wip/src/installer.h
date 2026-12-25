#ifndef CALLRACK_INSTALLER_H
#define CALLRACK_INSTALLER_H

#include <QObject>
#include <QString>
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

    // Installed state, read from the app's system .desktop (readable from the
    // sandbox). Returns "" = not installed, "?" = installed but version unknown,
    // otherwise the installed version (from the X-CallRack-Version key that our
    // build injects).
    Q_INVOKABLE QString installedVersion(const QString &name);

    // Delete a file we downloaded (called after the installer has been dismissed).
    // For safety it only removes files inside the Downloads directory.
    Q_INVOKABLE void removeDownload(const QString &path);

    // Ask the privileged callrack-helper to uninstall a package. A sandboxed app
    // cannot remove packages itself, so we drop a request file in Downloads that the
    // helper watches; it only removes packages that are in the CallRack feed. Emits
    // removeFinished(). Does nothing useful if the helper is not installed.
    Q_INVOKABLE void requestRemove(const QString &pkg);

    // True if callrack-helper is installed (so removal can work).
    Q_INVOKABLE bool helperInstalled() { return !installedVersion(QStringLiteral("callrack-helper")).isEmpty(); }

signals:
    void downloadProgress(qint64 received, qint64 total);
    void readyToInstall(const QString &localPath);
    void failed(const QString &message);
    void removeFinished(bool ok, const QString &message);

private:
    QString downloadsDir() const;

    QNetworkAccessManager m_nam;
    QString m_lastPath;      // previous download, cleaned up on the next install
};

#endif
