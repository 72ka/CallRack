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
#include <QJSValue>
#include <QProcess>
#include <QRegExp>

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

QString Installer::helperVersion()
{
    // The helper ships a .desktop with an X-CallRack-Version marker; read it.
    const QString v = installedVersion(QStringLiteral("callrack-helper"));
    if (!v.isEmpty())
        return v;                          // a version, or "?" if the marker was missing
    return helperInstalled() ? QStringLiteral("?") : QString();
}

void Installer::installBundle(const QVariantList &items, const QString &key)
{
    m_bundleUrls.clear();
    m_bundleSha.clear();
    m_bundlePaths.clear();
    for (const QVariant &v : items) {
        const QVariantMap m = v.toMap();
        const QString url = m.value(QStringLiteral("url")).toString();
        if (url.isEmpty())
            continue;
        m_bundleUrls << url;
        m_bundleSha << m.value(QStringLiteral("sha256")).toString();
    }
    m_bundleKey = key;
    m_bundleIndex = 0;
    if (m_bundleUrls.isEmpty()) {
        emit bundleFinished(false, QStringLiteral("Nothing to install"));
        return;
    }
    fetchNext();
}

void Installer::fetchNext()
{
    if (m_bundleIndex >= m_bundleUrls.size()) {
        requestInstall();
        return;
    }
    emit installProgress(m_bundleIndex + 1, m_bundleUrls.size());
    const QString url = m_bundleUrls.at(m_bundleIndex);
    const QString sha = m_bundleSha.at(m_bundleIndex);
    QNetworkRequest req((QUrl(url)));
    req.setAttribute(QNetworkRequest::FollowRedirectsAttribute, true);
    req.setHeader(QNetworkRequest::UserAgentHeader, QStringLiteral("CallRack"));
    QNetworkReply *reply = m_nam.get(req);
    connect(reply, &QNetworkReply::downloadProgress, this, &Installer::downloadProgress);
    connect(reply, &QNetworkReply::finished, this, [this, reply, url, sha]() {
        if (reply->error() != QNetworkReply::NoError) {
            emit bundleFinished(false, reply->errorString());
            reply->deleteLater();
            return;
        }
        const QByteArray data = reply->readAll();
        reply->deleteLater();
        if (!sha.isEmpty()) {
            const QString got = QString::fromLatin1(
                QCryptographicHash::hash(data, QCryptographicHash::Sha256).toHex());
            if (got.compare(sha.trimmed(), Qt::CaseInsensitive) != 0) {
                emit bundleFinished(false, QStringLiteral("Checksum mismatch — a download looks corrupted or tampered"));
                return;
            }
        }
        const QString dir = downloadsDir();
        QDir().mkpath(dir);
        QString name = QUrl(url).fileName();
        if (name.isEmpty())
            name = QStringLiteral("callrack-%1.rpm").arg(m_bundleIndex);
        const QString path = dir + QStringLiteral("/") + name;
        QFile f(path);
        if (!f.open(QIODevice::WriteOnly)) {
            emit bundleFinished(false, QStringLiteral("Cannot save RPM"));
            return;
        }
        f.write(data);
        f.close();
        m_bundlePaths << path;
        ++m_bundleIndex;
        fetchNext();
    });
}

void Installer::requestInstall()
{
    emit installing();
    const QString spool = downloadsDir() + QStringLiteral("/.callrack");
    QDir().mkpath(spool);
    const QString reqPath = spool + QStringLiteral("/") + m_bundleKey + QStringLiteral(".install");
    const QString resPath = spool + QStringLiteral("/") + m_bundleKey + QStringLiteral(".result");
    QFile::remove(resPath);
    QFile f(reqPath);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Text)) {
        emit bundleFinished(false, QStringLiteral("Cannot write the request"));
        return;
    }
    {
        QTextStream out(&f);
        for (const QString &p : m_bundlePaths) // dependencies first, the app last
            out << p << "\n";
    }
    f.close();

    // Poll for the helper's result (pkcon install can take a while).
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
            for (const QString &p : m_bundlePaths) // tidy up the downloads
                removeDownload(p);
            m_bundlePaths.clear();
            emit bundleFinished(line == QStringLiteral("ok"),
                                line == QStringLiteral("ok") ? QString() : line);
            return;
        }
        if (++(*elapsed) >= 600) {
            QFile::remove(reqPath);
            t->stop(); t->deleteLater(); delete elapsed;
            emit bundleFinished(false, QStringLiteral("No response — is “CallRack Helper” installed and up to date?"));
        }
    });
    t->start();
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

