#include "traycontroller.h"

#include <QAction>
#include <QCoreApplication>
#include <QGuiApplication>
#include <QIcon>
#include <QMenu>
#include <QPainter>
#include <QPixmap>
#include <QSignalBlocker>
#include <QSystemTrayIcon>

#ifdef Q_OS_WIN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#endif

namespace {
constexpr int kHotkeyPlayPauseId = 0xA101;
constexpr int kHotkeyNextTrackId = 0xA102;
constexpr int kHotkeyPrevTrackId = 0xA103;
constexpr int kHotkeyLyricsToggleId = 0xA104;
constexpr qint64 kMediaDebounceMs = 180;
}

TrayController::TrayController(QObject *parent, bool enableGlobalHotkeys)
    : QObject(parent)
{
    const bool isOffscreen = QGuiApplication::platformName().contains(QStringLiteral("offscreen"), Qt::CaseInsensitive);
    m_trayAvailable = !isOffscreen && QSystemTrayIcon::isSystemTrayAvailable();
    if (m_trayAvailable) {
        setupNativeTray();
    }
    if (enableGlobalHotkeys && !isOffscreen) {
        registerGlobalMediaHotkeys();
    }
}

TrayController::~TrayController()
{
    unregisterGlobalMediaHotkeys();
    if (m_trayIcon) {
        m_trayIcon->hide();
    }
    delete m_trayMenu;
    m_trayMenu = nullptr;
}

void TrayController::setupNativeTray()
{
    QIcon trayIcon(QStringLiteral(":/Icon/vinyl.png"));
    if (trayIcon.isNull()) {
        QPixmap fallback(64, 64);
        fallback.fill(Qt::transparent);
        QPainter p(&fallback);
        p.setRenderHint(QPainter::Antialiasing, true);
        p.setBrush(QColor("#0f172a"));
        p.setPen(QPen(QColor("#38bdf8"), 4));
        p.drawEllipse(6, 6, 52, 52);
        p.setBrush(QColor("#38bdf8"));
        p.setPen(Qt::NoPen);
        p.drawEllipse(26, 26, 12, 12);
        trayIcon = QIcon(fallback);
    }

    m_trayMenu = new QMenu();
    m_trackHeaderAction = m_trayMenu->addAction(QStringLiteral("AURALIS — Ready"));
    m_trackHeaderAction->setEnabled(false);
    m_trayMenu->addSeparator();

    m_playPauseAction = m_trayMenu->addAction(QStringLiteral("Play"));
    connect(m_playPauseAction, &QAction::triggered, this, &TrayController::playPauseRequested);

    QAction *prevAct = m_trayMenu->addAction(QStringLiteral("Previous Track"));
    connect(prevAct, &QAction::triggered, this, &TrayController::prevTrackRequested);

    QAction *nextAct = m_trayMenu->addAction(QStringLiteral("Next Track"));
    connect(nextAct, &QAction::triggered, this, &TrayController::nextTrackRequested);

    m_trayMenu->addSeparator();

    QAction *showAct = m_trayMenu->addAction(QStringLiteral("Show / Hide Player"));
    connect(showAct, &QAction::triggered, this, &TrayController::toggleMainWindowRequested);

    m_miniDockAction = m_trayMenu->addAction(QStringLiteral("Floating Mini Dock"));
    m_miniDockAction->setCheckable(true);
    m_miniDockAction->setChecked(m_miniDockVisible);
    connect(m_miniDockAction, &QAction::toggled, this, [this](bool checked) {
        if (m_miniDockVisible != checked) {
            m_miniDockVisible = checked;
            emit miniDockVisibleChanged();
        }
        emit miniDockToggledRequested(checked);
    });

    m_desktopLyricsAction = m_trayMenu->addAction(QStringLiteral("Floating Desktop Lyrics"));
    m_desktopLyricsAction->setCheckable(true);
    m_desktopLyricsAction->setChecked(m_desktopLyricsVisible);
    connect(m_desktopLyricsAction, &QAction::toggled, this, [this](bool checked) {
        if (m_desktopLyricsVisible != checked) {
            m_desktopLyricsVisible = checked;
            emit desktopLyricsVisibleChanged();
        }
        emit desktopLyricsToggledRequested(checked);
    });

    m_desktopLyricsLockAction = m_trayMenu->addAction(QStringLiteral("Lock Lyrics Click-Through"));
    m_desktopLyricsLockAction->setCheckable(true);
    m_desktopLyricsLockAction->setChecked(m_desktopLyricsLocked);
    connect(m_desktopLyricsLockAction, &QAction::toggled, this, [this](bool checked) {
        if (m_desktopLyricsLocked != checked) {
            m_desktopLyricsLocked = checked;
            emit desktopLyricsLockedChanged();
        }
    });

    m_trayMenu->addSeparator();

    QAction *quitAct = m_trayMenu->addAction(QStringLiteral("Quit AURALIS"));
    connect(quitAct, &QAction::triggered, this, &TrayController::quitRequested);

    m_trayIcon = new QSystemTrayIcon(trayIcon, this);
    m_trayIcon->setToolTip(QStringLiteral("AURALIS"));
    m_trayIcon->setContextMenu(m_trayMenu);

    connect(m_trayIcon, &QSystemTrayIcon::activated, this, [this](QSystemTrayIcon::ActivationReason reason) {
        if (reason == QSystemTrayIcon::Trigger || reason == QSystemTrayIcon::DoubleClick) {
            emit showMainWindowRequested();
        }
    });

    m_trayIcon->show();
}

