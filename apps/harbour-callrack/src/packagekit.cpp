#include "packagekit.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusReply>
#include <QDBusObjectPath>
#include <QDBusMessage>
#include <QStringList>
#include <QNetworkRequest>
#include <QNetworkReply>
#include <QStandardPaths>
#include <QDir>
#include <QFile>
#include <QUrl>

static const QString PK_SERVICE = QStringLiteral("org.freedesktop.PackageKit");
static const QString PK_PATH    = QStringLiteral("/org/freedesktop/PackageKit");
static const QString PK_IFACE   = QStringLiteral("org.freedesktop.PackageKit");
static const QString TX_IFACE   = QStringLiteral("org.freedesktop.PackageKit.Transaction");

PackageKit::PackageKit(QObject *parent) : QObject(parent) {}

QString PackageKit::createTransaction()
{
    QDBusInterface pk(PK_SERVICE, PK_PATH, PK_IFACE, QDBusConnection::systemBus());
    QDBusReply<QDBusObjectPath> reply = pk.call(QStringLiteral("CreateTransaction"));
    if (!reply.isValid()) {
        emit finished(false, QStringLiteral("CreateTransaction: ") + reply.error().message());
        return QString();
    }
    const QString tpath = reply.value().path();
    QDBusConnection sys = QDBusConnection::systemBus();
    sys.connect(PK_SERVICE, tpath, TX_IFACE, QStringLiteral("Package"),
                this, SLOT(onPackage(uint,QString,QString)));
    sys.connect(PK_SERVICE, tpath, TX_IFACE, QStringLiteral("ErrorCode"),
                this, SLOT(onErrorCode(uint,QString)));
    sys.connect(PK_SERVICE, tpath, TX_IFACE, QStringLiteral("Finished"),
                this, SLOT(onFinished(uint,uint)));
    m_error.clear();
    return tpath;
}

void PackageKit::callTransaction(const QString &method, const QVariantList &args)
{
    const QString tpath = createTransaction();
    if (tpath.isEmpty())
        return;
    QDBusInterface tx(PK_SERVICE, tpath, TX_IFACE, QDBusConnection::systemBus());
    QDBusMessage msg = tx.callWithArgumentList(QDBus::Block, method, args);
    if (msg.type() == QDBusMessage::ErrorMessage)
        emit finished(false, method + QStringLiteral(": ") + msg.errorMessage());
}

void PackageKit::resolve(const QString &name)
{
    callTransaction(QStringLiteral("Resolve"),
                    QVariantList() << (quint64)0 << (QStringList() << name));
}

void PackageKit::removePackage(const QString &packageId)
{
    callTransaction(QStringLiteral("RemovePackages"),
                    QVariantList() << (quint64)0 << (QStringList() << packageId)
                                   << false << false);
}

void PackageKit::installLocalFile(const QString &path)
{
    callTransaction(QStringLiteral("InstallFiles"),
                    QVariantList() << (quint64)0 << (QStringList() << path));
}

void PackageKit::installUrl(const QString &url)
{
    QNetworkRequest req((QUrl(url)));
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("CallRack"));
    QNetworkReply *reply = m_nam.get(req);
    connect(reply, &QNetworkReply::downloadProgress, this, &PackageKit::downloadProgress);
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        if (reply->error() != QNetworkReply::NoError) {
            emit finished(false, QStringLiteral("Stažení selhalo: ") + reply->errorString());
            reply->deleteLater();
            return;
        }
        QString dir = QStandardPaths::writableLocation(QStandardPaths::CacheLocation);
        QDir().mkpath(dir);
        QString path = dir + QStringLiteral("/callrack-install.rpm");
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly)) {
            emit finished(false, QStringLiteral("Nelze uložit RPM"));
            reply->deleteLater();
            return;
        }
        f.write(reply->readAll());
        f.close();
        reply->deleteLater();
        installLocalFile(path);
    });
}

void PackageKit::onPackage(uint info, const QString &packageId, const QString &summary)
{
    emit packageFound((int)info, packageId, summary);
}

void PackageKit::onErrorCode(uint code, const QString &details)
{
    Q_UNUSED(code);
    m_error = details;
}

void PackageKit::onFinished(uint exit, uint runtime)
{
    Q_UNUSED(runtime);
    emit finished(exit == 1, m_error);   // 1 = PK_EXIT_ENUM_SUCCESS
}