void Installer::requestRemoveBundle(const QString &app, const QStringList &deps)
{
    if (app.isEmpty()) {
        emit removeFinished(false, QStringLiteral("No package"));
        return;
    }
    const QString spool = downloadsDir() + QStringLiteral("/.callrack");
    QDir().mkpath(spool);
    const QString reqPath = spool + QStringLiteral("/") + app + QStringLiteral(".uninstall");
    const QString resPath = spool + QStringLiteral("/") + app + QStringLiteral(".result");
    QFile::remove(resPath);
    QFile f(reqPath);
    if (!f.open(QIODevice::WriteOnly | QIODevice::Text)) {
        emit removeFinished(false, QStringLiteral("Cannot write the request"));
        return;
    }
    {
        QTextStream out(&f);
        out << app << "\n";                 // the app first, then its dependencies
        for (const QString &d : deps)
            if (!d.isEmpty())
                out << d << "\n";
    }
    f.close();

    // Poll for the helper's result (removing several packages can take a little while).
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
        if (++(*elapsed) >= 300) {
            QFile::remove(reqPath);
            t->stop(); t->deleteLater(); delete elapsed;
            emit removeFinished(false, QStringLiteral("No response — is “CallRack Helper” installed and up to date?"));
        }
    });
    t->start();
}

namespace {
// The X-CallRack-Version our build writes into the .desktop, or "?" if the file
// exists but carries no such key (installed, version unknown).
QString versionFromDesktop(const QString &path)
{
    QFile f(path);
    if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        const QString key = QStringLiteral("X-CallRack-Version=");
        QTextStream in(&f);
        while (!in.atEnd()) {
            const QString line = in.readLine();
            if (line.startsWith(key))
                return line.mid(key.length()).trimmed();
        }
    }
    return QStringLiteral("?");
}

// A detect hint is a single path or a list of them.
QStringList asList(const QVariant &v)
{
    if (!v.isValid())
        return {};
    // The catalog's "detect" is a JS array from QML. It usually arrives as a QVariantList,
    // but can be wrapped in a QJSValue — in which case the old QVariant::List check missed
    // it and detection via "detect" silently found nothing. Unwrap the QJSValue too.
    QVariant val = v;
    if (val.userType() == qMetaTypeId<QJSValue>())
        val = val.value<QJSValue>().toVariant();
    QStringList out;
    for (const QVariant &e : val.toList())   // empty for a scalar; the list for a list
        if (!e.toString().isEmpty())
            out << e.toString();
    if (out.isEmpty()) {                      // a single path given as a plain string
        const QString s = val.toString();
        if (!s.isEmpty())
            out << s;
    }
    return out;
}

// The first absolute path matching `pattern` (a plain path, or a glob whose only
// wildcard is in the last component, e.g. apkd_launcher_com.foo.*.desktop), or "".
QString firstExisting(const QString &pattern)
{
    if (!pattern.startsWith(QLatin1Char('/')))
        return QString();
    if (!pattern.contains(QLatin1Char('*')) && !pattern.contains(QLatin1Char('?')))
        return QFile::exists(pattern) ? pattern : QString();
    const int slash = pattern.lastIndexOf(QLatin1Char('/'));
    QDir dir(pattern.left(slash));
    const QStringList hits = dir.entryList(QStringList{pattern.mid(slash + 1)}, QDir::Files);
    return hits.isEmpty() ? QString() : dir.absoluteFilePath(hits.first());
}
} // namespace

QString Installer::detectByHints(const QVariant &detect) const
{
    // "detect" is a list of absolute paths/globs the app leaves on disk. Any one
    // that exists means it is installed. A matched .desktop may carry our version;
    // anything else (a binary, an apkd launcher) only tells us "installed".
    for (const QString &pattern : asList(detect)) {
        const QString match = firstExisting(pattern);
        if (!match.isEmpty())
            return match.endsWith(QLatin1String(".desktop")) ? versionFromDesktop(match)
                                                             : QStringLiteral("?");
    }
    return QString();                     // no hint, or none matched
}

QString Installer::detectReport(const QVariant &detect) const
{
    const QStringList pats = asList(detect);
    if (pats.isEmpty())
        return QStringLiteral("detect: (none parsed)");
    QStringList parts;
    for (const QString &p : pats)
        parts << p + (firstExisting(p).isEmpty() ? QStringLiteral("  ✗") : QStringLiteral("  ✓"));
    return QStringLiteral("detect:\n") + parts.join(QLatin1Char('\n'));
}

