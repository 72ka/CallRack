#include "installer.h"

#include <QNetworkRequest>
#include <QNetworkReply>
#include <QStandardPaths>
#include <QDir>
#include <QFile>
#include <QTextStream>
#include <QUrl>

Installer::Installer(QObject *parent) : QObject(parent) {}

void Installer::installUrl(const QString &url)
{
    QNetworkRequest req((QUrl(url)));
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("CallRack"));
    QNetworkReply *reply = m_nam.get(req);
    connect(reply, &QNetworkReply::downloadProgress, this, &Installer::downloadProgress);
    connect(reply, &QNetworkReply::finished, this, [this, reply, url]() {
        if (reply->error() != QNetworkReply::NoError) {
            emit failed(reply->errorString());
            reply->deleteLater();
            return;
        }
        // save into Downloads so the system installer (another process) can read it
        QString dir = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
        if (dir.isEmpty())
            dir = QDir::homePath() + QStringLiteral("/Downloads");
        QDir().mkpath(dir);
        QString name = QUrl(url).fileName();
        if (name.isEmpty())
            name = QStringLiteral("callrack-install.rpm");
        QString path = dir + QStringLiteral("/") + name;
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly)) {
            emit failed(QStringLiteral("Cannot save RPM"));
            reply->deleteLater();
            return;
        }
        f.write(reply->readAll());
        f.close();
        reply->deleteLater();
        emit readyToInstall(path);
    });
}

QString Installer::installedVersion(const QString &name)
{
    const QString desktop = QStringLiteral("/usr/share/applications/") + name + QStringLiteral(".desktop");
    if (!QFile::exists(desktop)) {
        // not installed, unless its files are present without a .desktop
        if (QFile::exists(QStringLiteral("/usr/bin/") + name) ||
            QFile::exists(QStringLiteral("/usr/share/") + name))
            return QStringLiteral("?");
        return QString();
    }
    QFile f(desktop);
    if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        const QString key = QStringLiteral("X-CallRack-Version=");
        QTextStream in(&f);
        while (!in.atEnd()) {
            const QString line = in.readLine();
            if (line.startsWith(key))
                return line.mid(key.length()).trimmed();
        }
    }
    return QStringLiteral("?");   // installed, version unknown
}
