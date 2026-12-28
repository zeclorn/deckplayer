#include "PhotoProvider.h"

#include <QBuffer>
#include <QFile>
#include <QFileInfo>
#include <QImageReader>
#include <QRunnable>
#include <QUrl>
#include <QtEndian>

#include <atomic>
#include <memory>

namespace {

struct Result {
    std::atomic_bool cancelled = false;
};

class PhotoResponse final : public QQuickImageResponse
{
public:
    explicit PhotoResponse(std::shared_ptr<Result> state)
        : m_state(std::move(state))
    {
    }

    QQuickTextureFactory *textureFactory() const override
    {
        return QQuickTextureFactory::textureFactoryForImage(m_image);
    }

    QString errorString() const override { return m_error; }

    void cancel() override { m_state->cancelled = true; }

    void finish(const QImage &image, const QString &error)
    {
        m_image = image;
        m_error = error;
        emit finished();
    }

private:
    std::shared_ptr<Result> m_state;
    QImage m_image;
    QString m_error;
};

// RAF header: magic at 0, big-endian offset and length of the JPEG at 84 and 88.
QByteArray embeddedRafJpeg(const QString &path)
{
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        return {};
    }

    const QByteArray header = file.read(92);
    if (header.size() < 92 || !header.startsWith("FUJIFILMCCD-RAW")) {
        return {};
    }

    const quint32 offset = qFromBigEndian<quint32>(header.constData() + 84);
    const quint32 length = qFromBigEndian<quint32>(header.constData() + 88);
    if (length == 0 || qint64(offset) + length > file.size() || !file.seek(offset)) {
        return {};
    }

    return file.read(length);
}

}

PhotoProvider::PhotoProvider()
{
    QImageReader::setAllocationLimit(1024);
    m_pool.setMaxThreadCount(3);
}

PhotoProvider::~PhotoProvider()
{
    m_pool.clear();
    m_pool.waitForDone();
}

QImage PhotoProvider::load(const QString &path, const QSize &requestedSize, QString *error)
{
    QByteArray jpeg;
    QBuffer buffer;
    QImageReader reader;

    if (QFileInfo(path).suffix().compare(QLatin1String("raf"), Qt::CaseInsensitive) == 0) {
        jpeg = embeddedRafJpeg(path);
    }

    if (!jpeg.isEmpty()) {
        buffer.setData(jpeg);
        buffer.open(QIODevice::ReadOnly);
        reader.setDevice(&buffer);
    } else {
        reader.setFileName(path);
    }

    reader.setAutoTransform(true);

    const QSize size = reader.size();
    if (size.isValid() && requestedSize.width() > 0 && requestedSize.height() > 0) {
        const bool swapped = reader.transformation() & QImageIOHandler::TransformationRotate90;
        const QSize bounds = swapped ? requestedSize.transposed() : requestedSize;
        const QSize scaled = size.scaled(bounds, Qt::KeepAspectRatio);
        if (scaled.width() < size.width()) {
            reader.setScaledSize(scaled.expandedTo(QSize(1, 1)));
        }
    }

    const QImage image = reader.read();
    if (image.isNull() && error) {
        *error = reader.errorString();
    }
    return image;
}

QQuickImageResponse *PhotoProvider::requestImageResponse(const QString &id, const QSize &requestedSize)
{
    auto state = std::make_shared<Result>();
    auto *response = new PhotoResponse(state);
    const QString path = QUrl::fromPercentEncoding(id.toUtf8());

    m_pool.start(QRunnable::create([response, state, path, requestedSize]() {
        QImage image;
        QString error;
        if (!state->cancelled) {
            image = load(path, requestedSize, &error);
        }
        response->finish(image, error);
    }));

    return response;
}