void TrayController::registerGlobalMediaHotkeys()
{
#ifdef Q_OS_WIN
    if (!m_nativeFilterInstalled) {
        if (auto *app = QCoreApplication::instance()) {
            app->installNativeEventFilter(this);
            m_nativeFilterInstalled = true;
        }
    }
    const UINT noRepeat = 0x4000; // MOD_NOREPEAT
    m_hotkeyOwned[0] = (RegisterHotKey(nullptr, kHotkeyPlayPauseId, noRepeat, VK_MEDIA_PLAY_PAUSE) != FALSE);
    m_hotkeyOwned[1] = (RegisterHotKey(nullptr, kHotkeyNextTrackId, noRepeat, VK_MEDIA_NEXT_TRACK) != FALSE);
    m_hotkeyOwned[2] = (RegisterHotKey(nullptr, kHotkeyPrevTrackId, noRepeat, VK_MEDIA_PREV_TRACK) != FALSE);
    m_hotkeyOwned[3] = (RegisterHotKey(nullptr, kHotkeyLyricsToggleId, MOD_CONTROL | MOD_ALT | noRepeat, 0x4C /* 'L' */) != FALSE);
    m_globalHotkeysActive = m_hotkeyOwned[0] || m_hotkeyOwned[1] || m_hotkeyOwned[2] || m_hotkeyOwned[3];
#endif
}

void TrayController::unregisterGlobalMediaHotkeys()
{
#ifdef Q_OS_WIN
    const int hotkeyIds[4] = { kHotkeyPlayPauseId, kHotkeyNextTrackId, kHotkeyPrevTrackId, kHotkeyLyricsToggleId };
    for (int i = 0; i < 4; ++i) {
        if (m_hotkeyOwned[i]) {
            UnregisterHotKey(nullptr, hotkeyIds[i]);
            m_hotkeyOwned[i] = false;
        }
    }
    if (m_nativeFilterInstalled) {
        if (auto *app = QCoreApplication::instance()) {
            app->removeNativeEventFilter(this);
        }
        m_nativeFilterInstalled = false;
    }
    m_globalHotkeysActive = false;
#endif
}

bool TrayController::dispatchDebouncedMediaCommand(int commandCode)
{
    if (commandCode < 1 || commandCode > 4) {
        return false;
    }
    if (m_mediaDebounceTimer.isValid() &&
        m_lastMediaCommand == commandCode &&
        m_mediaDebounceTimer.elapsed() < kMediaDebounceMs) {
        return false;
    }
    m_lastMediaCommand = commandCode;
    m_mediaDebounceTimer.restart();

    switch (commandCode) {
    case 1:
        emit playPauseRequested();
        return true;
    case 2:
        emit nextTrackRequested();
        return true;
    case 3:
        emit prevTrackRequested();
        return true;
    case 4:
        setDesktopLyricsVisible(!m_desktopLyricsVisible);
        emit desktopLyricsToggledRequested(m_desktopLyricsVisible);
        return true;
    default:
        return false;
    }
}

bool TrayController::simulateMediaCommand(int commandCode)
{
    return dispatchDebouncedMediaCommand(commandCode);
}

