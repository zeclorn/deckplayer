#pragma once

#include <QObject>
#include <QElapsedTimer>
#include <QTimer>

#include <SDL.h>

#include <array>

class ControllerInput final : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool available READ available NOTIFY availableChanged)
    Q_PROPERTY(QString controllerName READ controllerName NOTIFY controllerNameChanged)
    // 0 for a fresh press, 1, 2, 3... while a direction or trigger is held
    Q_PROPERTY(int repeatCount READ repeatCount NOTIFY actionPressed)
    // Right stick, -1..1 with the dead zone removed
    Q_PROPERTY(qreal rightX READ rightX NOTIFY rightStickChanged)
    Q_PROPERTY(qreal rightY READ rightY NOTIFY rightStickChanged)

public:
    enum class Direction {
        Up = 0,
        Down,
        Left,
        Right,
        LeftTrigger,
        RightTrigger,
        Count
    };

    explicit ControllerInput(QObject *parent = nullptr);
    ~ControllerInput() override;

    bool available() const;
    QString controllerName() const;
    int repeatCount() const;
    qreal rightX() const;
    qreal rightY() const;

signals:
    void availableChanged();
    void controllerNameChanged();
    void actionPressed(const QString &action);
    void rightStickChanged();

#ifdef DECKPLAYER_SELFTEST
public:
#else
private:
#endif
    void openInitialControllers();
    void openController(int deviceIndex);
    void closeController(SDL_JoystickID instanceId);
    void pollEvents();
    void handleControllerButton(const SDL_ControllerButtonEvent &event);
    void handleControllerAxis(const SDL_ControllerAxisEvent &event);
    void setDirectionPressed(Direction direction, bool pressed);
    void repeatHeldDirections();
    void emitAction(QString action, int repeatCount = 0);
    void setRightStick(qreal x, qreal y);
    void updateControllerState();

    QTimer m_pollTimer;
    QElapsedTimer m_repeatClock;
    std::array<bool, static_cast<int>(Direction::Count)> m_directionPressed = {};
    std::array<qint64, static_cast<int>(Direction::Count)> m_nextRepeatMs = {};
    std::array<int, static_cast<int>(Direction::Count)> m_repeatCounts = {};
    int m_repeatCount = 0;
    qreal m_rightX = 0;
    qreal m_rightY = 0;
    SDL_GameController *m_controller = nullptr;
    SDL_JoystickID m_controllerInstanceId = -1;
    QString m_controllerName;
    bool m_sdlReady = false;
};
