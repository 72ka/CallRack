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

    // download the RPM from url; emits readyToInstall(path) or failed(msg)
    Q_INVOKABLE void installUrl(const QString &url);

    // Installed state, read from the app's system .desktop (readable from the
    // sandbox). Returns "" = not installed, "?" = installed but version unknown,
    // otherwise the installed version (from the X-CallRack-Version key that our
    // build injects).
    Q_INVOKABLE QString installedVersion(const QString &name);

signals:
    void downloadProgress(qint64 received, qint64 total);
    void readyToInstall(const QString &localPath);
    void failed(const QString &message);

private:
    QNetworkAccessManager m_nam;
};

#endif