bool TrayController::nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result)
{
#ifdef Q_OS_WIN
    if (eventType == "windows_generic_MSG" || eventType == "windows_dispatcher_MSG") {
        MSG *msg = static_cast<MSG *>(message);
        if (!msg) return false;

        if (msg->message == WM_HOTKEY) {
            int mappedCmd = 0;
            switch (static_cast<int>(msg->wParam)) {
            case kHotkeyPlayPauseId:    mappedCmd = 1; break;
            case kHotkeyNextTrackId:    mappedCmd = 2; break;
            case kHotkeyPrevTrackId:    mappedCmd = 3; break;
            case kHotkeyLyricsToggleId: mappedCmd = 4; break;
            default: break;
            }
            if (mappedCmd > 0) {
                dispatchDebouncedMediaCommand(mappedCmd);
                if (result) *result = 0;
                return true;
            }
        } else if (msg->message == WM_APPCOMMAND) {
            const int appCmd = static_cast<int>(GET_APPCOMMAND_LPARAM(msg->lParam));
            int mappedCmd = 0;
            if (appCmd == APPCOMMAND_MEDIA_PLAY_PAUSE ||
                appCmd == APPCOMMAND_MEDIA_PLAY ||
                appCmd == APPCOMMAND_MEDIA_PAUSE) {
                mappedCmd = 1;
            } else if (appCmd == APPCOMMAND_MEDIA_NEXTTRACK) {
                mappedCmd = 2;
            } else if (appCmd == APPCOMMAND_MEDIA_PREVIOUSTRACK) {
                mappedCmd = 3;
            }
            if (mappedCmd > 0) {
                dispatchDebouncedMediaCommand(mappedCmd);
                if (result) *result = 1;
                return true;
            }
        }
    }
#else
    Q_UNUSED(eventType);
    Q_UNUSED(message);
    Q_UNUSED(result);
#endif
    return false;
}

void TrayController::setMiniDockVisible(bool visible)
{
    if (m_miniDockVisible == visible) return;
    m_miniDockVisible = visible;
    if (m_miniDockAction) {
        QSignalBlocker blocker(m_miniDockAction);
        m_miniDockAction->setChecked(visible);
    }
    emit miniDockVisibleChanged();
}

void TrayController::setDesktopLyricsVisible(bool visible)
{
    if (m_desktopLyricsVisible == visible) return;
    m_desktopLyricsVisible = visible;
    if (m_desktopLyricsAction) {
        QSignalBlocker blocker(m_desktopLyricsAction);
        m_desktopLyricsAction->setChecked(visible);
    }
    emit desktopLyricsVisibleChanged();
}

void TrayController::setDesktopLyricsLocked(bool locked)
{
    if (m_desktopLyricsLocked == locked) return;
    m_desktopLyricsLocked = locked;
    if (m_desktopLyricsLockAction) {
        QSignalBlocker blocker(m_desktopLyricsLockAction);
        m_desktopLyricsLockAction->setChecked(locked);
    }
    emit desktopLyricsLockedChanged();
}

void TrayController::updateTrackInfo(const QString &title, const QString &artist)
{
    m_lastTitle = title.trimmed();
    m_lastArtist = artist.trimmed();
    QString label = m_lastTitle.isEmpty() ? QStringLiteral("AURALIS") : m_lastTitle;
    if (!m_lastArtist.isEmpty() && m_lastArtist != QStringLiteral("Unknown Artist")) {
        label += QStringLiteral(" — ") + m_lastArtist;
    }
    if (m_trackHeaderAction) {
        QString elided = label.size() > 44 ? (label.left(41) + QStringLiteral("...")) : label;
        m_trackHeaderAction->setText(elided);
    }
    if (m_trayIcon) {
        m_trayIcon->setToolTip(label);
    }
}

void TrayController::updatePlayState(bool playing)
{
    m_isPlaying = playing;
    if (m_playPauseAction) {
        m_playPauseAction->setText(playing ? QStringLiteral("Pause") : QStringLiteral("Play"));
    }
}

void TrayController::notifyMinimizedOnce()
{
    if (!m_trayIcon || m_notifiedMinimize) return;
    m_notifiedMinimize = true;
    m_trayIcon->showMessage(
        QStringLiteral("AURALIS"),
        QStringLiteral("Music keeps playing in the System Tray. Click tray icon to reopen or right-click to Quit."),
        QSystemTrayIcon::Information,
        2500
    );
}

void TrayController::notifyPomodoroFinished(int finishedMode)
{
    if (!m_trayIcon) return;
    if (finishedMode == 1) {
        m_trayIcon->showMessage(
            QStringLiteral("Deep Focus Complete"),
            QStringLiteral("25-minute Focus block finished! Starting 5-minute recharge break."),
            QSystemTrayIcon::Information,
            3500
        );
    } else if (finishedMode == 2) {
        m_trayIcon->showMessage(
            QStringLiteral("Break Complete"),
            QStringLiteral("Recharge break finished! Starting next Focus block."),
            QSystemTrayIcon::Information,
            3500
        );
    }
}
