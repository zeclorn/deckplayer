#include "AppState.h"
#include "ControllerInput.h"
#include "FileOperations.h"
#include "MpvVideoItem.h"
#include "PhotoProvider.h"

#include <clocale>
#include <QGuiApplication>
#include <QLocale>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QSGRendererInterface>
#include <QUrl>
#include <QByteArray>
#include <qqml.h>

#ifdef DECKPLAYER_SELFTEST
#include <QTimer>

static void runSelfTest(QQmlApplicationEngine &engine, ControllerInput &input)
{
    auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
    auto *steps = new QStringList(qEnvironmentVariable("DECKPLAYER_SCRIPT").split(u' ', Qt::SkipEmptyParts));
    auto *timer = new QTimer(&engine);
    timer->setSingleShot(true);
    QObject::connect(timer, &QTimer::timeout, &engine, [=, &input]() {
        if (steps->isEmpty()) {
            QCoreApplication::quit();
            return;
        }
        const QString step = steps->takeFirst();
        int wait = 60;
        if (step.startsWith(u"wait:")) {
            wait = step.mid(5).toInt();
        } else if (step.startsWith(u"stick:")) {
            input.setRightStick(step.mid(6).section(u',', 0, 0).toDouble(), step.mid(6).section(u',', 1, 1).toDouble());
        } else if (step.startsWith(u"shot:")) {
            window->grabWindow().save(step.mid(5));
            const auto items = window->findChildren<MpvVideoItem *>();
            for (const auto *item : items) {
                qInfo().noquote() << step.mid(5).section(u'/', -1) << "pos" << item->positionMs() << "dur" << item->durationMs()
                                  << "paused" << item->paused() << "hwdec" << item->hardwareDecoder() << "file" << item->mediaPath().section(u'/', -1);
            }
        } else {
            const int repeats = step.section(u'*', 1, 1).toInt();
            input.emitAction(step.section(u'*', 0, 0), repeats);
        }
        timer->start(wait);
    });
    timer->start(1200);
}
#endif

int main(int argc, char *argv[])
{
    qputenv("LC_NUMERIC", QByteArrayLiteral("C"));
    std::setlocale(LC_ALL, "");
    std::setlocale(LC_NUMERIC, "C");
    QLocale::setDefault(QLocale::c());

    // EGL is needed to show hardware-decoded video without copying it
    if (qEnvironmentVariableIsEmpty("QT_XCB_GL_INTEGRATION")) {
        qputenv("QT_XCB_GL_INTEGRATION", QByteArrayLiteral("xcb_egl"));
    }

    // In a Flatpak the data folder is private to the app, so deleted files would
    // end up in a trash that nothing else can show. Use the user's own one.
    if (qEnvironmentVariableIsSet("FLATPAK_ID")) {
        const QByteArray hostData = qgetenv("HOST_XDG_DATA_HOME");
        qputenv("XDG_DATA_HOME", hostData.isEmpty() ? qgetenv("HOME") + "/.local/share" : hostData);
    }

    QGuiApplication app(argc, argv);
    app.setOrganizationName(QStringLiteral("deckplayer"));
    app.setApplicationName(QStringLiteral("deckplayer"));

    QQuickWindow::setGraphicsApi(QSGRendererInterface::OpenGL);

    qmlRegisterType<MpvVideoItem>("DeckPlayer", 1, 0, "MpvVideoItem");

    AppState appState;
    qmlRegisterSingletonInstance("DeckPlayer", 1, 0, "AppState", &appState);

    ControllerInput controllerInput;
    qmlRegisterSingletonInstance("DeckPlayer", 1, 0, "ControllerInput", &controllerInput);

    FileOperations fileOperations;
    qmlRegisterSingletonInstance("DeckPlayer", 1, 0, "FileOps", &fileOperations);
    QObject::connect(&fileOperations, &FileOperations::fileGone, &appState, &AppState::handleFileGone);
    QObject::connect(&fileOperations, &FileOperations::filesChanged,
                     appState.browserModel(), &FileBrowserModel::refresh);

    QQmlApplicationEngine engine;
    engine.addImageProvider(QStringLiteral("photo"), new PhotoProvider);

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        []() { QCoreApplication::exit(-1); },
        Qt::QueuedConnection);
    engine.loadFromModule("DeckPlayer", "Main");

#ifdef DECKPLAYER_SELFTEST
    runSelfTest(engine, controllerInput);
#endif

    return app.exec();
}
