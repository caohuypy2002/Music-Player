#ifndef TRAYCONTROLLER_H
#define TRAYCONTROLLER_H

#include <QAbstractNativeEventFilter>
#include <QElapsedTimer>
#include <QObject>
#include <QString>

class QSystemTrayIcon;
class QMenu;
class QAction;

class TrayController : public QObject, public QAbstractNativeEventFilter
{
    Q_OBJECT
    Q_PROPERTY(bool systemTrayAvailable READ systemTrayAvailable CONSTANT)
    Q_PROPERTY(bool globalHotkeysActive READ globalHotkeysActive CONSTANT)
    Q_PROPERTY(bool miniDockVisible READ miniDockVisible WRITE setMiniDockVisible NOTIFY miniDockVisibleChanged)
    Q_PROPERTY(bool desktopLyricsVisible READ desktopLyricsVisible WRITE setDesktopLyricsVisible NOTIFY desktopLyricsVisibleChanged)
    Q_PROPERTY(bool desktopLyricsLocked READ desktopLyricsLocked WRITE setDesktopLyricsLocked NOTIFY desktopLyricsLockedChanged)

public:
    explicit TrayController(QObject *parent = nullptr, bool enableGlobalHotkeys = true);
    ~TrayController() override;

    bool systemTrayAvailable() const { return m_trayAvailable; }
    bool globalHotkeysActive() const { return m_globalHotkeysActive; }
    bool miniDockVisible() const { return m_miniDockVisible; }
    bool desktopLyricsVisible() const { return m_desktopLyricsVisible; }
    bool desktopLyricsLocked() const { return m_desktopLyricsLocked; }

    void setMiniDockVisible(bool visible);
    Q_INVOKABLE void setDesktopLyricsVisible(bool visible);
    Q_INVOKABLE void setDesktopLyricsLocked(bool locked);
    Q_INVOKABLE bool simulateMediaCommand(int commandCode);

    Q_INVOKABLE void updateTrackInfo(const QString &title, const QString &artist);
    Q_INVOKABLE void updatePlayState(bool playing);
    Q_INVOKABLE void notifyMinimizedOnce();
    Q_INVOKABLE void notifyPomodoroFinished(int finishedMode);

    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

signals:
    void miniDockVisibleChanged();
    void desktopLyricsVisibleChanged();
    void desktopLyricsLockedChanged();
    void desktopLyricsToggledRequested(bool visible);
    void playPauseRequested();
    void nextTrackRequested();
    void prevTrackRequested();
    void toggleMainWindowRequested();
    void showMainWindowRequested();
    void miniDockToggledRequested(bool visible);
    void quitRequested();

private:
    void setupNativeTray();
    void registerGlobalMediaHotkeys();
    void unregisterGlobalMediaHotkeys();
    bool dispatchDebouncedMediaCommand(int commandCode);

    bool m_trayAvailable = false;
    bool m_globalHotkeysActive = false;
    bool m_nativeFilterInstalled = false;
    bool m_hotkeyOwned[4] = {false, false, false, false};
    bool m_miniDockVisible = false;
    bool m_desktopLyricsVisible = false;
    bool m_desktopLyricsLocked = false;
    bool m_notifiedMinimize = false;
    bool m_isPlaying = false;
    QString m_lastTitle;
    QString m_lastArtist;

    QElapsedTimer m_mediaDebounceTimer;
    int m_lastMediaCommand = 0;

    QSystemTrayIcon *m_trayIcon = nullptr;
    QMenu *m_trayMenu = nullptr;
    QAction *m_trackHeaderAction = nullptr;
    QAction *m_playPauseAction = nullptr;
    QAction *m_miniDockAction = nullptr;
    QAction *m_desktopLyricsAction = nullptr;
    QAction *m_desktopLyricsLockAction = nullptr;
};

#endif // TRAYCONTROLLER_H