QString Installer::apkdInstalled(const QString &apkId, const QString &title) const
{
    const QString id = apkId.trimmed();
    const QString want = title.trimmed();
    if (id.isEmpty() && want.isEmpty())
        return QString();
    // Android App Support writes the launchers into the user's own applications
    // directory (~/.local/share/applications), not the system one, so look in
    // every standard location. The Exec= line holds a stable id (preferred); the
    // display name is a weaker fallback (an author may name the app anything).
    for (const QString &base : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
        QDir dir(base);
        const QStringList files =
            dir.entryList(QStringList{QStringLiteral("apkd_launcher_*.desktop")}, QDir::Files);
        for (const QString &fn : files) {
            QFile f(dir.absoluteFilePath(fn));
            if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
                continue;
            QTextStream in(&f);
            while (!in.atEnd()) {
                const QString line = in.readLine();
                if (!id.isEmpty() && line.startsWith(QLatin1String("Exec=")) && line.contains(id))
                    return QStringLiteral("?");       // installed; APKs carry no version here
                // The base "Name=" only, not localized "Name[xx]=" variants.
                if (!want.isEmpty() && line.startsWith(QLatin1String("Name="))
                    && line.mid(5).trimmed().compare(want, Qt::CaseInsensitive) == 0)
                    return QStringLiteral("?");
            }
        }
    }
    return QString();
}

QString Installer::launchDesktop(const QString &name, const QVariant &detect,
                                 const QString &title, const QString &apkId) const
{
    // 1) the usual system launcher, named after the package
    const QString sys = QStringLiteral("/usr/share/applications/") + name + QStringLiteral(".desktop");
    if (QFile::exists(sys))
        return sys;
    // 2) a catalog "detect" hint that points at a .desktop (non-standard paths)
    for (const QString &pattern : asList(detect)) {
        const QString match = firstExisting(pattern);
        if (!match.isEmpty() && match.endsWith(QLatin1String(".desktop")))
            return match;
    }
    // 3) an Android (APK) app: its apkd launcher, matched by Exec id or display name
    const QString id = apkId.trimmed();
    const QString want = title.trimmed();
    if (!id.isEmpty() || !want.isEmpty()) {
        for (const QString &base : QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation)) {
            QDir dir(base);
            const QStringList files =
                dir.entryList(QStringList{QStringLiteral("apkd_launcher_*.desktop")}, QDir::Files);
            for (const QString &fn : files) {
                const QString path = dir.absoluteFilePath(fn);
                QFile f(path);
                if (!f.open(QIODevice::ReadOnly | QIODevice::Text))
                    continue;
                QTextStream in(&f);
                while (!in.atEnd()) {
                    const QString line = in.readLine();
                    if (!id.isEmpty() && line.startsWith(QLatin1String("Exec=")) && line.contains(id))
                        return path;
                    if (!want.isEmpty() && line.startsWith(QLatin1String("Name="))
                        && line.mid(5).trimmed().compare(want, Qt::CaseInsensitive) == 0)
                        return path;
                }
            }
        }
    }
    return QString();
}

void Installer::launch(const QString &name, const QVariant &detect, const QString &title,
                       const QString &apkId)
{
    const QString desktop = launchDesktop(name, detect, title, apkId);
    if (desktop.isEmpty()) {
        emit launchFailed(QStringLiteral("Can't find this app's launcher."));
        return;
    }
    // Read the Exec= line from the .desktop and run it. This mirrors how the home
    // screen starts the app (and how the QuickPad launcher does it).
    QString exec;
    QFile f(desktop);
    if (f.open(QIODevice::ReadOnly | QIODevice::Text)) {
        QTextStream in(&f);
        while (!in.atEnd()) {
            const QString line = in.readLine();
            if (line.startsWith(QLatin1String("Exec="))) {
                exec = line.mid(5).trimmed();
                break;
            }
        }
    }
    if (exec.isEmpty()) {
        emit launchFailed(QStringLiteral("The app's launcher has no command to run."));
        return;
    }
    // Strip Desktop Entry field codes (%f %F %u %U %i %c %k …); %% becomes a literal %.
    exec.replace(QStringLiteral("%%"), QStringLiteral("\x01"));
    exec.remove(QRegExp(QStringLiteral("%[a-zA-Z]")));
    exec.replace(QStringLiteral("\x01"), QStringLiteral("%"));
    exec = exec.simplified();
    if (exec.isEmpty() || !QProcess::startDetached(exec))
        emit launchFailed(QStringLiteral("Could not start the app."));
}

QString Installer::installedVersion(const QString &name, const QVariant &detect, const QString &title,
                                    const QString &apkId)
{
    // Catalog hints first: they exist precisely for apps the name-based guess
    // below misses (e.g. a headless helper). A match is authoritative.
    const QString hinted = detectByHints(detect);
    if (!hinted.isNull())
        return hinted;

    const QString desktop = QStringLiteral("/usr/share/applications/") + name + QStringLiteral(".desktop");
    if (QFile::exists(desktop))
        return versionFromDesktop(desktop);
    // Files present without a launcher .desktop.
    if (QFile::exists(QStringLiteral("/usr/bin/") + name) ||
        QFile::exists(QStringLiteral("/usr/share/") + name))
        return QStringLiteral("?");
    // Last resort: an Android app's launcher is named after its package, not
    // <name>; match it by the Exec id (or display name).
    return apkdInstalled(apkId, title);
}
