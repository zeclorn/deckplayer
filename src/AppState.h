#pragma once

#include "FileBrowserModel.h"

#include <QObject>
#include <QSettings>

class AppState final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(FileBrowserModel *browserModel READ browserModel CONSTANT)
    Q_PROPERTY(bool playerVisible READ playerVisible NOTIFY playerVisibleChanged)
    Q_PROPERTY(QString currentMediaPath READ currentMediaPath NOTIFY currentMediaChanged)
    Q_PROPERTY(QString currentMediaTitle READ currentMediaTitle NOTIFY currentMediaChanged)
    Q_PROPERTY(qint64 playbackStartPositionMs READ playbackStartPositionMs NOTIFY currentMediaChanged)
    Q_PROPERTY(int playbackRequestId READ playbackRequestId NOTIFY currentMediaChanged)
    Q_PROPERTY(bool photoVisible READ photoVisible NOTIFY photoVisibleChanged)
    Q_PROPERTY(QString currentPhotoPath READ currentPhotoPath NOTIFY currentPhotoChanged)
    Q_PROPERTY(QString currentPhotoTitle READ currentPhotoTitle NOTIFY currentPhotoChanged)
    Q_PROPERTY(QString currentPhotoPosition READ currentPhotoPosition NOTIFY currentPhotoChanged)
    Q_PROPERTY(bool showHidden READ showHidden WRITE setShowHidden NOTIFY showHiddenChanged)

public:
    explicit AppState(QObject *parent = nullptr);

    FileBrowserModel *browserModel();
    bool playerVisible() const;
    QString currentMediaPath() const;
    QString currentMediaTitle() const;
    qint64 playbackStartPositionMs() const;
    int playbackRequestId() const;
    bool showHidden() const;
    bool photoVisible() const;
    QString currentPhotoPath() const;
    QString currentPhotoTitle() const;
    QString currentPhotoPosition() const;

    Q_INVOKABLE void openEntry(const QString &path, bool isDirectory, bool isPlayable);
    Q_INVOKABLE void goBack();
    Q_INVOKABLE void navigateUp();
    Q_INVOKABLE void closePlayer();
    Q_INVOKABLE void closePhoto();
    // Call before the file list is refreshed; newPath is empty when the file was deleted
    void handleFileGone(const QString &oldPath, const QString &newPath);
    // Opens the next (1) or previous (-1) photo or video of this folder
    Q_INVOKABLE bool openAdjacent(int delta);
    Q_INVOKABLE void savePlaybackPosition(const QString &path, qint64 positionMs);
    Q_INVOKABLE void clearPlaybackPosition(const QString &path);
    Q_INVOKABLE QString formatDuration(qint64 durationMs) const;

public slots:
    void setShowHidden(bool showHidden);

signals:
    void playerVisibleChanged();
    void currentMediaChanged();
    void showHiddenChanged();
    void photoVisibleChanged();
    void currentPhotoChanged();

private:
    void loadSettings();
    void persistSettings();
    void beginPlayback(const QString &path, qint64 startPositionMs);
    qint64 loadPlaybackPosition(const QString &path) const;
    QString positionSettingsKey(const QString &path) const;

    FileBrowserModel m_browserModel;
    QSettings m_settings;
    QString m_currentMediaPath;
    QString m_currentMediaTitle;
    qint64 m_playbackStartPositionMs = 0;
    int m_playbackRequestId = 0;
    bool m_playerVisible = false;
    QString m_currentPhotoPath;
    bool m_photoVisible = false;
};
