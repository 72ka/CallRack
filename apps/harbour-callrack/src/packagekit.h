#ifndef CALLRACK_PACKAGEKIT_H
#define CALLRACK_PACKAGEKIT_H

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QNetworkAccessManager>

// Wrapper over PackageKit (org.freedesktop.PackageKit) via QtDBus.
// Installing as a normal user (no root) works when the device has "untrusted
// software" enabled: the app downloads the RPM and hands it to PackageKit via
// InstallFiles (same as tapping a downloaded RPM). It does NOT add any repository.
class PackageKit : public QObject
{
    Q_OBJECT
public:
    explicit PackageKit(QObject *parent = nullptr);

    // query the installed state of a package (emits packageFound with info=1 for installed)
    Q_INVOKABLE void resolve(const QString &name);
    // download the RPM from url and install/upgrade it (InstallFiles)
    Q_INVOKABLE void installUrl(const QString &url);
    // remove an installed package by package-id (from resolve)
    Q_INVOKABLE void removePackage(const QString &packageId);

signals:
    void packageFound(int info, const QString &packageId, const QString &summary);
    void downloadProgress(qint64 received, qint64 total);
    void finished(bool success, const QString &message);

private slots:
    void onPackage(uint info, const QString &packageId, const QString &summary);
    void onErrorCode(uint code, const QString &details);
    void onFinished(uint exit, uint runtime);

private:
    QString createTransaction();
    void callTransaction(const QString &method, const QVariantList &args);
    void installLocalFile(const QString &path);

    QNetworkAccessManager m_nam;
    QString m_error;
};

#endif
