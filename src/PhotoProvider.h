#pragma once

#include <QImage>
#include <QQuickAsyncImageProvider>
#include <QThreadPool>

// Loads photos in the background: image://photo/<percent-encoded path>
// Fujifilm RAF files are shown through the JPEG that the camera stored in them.
class PhotoProvider final : public QQuickAsyncImageProvider
{
public:
    PhotoProvider();
    ~PhotoProvider() override;

    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requestedSize) override;

    static QImage load(const QString &path, const QSize &requestedSize, QString *error = nullptr);

private:
    QThreadPool m_pool;
};
