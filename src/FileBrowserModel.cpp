#include "FileBrowserModel.h"

#include <algorithm>
#include <QCollator>
#include <QFileInfo>
#include <QSet>
#include <QStringList>

namespace {

const QSet<QString> &videoExtensions()
{
    static const QSet<QString> extensions {
        QStringLiteral("mp4"), QStringLiteral("m4v"), QStringLiteral("mkv"), QStringLiteral("avi"),
        QStringLiteral("mov"), QStringLiteral("webm"), QStringLiteral("mpeg"), QStringLiteral("mpg"),
        QStringLiteral("ts"), QStringLiteral("m2ts"), QStringLiteral("wmv"), QStringLiteral("flv")
    };
    return extensions;
}

const QSet<QString> &photoExtensions()
{
    static const QSet<QString> extensions {
        QStringLiteral("jpg"), QStringLiteral("jpeg"), QStringLiteral("png"), QStringLiteral("webp"),
        QStringLiteral("gif"), QStringLiteral("bmp"), QStringLiteral("tif"), QStringLiteral("tiff"),
        QStringLiteral("heic"), QStringLiteral("heif"), QStringLiteral("avif"), QStringLiteral("jxl")
    };
    return extensions;
}

}

FileBrowserModel::FileBrowserModel(QObject *parent)
    : QAbstractListModel(parent)
{
}

int FileBrowserModel::rowCount(const QModelIndex &parent) const
{
    if (parent.isValid()) {
        return 0;
    }

    return m_entries.size();
}

QVariant FileBrowserModel::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() < 0 || index.row() >= m_entries.size()) {
        return {};
    }

    const Entry &entry = m_entries.at(index.row());
    switch (role) {
    case NameRole:
        return entry.name;
    case PathRole:
        return entry.path;
    case DirectoryRole:
        return entry.isDirectory;
    case PlayableRole:
        return entry.isPlayable;
    case HiddenRole:
        return entry.isHidden;
    case KindRole:
        return entry.kind;
    default:
        return {};
    }
}

QHash<int, QByteArray> FileBrowserModel::roleNames() const
{
    return {
        {NameRole, "name"},
        {PathRole, "path"},
        {DirectoryRole, "isDirectory"},
        {PlayableRole, "isPlayable"},
        {HiddenRole, "isHidden"},
        {KindRole, "kind"}
    };
}

QString FileBrowserModel::currentPath() const
{
    return m_currentPath;
}

bool FileBrowserModel::showHidden() const
{
    return m_showHidden;
}

bool FileBrowserModel::canGoUp() const
{
    return !m_currentPath.isEmpty() && QDir(m_currentPath).cdUp();
}

void FileBrowserModel::setCurrentPath(const QString &path)
{
    QFileInfo info(path);
    if (!info.exists() || !info.isDir()) {
        return;
    }

    const QString normalized = QDir(path).absolutePath();
    if (normalized == m_currentPath) {
        return;
    }

    m_currentPath = normalized;
    reload();
    emit currentPathChanged();
}

void FileBrowserModel::setShowHidden(bool showHidden)
{
    if (m_showHidden == showHidden) {
        return;
    }

    m_showHidden = showHidden;
    reload();
    emit showHiddenChanged();
}

void FileBrowserModel::goUp()
{
    QDir dir(m_currentPath);
    if (!dir.cdUp()) {
        return;
    }

    setCurrentPath(dir.absolutePath());
}

void FileBrowserModel::refresh()
{
    emit aboutToRefresh();
    reload();
    emit refreshed();
}

void FileBrowserModel::reload()
{
    beginResetModel();
    m_entries.clear();

    if (!m_currentPath.isEmpty()) {
        QDir dir(m_currentPath);
        QDir::Filters filters = QDir::AllDirs | QDir::Files | QDir::NoDotAndDotDot | QDir::Readable;
        if (m_showHidden) {
            filters |= QDir::Hidden;
        }

        const QFileInfoList fileInfos = dir.entryInfoList(filters, QDir::NoSort);
        m_entries.reserve(fileInfos.size());
        for (const QFileInfo &info : fileInfos) {
            const bool hidden = info.fileName().startsWith('.');
            if (hidden && !m_showHidden) {
                continue;
            }

            Entry entry;
            entry.name = info.fileName();
            entry.path = info.absoluteFilePath();
            entry.isDirectory = info.isDir();
            entry.kind = entry.isDirectory ? QString() : mediaKind(entry.path);
            entry.isPlayable = !entry.kind.isEmpty();
            entry.isHidden = hidden;

            if (entry.isDirectory || entry.isPlayable) {
                m_entries.push_back(entry);
            }
        }

        std::sort(m_entries.begin(), m_entries.end(), entryLessThan);
    }

    endResetModel();
}

int FileBrowserModel::indexOfPath(const QString &path) const
{
    for (int row = 0; row < m_entries.size(); ++row) {
        if (m_entries.at(row).path == path) {
            return row;
        }
    }
    return -1;
}

QString FileBrowserModel::mediaKind(const QString &path)
{
    const QString extension = QFileInfo(path).suffix().toLower();
    if (videoExtensions().contains(extension)) {
        return QStringLiteral("video");
    }
    if (photoExtensions().contains(extension)) {
        return QStringLiteral("photo");
    }
    if (extension == QLatin1String("raf")) {
        return QStringLiteral("raw");
    }
    return {};
}

QStringList FileBrowserModel::siblings(const QString &path) const
{
    const bool video = mediaKind(path) == QLatin1String("video");
    QStringList paths;
    for (const Entry &entry : m_entries) {
        if (entry.isPlayable && (entry.kind == QLatin1String("video")) == video) {
            paths.append(entry.path);
        }
    }
    return paths;
}

bool FileBrowserModel::entryLessThan(const Entry &left, const Entry &right)
{
    if (left.isDirectory != right.isDirectory) {
        return left.isDirectory;
    }

    static thread_local QCollator collator;
    collator.setNumericMode(true);
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    return collator.compare(left.name, right.name) < 0;
}
