#include "installer.h"

#include <QNetworkRequest>
#include <QNetworkReply>
#include <QCryptographicHash>
#include <QStandardPaths>
#include <QDir>
#include <QFile>
#include <QTextStream>
#include <QTimer>
#include <QUrl>

Installer::Installer(QObject *parent) : QObject(parent) {}

QString Installer::downloadsDir() const
{
    QString dir = QStandardPaths::writableLocation(QStandardPaths::DownloadLocation);
    if (dir.isEmpty())
        dir = QDir::homePath() + QStringLiteral("/Downloads");
    return dir;
}

void Installer::removeDownload(const QString &path)
{
    if (path.isEmpty())
        return;
    // only ever delete inside Downloads
    const QString dir = downloadsDir();
    if (!path.startsWith(dir + QStringLiteral("/")))
        return;
    QFile::remove(path);
    if (m_lastPath == path)
        m_lastPath.clear();
}

void Installer::installUrl(const QString &url, const QString &sha256)
{
    // housekeeping: drop the previous download before fetching a new one
    removeDownload(m_lastPath);

    QNetworkRequest req((QUrl(url)));
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("CallRack"));
    QNetworkReply *reply = m_nam.get(req);
    connect(reply, &QNetworkReply::downloadProgress, this, &Installer::downloadProgress);
    connect(reply, &QNetworkReply::finished, this, [this, reply, url, sha256]() {
        if (reply->error() != QNetworkReply::NoError) {
            emit failed(reply->errorString());
            reply->deleteLater();
            return;
        }
        const QByteArray data = reply->readAll();
        reply->deleteLater();

        // verify integrity when the catalog provides a checksum
        if (!sha256.isEmpty()) {
            const QString got = QString::fromLatin1(
                QCryptographicHash::hash(data, QCryptographicHash::Sha256).toHex());
            if (got.compare(sha256.trimmed(), Qt::CaseInsensitive) != 0) {
                emit failed(QStringLiteral("Checksum mismatch — download looks corrupted or tampered"));
                return;
            }
        }

        // save into Downloads so the system installer (another process) can read it
        QString dir = downloadsDir();
        QDir().mkpath(dir);
        QString name = QUrl(url).fileName();
        if (name.isEmpty())
            name = QStringLiteral("callrack-install.rpm");
        QString path = dir + QStringLiteral("/") + name;
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly)) {
            emit failed(QStringLiteral("Cannot save RPM"));
            return;
        }
        f.write(data);
        f.close();
        m_lastPath = path;
        emit readyToInstall(path);
    });
}

void Installer::requestRemove(const QString &pkg)
{
    if (pkg.isEmpty()) {
        emit removeFinished(false, QStringLiteral("No package"));
        return;
    }
    const QString spool = downloadsDir() + QStringLiteral("/.callrack");
    QDir().mkpath(spool);
    const QString reqPath = spool + QStringLiteral("/") + pkg + QStringLiteral(".remove");
    const QString resPath = spool + QStringLiteral("/") + pkg + QStringLiteral(".result");
    QFile::remove(resPath);
    QFile f(reqPath);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Text)) {
        emit removeFinished(false, QStringLiteral("Cannot write the request"));
        return;
    }
    {
        QTextStream out(&f);
        out << pkg << "\n";
    }
    f.close();

    // Poll for the helper's result file (it runs every couple of seconds).
    QTimer *t = new QTimer(this);
    auto elapsed = new int(0);
    t->setInterval(1000);
    connect(t, &QTimer::timeout, this, [this, t, elapsed, resPath, reqPath]() {
        QFile r(resPath);
        if (r.exists() && r.open(QIODevice::ReadOnly | QIODevice::Text)) {
            const QString line = QString::fromUtf8(r.readAll()).trimmed();
            r.close();
            QFile::remove(resPath);
            t->stop(); t->deleteLater(); delete elapsed;
            emit removeFinished(line == QStringLiteral("ok"),
                                line == QStringLiteral("ok") ? QString() : line);
            return;
        }
        if (++(*elapsed) >= 90) {
            QFile::remove(reqPath);
            t->stop(); t->deleteLater(); delete elapsed;
            emit removeFinished(false, QStringLiteral("No response — is “CallRack Helper” installed?"));
        }
    });
    t->start();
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
