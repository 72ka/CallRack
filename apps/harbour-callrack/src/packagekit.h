#ifndef CALLRACK_PACKAGEKIT_H
#define CALLRACK_PACKAGEKIT_H

#include <QObject>
#include <QString>
#include <QVariantList>
#include <QNetworkAccessManager>

// Obal nad PackageKit (org.freedesktop.PackageKit) přes QtDBus.
// Instalace běžnému uživateli (bez rootu) funguje, když má zařízení povolené
// "neověřené zdroje": appka si RPM stáhne a předá ho PackageKitu přes InstallFiles
// (stejné jako ťuknout na stažené RPM). NEpřidává žádný repozitář.
class PackageKit : public QObject
{
    Q_OBJECT
public:
    explicit PackageKit(QObject *parent = nullptr);

    // zjistí nainstalovaný stav balíku (emituje packageFound s info=1 pro installed)
    Q_INVOKABLE void resolve(const QString &name);
    // stáhne RPM z url a nainstaluje/aktualizuje ho (InstallFiles)
    Q_INVOKABLE void installUrl(const QString &url);
    // odebere nainstalovaný balík podle package-id (z resolve)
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
