#include "FileOperations.h"

#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QStorageInfo>
#include <QThread>

#include <cerrno>
#include <cstdio>
#include <cstring>
#include <memory>
#include <unistd.h>

namespace {

constexpr qint64 kChunkSize = 4 * 1024 * 1024;

QString systemError(int code)
{
    switch (code) {
    case EACCES:
    case EPERM:
        return QStringLiteral("no permission");
    case EROFS:
        return QStringLiteral("this drive is read-only");
    case ENOSPC:
        return QStringLiteral("the drive is full");
    default:
        return QString::fromLocal8Bit(std::strerror(code));
    }
}

}

FileOperations::FileOperations(QObject *parent)
    : QObject(parent)
{
}

FileOperations::~FileOperations()
{
    m_cancelled = true;
    if (m_thread) {
        m_thread->wait();
    }
}

QString FileOperations::menuPath() const
{
    return m_menuPath;
}

void FileOperations::setMenuPath(const QString &path)
{
    if (m_menuPath != path) {
        m_menuPath = path;
        emit menuPathChanged();
    }
}

QString FileOperations::pendingPath() const
{
    return m_pendingPath;
}

void FileOperations::setPendingPath(const QString &path)
{
    if (m_pendingPath != path) {
        m_pendingPath = path;
        emit pendingPathChanged();
    }
}

bool FileOperations::busy() const
{
    return m_thread != nullptr;
}

qreal FileOperations::progress() const
{
    return m_progress;
}

QString FileOperations::fileName(const QString &path) const
{
    return QFileInfo(path).fileName();
}

void FileOperations::movePendingTo(const QString &directory)
{
    if (busy() || m_pendingPath.isEmpty()) {
        return;
    }

    const QString source = m_pendingPath;
    const QString name = fileName(source);
    const QString target = QDir(directory).filePath(name);

    if (QFileInfo(source).absolutePath() == QDir(directory).absolutePath()) {
        emit message(QStringLiteral("The file is already in this folder"));
        return;
    }
    if (QFileInfo::exists(target) || QFileInfo(target).isSymLink()) {
        emit message(QStringLiteral("Not moved: this folder already has %1").arg(name));
        return;
    }

    if (::rename(QFile::encodeName(source).constData(), QFile::encodeName(target).constData()) == 0) {
        setPendingPath({});
        emit fileGone(source, target);
        emit filesChanged();
        emit message(QStringLiteral("Moved %1").arg(name));
        return;
    }
    if (errno != EXDEV) {
        emit message(QStringLiteral("Not moved: %1").arg(systemError(errno)));
        return;
    }

    const qint64 available = QStorageInfo(directory).bytesAvailable();
    if (available >= 0 && available < QFileInfo(source).size()) {
        emit message(QStringLiteral("Not moved: not enough free space here"));
        return;
    }

    startCopy(source, target);
}

void FileOperations::startCopy(const QString &source, const QString &target)
{
    m_cancelled = false;
    m_progress = 0;
    emit progressChanged();

    auto result = std::make_shared<CopyResult>();
    m_thread = QThread::create([this, source, target, result]() {
        *result = copyThenRemove(source, target, m_cancelled, [this](qreal progress) {
            QMetaObject::invokeMethod(this, [this, progress]() {
                m_progress = progress;
                emit progressChanged();
            }, Qt::QueuedConnection);
        });
    });
    connect(m_thread, &QThread::finished, this, [this, source, target, result]() {
        m_thread->deleteLater();
        m_thread = nullptr;
        emit busyChanged();

        const QString name = fileName(source);
        if (!result->error.isEmpty()) {
            emit message(QStringLiteral("Not moved: %1").arg(result->error));
            return;
        }

        setPendingPath({});
        if (!result->originalKept) {
            emit fileGone(source, target);
        }
        emit filesChanged();
        emit message(result->originalKept
            ? QStringLiteral("Copied %1, but the original could not be removed").arg(name)
            : QStringLiteral("Moved %1").arg(name));
    });
    m_thread->start();
    emit busyChanged();
}

FileOperations::CopyResult FileOperations::copyThenRemove(const QString &source, const QString &target,
                                                          const std::atomic_bool &cancelled,
                                                          const std::function<void(qreal)> &report)
{
    QFile in(source);
    if (!in.open(QIODevice::ReadOnly)) {
        return {in.errorString()};
    }

    // NewOnly: never writes over a file that is already there
    QFile out(target + QStringLiteral(".part"));
    if (!out.open(QIODevice::WriteOnly | QIODevice::NewOnly)) {
        return {out.errorString()};
    }

    const auto fail = [&out](const QString &error) {
        out.close();
        out.remove();
        return CopyResult {error};
    };

    const qint64 total = in.size();
    qint64 done = 0;
    int lastPercent = -1;
    QByteArray buffer(kChunkSize, Qt::Uninitialized);
    while (true) {
        if (cancelled) {
            return fail(QStringLiteral("cancelled"));
        }

        const qint64 count = in.read(buffer.data(), buffer.size());
        if (count < 0) {
            return fail(in.errorString());
        }
        if (count == 0) {
            break;
        }
        if (out.write(buffer.constData(), count) != count) {
            return fail(out.errorString());
        }

        done += count;
        const int percent = total > 0 ? int(done * 100 / total) : 100;
        if (percent != lastPercent) {
            lastPercent = percent;
            report(percent / 100.0);
        }
    }

    // The original may only go when the copy is really on the drive
    if (!out.flush() || ::fsync(out.handle()) != 0) {
        return fail(systemError(errno));
    }
    if (done != total || out.size() != total) {
        return fail(QStringLiteral("the copy is not complete"));
    }
    out.setFileTime(in.fileTime(QFileDevice::FileModificationTime), QFileDevice::FileModificationTime);
    out.close();
    in.close();

    // QFile::rename refuses to replace an existing file
    if (cancelled || !out.rename(target)) {
        return fail(cancelled ? QStringLiteral("cancelled") : out.errorString());
    }

    CopyResult result;
    result.originalKept = !QFile::remove(source);
    return result;
}

void FileOperations::moveToTrash(const QString &path)
{
    if (busy()) {
        return;
    }

    QFile file(path);
    if (!file.moveToTrash()) {
        emit message(QStringLiteral("Not deleted: the trash can't be used for this file"));
        return;
    }

    emit fileGone(path, {});
    emit filesChanged();
    emit message(QStringLiteral("Moved %1 to the trash").arg(fileName(path)));
}

void FileOperations::deleteForever(const QString &path)
{
    if (busy()) {
        return;
    }

    const QFileInfo info(path);
    if (info.isDir() && !info.isSymLink()) {
        return;
    }
    if (::unlink(QFile::encodeName(path).constData()) != 0) {
        emit message(QStringLiteral("Not deleted: %1").arg(systemError(errno)));
        return;
    }

    emit fileGone(path, {});
    emit filesChanged();
    emit message(QStringLiteral("Deleted %1").arg(fileName(path)));
}

void FileOperations::cancel()
{
    m_cancelled = true;
}
