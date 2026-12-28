#pragma once

#include <QObject>
#include <QString>

#include <atomic>
#include <functional>

class QThread;

// Moves and deletes single files. Moves to another drive copy in the background,
// and the original is only removed after the copy is complete.
class FileOperations final : public QObject
{
    Q_OBJECT
    // The file that the menu is open for, empty when it is closed
    Q_PROPERTY(QString menuPath READ menuPath WRITE setMenuPath NOTIFY menuPathChanged)
    // The file that waits for a target folder
    Q_PROPERTY(QString pendingPath READ pendingPath WRITE setPendingPath NOTIFY pendingPathChanged)
    Q_PROPERTY(bool busy READ busy NOTIFY busyChanged)
    Q_PROPERTY(qreal progress READ progress NOTIFY progressChanged)

public:
    explicit FileOperations(QObject *parent = nullptr);
    ~FileOperations() override;

    QString menuPath() const;
    void setMenuPath(const QString &path);
    QString pendingPath() const;
    void setPendingPath(const QString &path);
    bool busy() const;
    qreal progress() const;

    Q_INVOKABLE void movePendingTo(const QString &directory);
    Q_INVOKABLE void moveToTrash(const QString &path);
    Q_INVOKABLE void deleteForever(const QString &path);
    Q_INVOKABLE void cancel();
    Q_INVOKABLE QString fileName(const QString &path) const;

signals:
    void menuPathChanged();
    void pendingPathChanged();
    void busyChanged();
    void progressChanged();
    void message(const QString &text);
    // newPath is empty when the file was deleted
    void fileGone(const QString &oldPath, const QString &newPath);
    void filesChanged();

private:
    struct CopyResult {
        QString error;
        bool originalKept = false;
    };

    static CopyResult copyThenRemove(const QString &source, const QString &target,
                                     const std::atomic_bool &cancelled,
                                     const std::function<void(qreal)> &report);
    void startCopy(const QString &source, const QString &target);

    QString m_menuPath;
    QString m_pendingPath;
    QThread *m_thread = nullptr;
    std::atomic_bool m_cancelled = false;
    qreal m_progress = 0;
};
