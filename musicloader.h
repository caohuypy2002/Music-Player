#ifndef MUSICLOADER_H
#define MUSICLOADER_H

#include <QObject>
#include <QString>
#include <QMediaPlayer>
#include <QMediaDevices>
#include <QAudioDevice>
#include <QStringList>
#include <QAudioOutput>
#include <QtGlobal>
#include <QTime>
#include <QMediaMetaData>
#include <QFileInfo>
#include <QRandomGenerator>
#include <QPixmap>
#include <QSet>
#include <QSettings>
#include <QUrl>
#include <QColor>
#include <QElapsedTimer>
#include <QFile>
#include <QProcess>
#include <QTimer>
#include <QThread>
#include <QHash>
#include <QVariantList>
#include <QVariantMap>
#include "audiodspengine.h"
#include "waveformworker.h"

class MusicLoader : public QObject
{
    Q_OBJECT
public:
    explicit MusicLoader(QObject *parent = nullptr);
    ~MusicLoader() override;

    struct LyricWordEntry {
        qint64 startMs = 0;
        qint64 endMs = 0;
        QString text;
    };

    struct LyricLineEntry {
        qint64 timeMs = 0;
        qint64 endMs = 0;
        bool hasWordSync = false;
        QString text;
        QList<LyricWordEntry> words;
    };

    Q_PROPERTY(AudioDspEngine* dspEngine READ dspEngine CONSTANT)
    AudioDspEngine* dspEngine() const { return m_dspEngine; }

    Q_PROPERTY(bool playing READ isPlaying NOTIFY playStateChanged)
    bool isPlaying() const { return lastPlayState; }

    Q_PROPERTY(bool waitingForNeedle READ isWaitingForNeedle NOTIFY deckStateChanged)
    bool isWaitingForNeedle() const { return m_waitingForNeedle; }

    Q_PROPERTY(bool deckActive READ isDeckActive NOTIFY deckStateChanged)
    bool isDeckActive() const { return lastPlayState || m_waitingForNeedle; }

    Q_PROPERTY(bool needleSyncMode READ needleSyncMode WRITE setNeedleSyncMode NOTIFY needleSyncModeChanged)
    bool needleSyncMode() const { return m_needleSyncMode; }
    void setNeedleSyncMode(bool enabled) {
        if (m_needleSyncMode != enabled) {
            m_needleSyncMode = enabled;
            if (m_dspEngine) m_dspEngine->setNeedleSyncEnabled(enabled);
            syncEffectiveVolume();
            emit needleSyncModeChanged();
        }
    }

    Q_PROPERTY(QStringList playlist READ playlist NOTIFY playlistChanged)
    QStringList playlist() const { return m_musicFiles; }

    Q_PROPERTY(int currentIndex READ getCurrentIndex NOTIFY currentSongChanged)
    int getCurrentIndex() const { return currentIndex; }

    Q_PROPERTY(qint64 position READ position NOTIFY positionChanged)
    qint64 position() const { return m_mediaPlayer ? m_mediaPlayer->position() : 0; }

    Q_PROPERTY(qint64 duration READ duration NOTIFY durationChanged)
    qint64 duration() const { return m_mediaPlayer ? m_mediaPlayer->duration() : 0; }

    // 60 FPS Monotonic Clock for syllable & held-note synchronization
    Q_PROPERTY(qint64 precisePositionMs READ precisePositionMs NOTIFY precisePositionMsChanged)
    qint64 precisePositionMs() const { return m_lastEstimatedPositionMs; }

    Q_PROPERTY(int latencyOffsetMs READ latencyOffsetMs WRITE setLatencyOffsetMs NOTIFY latencyOffsetMsChanged)
    int latencyOffsetMs() const { return m_latencyOffsetMs; }
    void setLatencyOffsetMs(int offset);
    Q_INVOKABLE void adjustLatencyOffset(int deltaMs);

    Q_PROPERTY(int repeatMode READ repeatMode WRITE setRepeatMode NOTIFY repeatModeChanged)
    int repeatMode() const { return m_repeatMode; }

    Q_PROPERTY(bool isReplay READ isReplay WRITE setReplay NOTIFY replayChanged)
    bool isReplay() const { return m_repeatMode == 2; }

    Q_PROPERTY(bool isShuffle READ isShuffle WRITE setShuffle NOTIFY shuffleChanged)
    bool isShuffle() const { return m_isShuffle; }

    Q_PROPERTY(int crossfadeSeconds READ crossfadeSeconds WRITE setCrossfadeSeconds NOTIFY crossfadeChanged)
    int crossfadeSeconds() const { return m_crossfadeSeconds; }

    // --- 4-PILLAR SMART AUTOMIX DJ TRANSITION ENGINE ---
    Q_PROPERTY(bool smartAutoMix READ smartAutoMix WRITE setSmartAutoMix NOTIFY autoMixChanged)
    bool smartAutoMix() const { return m_smartAutoMix; }

    Q_PROPERTY(int autoMixMode READ autoMixMode WRITE setAutoMixMode NOTIFY autoMixChanged)
    int autoMixMode() const { return m_autoMixMode; } // 0 = Off/Gapless, 1 = Smart AutoMix AI, 2 = Classic Crossfade

    Q_PROPERTY(double currentBpm READ currentBpm NOTIFY currentSongChanged)
    double currentBpm() const;

    Q_PROPERTY(QString currentMusicalKey READ currentMusicalKey NOTIFY currentSongChanged)
    QString currentMusicalKey() const;

    Q_PROPERTY(QString currentCamelotKey READ currentCamelotKey NOTIFY currentSongChanged)
    QString currentCamelotKey() const;

    Q_PROPERTY(bool isAutoMixing READ isAutoMixing NOTIFY autoMixActiveChanged)
    bool isAutoMixing() const { return m_isCrossfading; }

    Q_PROPERTY(double autoMixProgress READ autoMixProgress NOTIFY autoMixActiveChanged)
    double autoMixProgress() const { return m_autoMixProgress; }

    Q_PROPERTY(QString autoMixTelemetryText READ autoMixTelemetryText NOTIFY autoMixActiveChanged)
    QString autoMixTelemetryText() const { return m_autoMixTelemetryText; }

    Q_PROPERTY(QString nextTrackMixPreview READ nextTrackMixPreview NOTIFY autoMixChanged)
    QString nextTrackMixPreview() const;

    Q_PROPERTY(bool harmonicFlowActive READ harmonicFlowActive NOTIFY playlistChanged)
    bool harmonicFlowActive() const { return m_harmonicFlowActive; }

    Q_PROPERTY(bool aiIngestActive READ aiIngestActive NOTIFY aiIngestChanged)
    bool aiIngestActive() const { return m_aiIngestActive; }

    Q_PROPERTY(QString aiIngestStatus READ aiIngestStatus NOTIFY aiIngestChanged)
    QString aiIngestStatus() const { return m_aiIngestStatus; }

    Q_PROPERTY(int aiIngestQueueCount READ aiIngestQueueCount NOTIFY aiIngestChanged)
    int aiIngestQueueCount() const { return m_studioIngestQueue.size(); }

    Q_PROPERTY(bool autoStudioIngestOnDrop READ autoStudioIngestOnDrop WRITE setAutoStudioIngestOnDrop NOTIFY aiIngestChanged)
    bool autoStudioIngestOnDrop() const { return m_autoStudioIngestOnDrop; }
    void setAutoStudioIngestOnDrop(bool enabled) {
        if (m_autoStudioIngestOnDrop != enabled) {
            m_autoStudioIngestOnDrop = enabled;
            emit aiIngestChanged();
        }
    }

    Q_PROPERTY(QStringList audioOutputDevices READ audioOutputDevices NOTIFY audioOutputDevicesChanged)
    QStringList audioOutputDevices() const;

    Q_PROPERTY(int currentAudioDeviceIndex READ currentAudioDeviceIndex WRITE setCurrentAudioDeviceIndex NOTIFY audioOutputDevicesChanged)
    int currentAudioDeviceIndex() const { return m_currentAudioDeviceIndex; }

    Q_PROPERTY(int sleepTimerMinutes READ sleepTimerMinutes NOTIFY sleepTimerChanged)
    int sleepTimerMinutes() const { return m_sleepTimerMinutes; }

    Q_PROPERTY(qreal volume READ volume WRITE setVolume NOTIFY volumeChanged)
    qreal volume() const { return m_userVolume; }

    Q_PROPERTY(bool muted READ isMuted WRITE setMuted NOTIFY mutedChanged)
    bool isMuted() const { return m_userMuted; }

    Q_PROPERTY(qreal playbackRate READ playbackRate WRITE setPlaybackRate NOTIFY playbackRateChanged)
    qreal playbackRate() const { return m_mediaPlayer ? m_mediaPlayer->playbackRate() : 1.0; }

    Q_PROPERTY(bool isCurrentFavorite READ isCurrentFavorite NOTIFY favoriteChanged)
    bool isCurrentFavorite() const {
        QString path = currentFilePath();
        return !path.isEmpty() && m_favorites.contains(path);
    }

    Q_PROPERTY(int favoriteRevision READ favoriteRevision NOTIFY favoriteChanged)
    int favoriteRevision() const { return m_favoriteRevision; }

    Q_PROPERTY(int favoriteCount READ favoriteCount NOTIFY favoriteChanged)
    int favoriteCount() const { return m_favorites.size(); }

    Q_PROPERTY(QStringList favoriteList READ favoriteList NOTIFY favoriteChanged)
    QStringList favoriteList() const { return QStringList(m_favorites.begin(), m_favorites.end()); }

    Q_PROPERTY(int themeIndex READ themeIndex WRITE setThemeIndex NOTIFY themeChanged)
    int themeIndex() const { return m_themeIndex; }
    Q_INVOKABLE void setThemeIndex(int index) {
        if (m_themeIndex != index) {
            m_themeIndex = index;
            saveTheme();
            emit themeChanged();
        }
    }

    Q_PROPERTY(int playlistDrawerWidth READ playlistDrawerWidth WRITE setPlaylistDrawerWidth NOTIFY playlistDrawerWidthChanged)
    int playlistDrawerWidth() const { return m_playlistDrawerWidth; }
    Q_INVOKABLE void setPlaylistDrawerWidth(int w) {
        const int clamped = qBound(340, w, 560);
        if (m_playlistDrawerWidth != clamped) {
            m_playlistDrawerWidth = clamped;
            scheduleSaveSessionState();
            emit playlistDrawerWidthChanged();
        }
    }

    Q_PROPERTY(bool playlistCompactMode READ playlistCompactMode WRITE setPlaylistCompactMode NOTIFY playlistCompactModeChanged)
    bool playlistCompactMode() const { return m_playlistCompactMode; }
    Q_INVOKABLE void setPlaylistCompactMode(bool compact) {
        if (m_playlistCompactMode != compact) {
            m_playlistCompactMode = compact;
            scheduleSaveSessionState();
            emit playlistCompactModeChanged();
        }
    }

    Q_PROPERTY(QString musicPath READ musicPath CONSTANT)
    QString musicPath() const { return m_musicPath; }

    static QString cleanText(QString str) {
        while (!str.isEmpty() && (str.endsWith(QChar('\0')) || str.endsWith(QChar(0xFEFF)) || str.endsWith(QChar(0xFFFE)))) str.chop(1);
        while (!str.isEmpty() && (str.startsWith(QChar('\0')) || str.startsWith(QChar(0xFEFF)) || str.startsWith(QChar(0xFFFE)))) str.remove(0, 1);
        return str.trimmed();
    }

    // Synchronized track properties
    Q_PROPERTY(QString currentTitle READ currentTitle NOTIFY currentSongChanged)
    QString currentTitle() const {
        QString path = currentFilePath();
        if (!path.isEmpty() && m_metaMap.contains(path) && !m_metaMap[path].title.isEmpty()) {
            return cleanText(m_metaMap[path].title);
        }
        if (!m_currentTitle.isEmpty()) {
            return cleanText(m_currentTitle);
        }
        return path.isEmpty() ? QString("-") : cleanText(QFileInfo(path).completeBaseName());
    }

    Q_PROPERTY(QString currentArtist READ currentArtist NOTIFY currentSongChanged)
    QString currentArtist() const {
        QString path = currentFilePath();
        if (!path.isEmpty() && m_metaMap.contains(path) && !m_metaMap[path].artist.isEmpty() && m_metaMap[path].artist != "Unknown") {
            return cleanText(m_metaMap[path].artist);
        }
        if (!m_currentArtist.isEmpty()) {
            return cleanText(m_currentArtist);
        }
        return QString("Unknown Artist");
    }

    Q_PROPERTY(QString currentFilePath READ currentFilePath NOTIFY currentSongChanged)
    QString currentFilePath() const {
        if (!m_musicFiles.isEmpty() && currentIndex >= 0 && currentIndex < m_musicFiles.size()) {
            return m_musicFiles.at(currentIndex);
        }
        if (m_mediaPlayer && !m_mediaPlayer->source().isEmpty()) {
            return m_mediaPlayer->source().toLocalFile();
        }
        return QString();
    }

    Q_PROPERTY(QString currentFileName READ currentFileName NOTIFY currentSongChanged)
    QString currentFileName() const {
        QString p = currentFilePath();
        return p.isEmpty() ? QString("-") : QFileInfo(p).fileName();
    }

    Q_PROPERTY(QString currentFileSize READ currentFileSize NOTIFY currentSongChanged)
    QString currentFileSize() const {
        QString p = currentFilePath();
        if (p.isEmpty()) return QString("-");
        qint64 bytes = QFileInfo(p).size();
        if (bytes <= 0) return QString("-");
        double mb = bytes / (1024.0 * 1024.0);
        return QString::number(mb, 'f', 2) + " MB";
    }

    Q_PROPERTY(QString currentFileFormat READ currentFileFormat NOTIFY currentSongChanged)
    QString currentFileFormat() const {
        QString p = currentFilePath();
        if (p.isEmpty()) return QString("-");
        return QFileInfo(p).suffix().toUpper();
    }

    Q_PROPERTY(QPixmap albumArt READ albumArt NOTIFY albumArtChanged)
    QPixmap albumArt() const { return m_albumArt; }

    Q_PROPERTY(QColor albumDominantColor READ albumDominantColor NOTIFY albumArtChanged)
    QColor albumDominantColor() const { return m_albumDominantColor; }

    Q_PROPERTY(QColor albumSecondaryColor READ albumSecondaryColor NOTIFY albumArtChanged)
    QColor albumSecondaryColor() const { return m_albumSecondaryColor; }

    Q_PROPERTY(QColor albumHighlightColor READ albumHighlightColor NOTIFY albumArtChanged)
    QColor albumHighlightColor() const { return m_albumHighlightColor; }

    Q_PROPERTY(QString currentAlbum READ currentAlbum NOTIFY currentSongChanged)
    QString currentAlbum() const {
        QString path = currentFilePath();
        if (!path.isEmpty() && m_metaMap.contains(path) && !m_metaMap[path].album.isEmpty()) {
            return m_metaMap[path].album;
        }
        return QString("-");
    }

    Q_PROPERTY(QString currentComposer READ currentComposer NOTIFY currentSongChanged)
    QString currentComposer() const {
        QString path = currentFilePath();
        if (!path.isEmpty() && m_metaMap.contains(path) && !m_metaMap[path].composer.isEmpty()) {
            return m_metaMap[path].composer;
        }
        return QString("-");
    }

    Q_PROPERTY(QString currentYear READ currentYear NOTIFY currentSongChanged)
    QString currentYear() const {
        QString path = currentFilePath();
        if (!path.isEmpty() && m_metaMap.contains(path) && !m_metaMap[path].year.isEmpty()) {
            return m_metaMap[path].year;
        }
        return QString("-");
    }

    Q_PROPERTY(QString currentGenre READ currentGenre NOTIFY currentSongChanged)
    QString currentGenre() const {
        QString path = currentFilePath();
        if (!path.isEmpty() && m_metaMap.contains(path) && !m_metaMap[path].genre.isEmpty()) {
            return m_metaMap[path].genre;
        }
        return QString("-");
    }

    Q_PROPERTY(QString currentLyrics READ currentLyrics NOTIFY currentSongChanged)
    QString currentLyrics() const {
        QString path = currentFilePath();
        if (!path.isEmpty() && m_metaMap.contains(path) && !m_metaMap[path].lyrics.isEmpty()) {
            return m_metaMap[path].lyrics;
        }
        return QString();
    }

    Q_PROPERTY(QString currentLyricLine READ currentLyricLine NOTIFY currentLyricLineChanged)
    Q_PROPERTY(int currentLyricIndex READ currentLyricIndex NOTIFY currentLyricLineChanged)
    Q_PROPERTY(QVariantList nearbyLyricLines READ nearbyLyricLines NOTIFY currentLyricLineChanged)
    Q_PROPERTY(QVariantList parsedLyrics READ parsedLyrics NOTIFY parsedLyricsChanged)
    Q_PROPERTY(QString plainLyricsText READ plainLyricsText NOTIFY parsedLyricsChanged)
    Q_PROPERTY(qreal currentReplayGainDb READ currentReplayGainDb NOTIFY currentSongChanged)
    QString currentLyricLine() const { return m_currentLyricLine; }
    int currentLyricIndex() const { return m_currentLyricIndex; }
    QVariantList nearbyLyricLines() const { return m_nearbyLyricLines; }
    QVariantList parsedLyrics() const { return m_parsedLyricsVariantList; }
    QString plainLyricsText() const { return m_plainLyricsText; }
    qreal currentReplayGainDb() const {
        QString path = currentFilePath();
        return (!path.isEmpty() && m_metaMap.contains(path)) ? static_cast<qreal>(m_metaMap[path].replayGainDb) : 0.0;
    }

    Q_PROPERTY(QVariantList currentWaveform READ currentWaveform NOTIFY currentWaveformChanged)
    QVariantList currentWaveform() const { return m_currentWaveform; }

    Q_PROPERTY(int soundLabMode READ soundLabMode NOTIFY soundLabModeChanged)
    int soundLabMode() const { return m_soundLabMode; }

    Q_PROPERTY(QVariantList songSections READ songSections NOTIFY songMapChanged)
    QVariantList songSections() const { return m_songSections; }

    Q_PROPERTY(qint64 chorusPositionMs READ chorusPositionMs NOTIFY songMapChanged)
    qint64 chorusPositionMs() const { return m_chorusPositionMs; }

    Q_PROPERTY(QVariantList hotCues READ hotCues NOTIFY hotCuesChanged)
    QVariantList hotCues() const;

    Q_PROPERTY(qint64 loopStartMs READ loopStartMs NOTIFY abLoopChanged)
    Q_PROPERTY(qint64 loopEndMs READ loopEndMs NOTIFY abLoopChanged)
    Q_PROPERTY(bool abLoopActive READ abLoopActive NOTIFY abLoopChanged)
    qint64 loopStartMs() const { return m_loopStartMs; }
    qint64 loopEndMs() const { return m_loopEndMs; }
    bool abLoopActive() const { return m_loopStartMs >= 0 && m_loopEndMs > m_loopStartMs + 300; }

    Q_PROPERTY(int activeSceneIndex READ activeSceneIndex NOTIFY activeSceneChanged)
    int activeSceneIndex() const { return m_activeSceneIndex; }

    Q_PROPERTY(QStringList signalPathNodes READ signalPathNodes NOTIFY signalPathChanged)
    QStringList signalPathNodes() const;

    Q_PROPERTY(bool karaokeSingActive READ karaokeSingActive NOTIFY signalPathChanged)
    bool karaokeSingActive() const;

    Q_PROPERTY(bool karaokeAiStemActive READ karaokeAiStemActive NOTIFY signalPathChanged)
    bool karaokeAiStemActive() const { return m_usingAiKaraokeStem; }

    Q_PROPERTY(bool karaokeAiProcessing READ karaokeAiProcessing NOTIFY signalPathChanged)
    bool karaokeAiProcessing() const { return m_karaokeStemGenerating; }

    Q_PROPERTY(QString karaokeStatusBadge READ karaokeStatusBadge NOTIFY signalPathChanged)
    QString karaokeStatusBadge() const;

    Q_PROPERTY(QVariantMap listeningStats READ listeningStats NOTIFY listeningStatsChanged)
    QVariantMap listeningStats() const;

    Q_PROPERTY(int pomodoroMode READ pomodoroMode NOTIFY pomodoroChanged)
    int pomodoroMode() const { return m_pomodoroMode; }

    Q_PROPERTY(int pomodoroRemainingSec READ pomodoroRemainingSec NOTIFY pomodoroChanged)
    int pomodoroRemainingSec() const { return m_pomodoroRemainingSec; }

    Q_PROPERTY(int pomodoroFocusMinutes READ pomodoroFocusMinutes NOTIFY pomodoroChanged)
    int pomodoroFocusMinutes() const { return m_pomodoroFocusMinutes; }

    // Invokable playback controls
    Q_INVOKABLE void playMusic();
    Q_INVOKABLE void pauseMusic();
    Q_INVOKABLE void commitPlaybackFromNeedle();
    Q_INVOKABLE void playPauseToggle() {
        if (isDeckActive()) pauseMusic();
        else playMusic();
    }
    Q_INVOKABLE void nextMusic();
    Q_INVOKABLE void previousMusic();
    Q_INVOKABLE void playAt(int index);
    Q_INVOKABLE void playNext(int index);

    Q_INVOKABLE void cycleRepeatMode();
    Q_INVOKABLE void setRepeatMode(int mode);
    Q_INVOKABLE void setCrossfadeSeconds(int seconds);
    Q_INVOKABLE void setSmartAutoMix(bool enabled);
    Q_INVOKABLE void setAutoMixMode(int mode);
    Q_INVOKABLE void cycleAutoMixOrCrossfade();
    Q_INVOKABLE double getTrackBpm(const QString &filePath) const;
    Q_INVOKABLE QString getTrackMusicalKey(const QString &filePath) const;
    Q_INVOKABLE QString getTrackCamelotKey(const QString &filePath) const;
    Q_INVOKABLE QString getTrackHarmonicBadge(const QString &filePath) const;
    Q_INVOKABLE qint64 getTrackOutroStartMs(const QString &filePath) const;
    Q_INVOKABLE int camelotCompatibilityScore(const QString &camelotA, const QString &camelotB) const;
    Q_INVOKABLE int sortPlaylistHarmonically(bool startFromCurrent = true);
    Q_INVOKABLE qint64 computeSmartOutroTriggerMs(const QString &filePath, qint64 trackDurationMs) const;
    Q_INVOKABLE QVariantList getSonicGalaxyNodes() const;
    Q_INVOKABLE int playSonicJourney(const QVariantList &trackIndices);
    Q_INVOKABLE void setCurrentAudioDeviceIndex(int index);
    Q_INVOKABLE void setSleepTimer(int minutes);
    Q_INVOKABLE void openFileLocation(const QString &filePath);

    Q_INVOKABLE void setReplay(bool value) {
        setRepeatMode(value ? 2 : 1);
    }

    Q_INVOKABLE void setShuffle(bool value) {
        if (m_isShuffle != value) {
            m_isShuffle = value;
            if (m_isShuffle) {
                m_harmonicFlowActive = false;
                rebuildShuffleBag();
            } else {
                m_shuffleBag.clear();
            }
            scheduleSaveSessionState();
            emit shuffleChanged();
            emit playlistChanged();
        }
    }

    Q_INVOKABLE void setVolume(qreal vol) {
        qreal newVol = qBound(0.0, vol, 1.0);
        if (qAbs(newVol - m_userVolume) > 0.0001) {
            m_userVolume = newVol;
            syncEffectiveVolume();
            scheduleSaveSessionState();
            emit volumeChanged(m_userVolume);
        }
    }

    Q_INVOKABLE void setMuted(bool muted) {
        if (m_userMuted != muted) {
            m_userMuted = muted;
            syncEffectiveVolume();
            emit mutedChanged(m_userMuted);
        }
    }

    Q_INVOKABLE void setPlaybackRate(qreal rate) {
        if (m_mediaPlayer && rate > 0.0) {
            m_userPlaybackRate = rate;
            m_mediaPlayer->setPlaybackRate(rate);
            if (m_dspEngine) m_dspEngine->notifyPlaybackRateChanged(rate);
            emit playbackRateChanged();
        }
    }

    Q_INVOKABLE void setPosition(qint64 pos);

    // Favorites
    Q_INVOKABLE bool isFavorite(const QString &file) const {
        return m_favorites.contains(file);
    }
    Q_INVOKABLE void toggleCurrentFavorite() {
        QString path = currentFilePath();
        if (!path.isEmpty()) toggleFavorite(path);
    }
    Q_INVOKABLE void toggleFavorite(const QString &file) {
        if (m_favorites.contains(file)) {
            m_favorites.remove(file);
        } else {
            m_favorites.insert(file);
        }
        m_favoriteRevision++;
        saveFavorites();
        emit favoriteChanged();
    }

    // Playlist & Library Operations
    Q_INVOKABLE void addMusicFile(const QString &fileUrlOrPath);
    Q_INVOKABLE void addMusicFiles(const QStringList &fileUrlsOrPaths);
    Q_INVOKABLE void addDroppedUrls(const QList<QUrl> &urls);
    Q_INVOKABLE void addMusicFolder(const QString &folderUrlOrPath);
    Q_INVOKABLE bool enqueueTrackForStudioMastering(const QString &fileUrlOrPath);
    Q_INVOKABLE bool masterCurrentTrackInStudio();
    Q_INVOKABLE void cancelStudioIngest();
    Q_INVOKABLE void clearAiIngestStatus() {
        if (!m_aiIngestActive && !m_aiIngestStatus.isEmpty()) {
            m_aiIngestStatus.clear();
            emit aiIngestChanged();
        }
    }
    Q_INVOKABLE void removeMusicAt(int index);
    Q_INVOKABLE void moveItem(int fromIndex, int toIndex);
    Q_INVOKABLE void moveToTop(int index);
    Q_INVOKABLE void moveToBottom(int index);
    Q_INVOKABLE bool matchesSearch(const QString &file, const QString &query) const;
    Q_INVOKABLE void ScanMusicFiles();
    Q_INVOKABLE void openCurrentFileLocation();
    Q_INVOKABLE bool runEngineDiagnostics();
    Q_INVOKABLE bool runWindowResizeBenchmark(QObject *windowObj);
    Q_INVOKABLE bool isHighResTimerActive() const { return m_highResTimer && m_highResTimer->isActive(); }
    Q_INVOKABLE bool runIdleAndStageDiagnostics(QObject *windowObj);

    // A-B Loop controls
    Q_INVOKABLE void toggleAbLoopStep();
    Q_INVOKABLE void setAbLoopPoints(qint64 startMs, qint64 endMs);
    Q_INVOKABLE void clearAbLoop();

    // 1-Tap Vibe Scenes & Pomodoro Focus Timer
    Q_INVOKABLE void applyVibeScene(int sceneIndex);
    Q_INVOKABLE void toggleKaraokeSingMode();
    Q_INVOKABLE void setKaraokeModeEnabled(bool enabled);
    Q_INVOKABLE bool requestAiKaraokeStemForCurrentTrack();
    Q_INVOKABLE QString resolveKaraokeStemPath(const QString &trackFilePath) const;
    Q_INVOKABLE bool hasKaraokeAiStem(const QString &filePath) const;
    Q_INVOKABLE void startPomodoro(int focusMinutes = 25, int breakMinutes = 5);
    Q_INVOKABLE void stopPomodoro();

    // Sound Transform Lab, Smart Song Map & 4 Persistent DJ Hot Cues
    Q_INVOKABLE void applySoundLabPreset(int mode);
    Q_INVOKABLE QString getLyricPreviewAtMs(qint64 posMs) const;
    Q_INVOKABLE QString getSectionLabelAtFrac(qreal frac) const;
    Q_INVOKABLE bool jumpToChorus();
    Q_INVOKABLE void triggerHotCue(int slot);
    Q_INVOKABLE void clearHotCue(int slot);

    // Gallery Wall, Personal Music Stats & Lyric Share Card
    Q_INVOKABLE QVariantList getGalleryTracks(const QString &filterKey, const QString &searchQuery = QString()) const;
    Q_INVOKABLE QString buildPosterExportPath(const QString &songTitle, bool tempClipboardOnly = false) const;
    Q_INVOKABLE bool copyImageFileToClipboard(const QString &imageFilePath) const;

    // Smart Library & Up Next Queue
    Q_INVOKABLE QVariantList getUpNextList() const;
    Q_INVOKABLE QVariantList getLibraryGroups(const QString &groupBy) const;
    Q_INVOKABLE void playGroup(const QVariantList &trackIndices);
    Q_INVOKABLE void refreshAudioOutputDevices();

    static QList<LyricLineEntry> parseLrcLines(const QString &rawLrc);
    static int findLyricIndexAt(const QList<LyricLineEntry> &lines, qint64 posMs);
    static QString findLyricLineAt(const QList<LyricLineEntry> &lines, qint64 posMs);
    static QVariantList computeNearbyLyricLines(const QList<LyricLineEntry> &lines, qint64 posMs);

    // Metadata getters for delegates
    Q_INVOKABLE QString getTitle(const QString &file) const {
        const auto it = m_metaMap.constFind(file);
        return cleanText(it != m_metaMap.constEnd() ? it->title : QFileInfo(file).completeBaseName());
    }

    Q_INVOKABLE QString getArtist(const QString &file) const {
        const auto it = m_metaMap.constFind(file);
        return cleanText(it != m_metaMap.constEnd() ? it->artist : QStringLiteral("Unknown"));
    }

    Q_INVOKABLE QPixmap getAlbumArt(const QString &file) const {
        const auto it = m_metaMap.constFind(file);
        return (it != m_metaMap.constEnd() && !it->albumArt.isNull()) ? it->albumArt : QPixmap(":/Icon/vinyl.png");
    }

    Q_INVOKABLE QString getAlbum(const QString &file) const {
        const auto it = m_metaMap.constFind(file);
        return (it != m_metaMap.constEnd() && !it->album.isEmpty()) ? it->album : QStringLiteral("-");
    }

    Q_INVOKABLE QString getComposer(const QString &file) const {
        const auto it = m_metaMap.constFind(file);
        return (it != m_metaMap.constEnd() && !it->composer.isEmpty()) ? it->composer : QStringLiteral("-");
    }

    Q_INVOKABLE QString getYear(const QString &file) const {
        const auto it = m_metaMap.constFind(file);
        return (it != m_metaMap.constEnd() && !it->year.isEmpty()) ? it->year : QStringLiteral("-");
    }

    Q_INVOKABLE QString getGenre(const QString &file) const {
        const auto it = m_metaMap.constFind(file);
        return (it != m_metaMap.constEnd() && !it->genre.isEmpty()) ? it->genre : QStringLiteral("-");
    }

    Q_INVOKABLE QString getLyrics(const QString &file) const {
        const auto it = m_metaMap.constFind(file);
        return it != m_metaMap.constEnd() ? it->lyrics : QString();
    }

    QString m_musicPath;
    QStringList m_musicFiles;
    QMediaPlayer* m_mediaPlayer = nullptr;
    QAudioOutput* m_audioOutput = nullptr;

    struct SongMeta {
        QString title;
        QString artist;
        QString album;
        QString composer;
        QString year;
        QString genre;
        QString lyrics;
        QPixmap albumArt;
        float replayGainLinear = 1.0f;
        float replayGainDb = 0.0f;
        bool loaded = false;
        bool hasParsedTags = false;
        double bpm = 0.0;
        QString musicalKey;
        QString camelotKey;
        qint64 introInMs = 0;
        qint64 outroStartMs = 0;
        qint64 lastVocalMs = 0;
        qint64 beatOffsetMs = 0;
        double recommendedMixSec = 5.0;
        double energyScore = 0.5;
        bool hasAutoMixMeta = false;
    };
    QMap<QString, SongMeta> m_metaMap;

private:
    int currentIndex = 0;
    int m_repeatMode = 1; // 0: Off, 1: Repeat All, 2: Repeat One
    bool m_isShuffle = false;
    bool m_isDiagnosticRun = false;
    QList<int> m_shuffleBag;
    QList<int> m_playHistory;
    int m_consecutiveErrors = 0;
    bool m_errorSkipScheduled = false;
    QPixmap m_albumArt;
    QColor m_albumDominantColor = QColor("#38bdf8");
    QColor m_albumSecondaryColor = QColor("#818cf8");
    QColor m_albumHighlightColor = QColor("#bae6fd");
    bool lastPlayState = false;
    bool m_waitingForNeedle = false;
    bool m_needleSyncMode = false;
    QString m_currentTitle;
    QString m_currentArtist;
    QSet<QString> m_favorites;
    QStringList m_customAddedFiles;
    int m_favoriteRevision = 0;
    int m_themeIndex = 0;
    int m_playlistDrawerWidth = 400;
    bool m_playlistCompactMode = false;

    // Volume, Crossfade & Sleep Timer Envelopes
    qreal m_userVolume = 0.35;
    bool m_userMuted = false;
    qreal m_crossfadeEnvelope = 1.0;
    qreal m_sleepFadeEnvelope = 1.0;
    int m_crossfadeSeconds = 3;
    QMediaPlayer *m_fadePlayer = nullptr;
    QAudioOutput *m_fadeAudioOutput = nullptr;
    QTimer *m_crossfadeTimer = nullptr;
    bool m_isCrossfading = false;
    qint64 m_crossfadeStartMs = 0;
    qint64 m_savedResumePosMs = 0;
    float m_outgoingReplayGainLinear = 1.0f;
    qint64 m_crossfadeElapsedBeforePauseMs = 0;
    bool m_crossfadePaused = false;

    // 4-Pillar Smart AutoMix State & MIR Catalog
    struct AutoMixCatalogEntry {
        double bpm = 0.0;
        QString musicalKey;
        QString camelotKey;
        qint64 introInMs = 0;
        qint64 outroStartMs = 0;
        qint64 lastVocalMs = 0;
        qint64 beatOffsetMs = 0;
        double recommendedMixSec = 5.0;
        double energyScore = 0.5;
    };
    QHash<QString, AutoMixCatalogEntry> m_autoMixCatalog;
    bool m_smartAutoMix = true;
    int m_autoMixMode = 1; // 0 = Off/Gapless, 1 = Smart AutoMix AI, 2 = Classic Crossfade
    bool m_harmonicFlowActive = false;
    bool m_transitionIsSmart = false;
    qint64 m_activeMixDurationMs = 5000;
    int m_activeHarmonicScore = 80;
    int m_activeFilterStyle = 0;
    double m_outgoingStartRate = 1.0;
    double m_outgoingTargetRate = 1.0;
    double m_incomingStartRate = 1.0;
    double m_userPlaybackRate = 1.0;
    qint64 m_pendingAutoMixCueInMs = 0;
    double m_autoMixProgress = 0.0;
    QString m_autoMixTelemetryText;
    QString m_activeMixSummary;

    // Audio Output Devices
    QMediaDevices *m_mediaDevices = nullptr;
    QList<QAudioDevice> m_availableAudioDevices;
    int m_currentAudioDeviceIndex = 0;

    // Sleep Timer
    QTimer *m_sleepTimer = nullptr;
    qint64 m_sleepEndTimestampMs = 0;
    int m_sleepTimerMinutes = 0;

    // 60 FPS Monotonic Clock Engine state
    qint64 m_anchorPositionMs = 0;
    qint64 m_lastEstimatedPositionMs = 0;
    QElapsedTimer m_clockTimer;
    QTimer* m_highResTimer = nullptr;
    int m_latencyOffsetMs = 0;
    AudioDspEngine* m_dspEngine = nullptr;

    // Waveform background decoder
    QThread* m_waveformThread = nullptr;
    WaveformWorker* m_waveformWorker = nullptr;
    QHash<QString, QVariantList> m_waveformCache;
    QStringList m_waveformLruOrder;
    QVariantList m_currentWaveform;

    // Cached C++ LRC line state for Mini Dock & Engine
    QList<LyricLineEntry> m_parsedLyricLines;
    QVariantList m_parsedLyricsVariantList;
    QString m_plainLyricsText;
    QString m_parsedLyricSource;
    QString m_parsedLyricRaw;
    qint64 m_parsedLyricDurationMs = -1;
    int m_currentLyricIndex = -1;
    QString m_currentLyricLine;
    QVariantList m_nearbyLyricLines;

    // A-B Loop state
    qint64 m_loopStartMs = -1;
    qint64 m_loopEndMs = -1;
    QElapsedTimer m_abLoopDebounceTimer;

    // Vibe Scene, Sound Lab, Song Map & Hot Cues
    int m_activeSceneIndex = -1;
    int m_soundLabMode = 0; // 0=Original, 1=Slowed+Reverb, 2=Nightcore, 3=Lo-Fi Radio, 4=Car Bass
    QVariantList m_songSections;
    qint64 m_chorusPositionMs = 0;
    qint64 m_hotCues[4] = {-1, -1, -1, -1};
    QTimer* m_pomodoroTimer = nullptr;
    QTimer* m_saveStateTimer = nullptr;
    int m_pomodoroMode = 0; // 0=Off, 1=Focus, 2=Break
    int m_pomodoroRemainingSec = 0;
    int m_pomodoroFocusMinutes = 25;
    int m_pomodoroBreakMinutes = 5;
    QTimer* m_listeningStatsTimer = nullptr;
    QHash<QString, int> m_trackPlayCounts;
    qint64 m_totalListeningSeconds = 0;

    static QString resolveDefaultMusicPath();
    void loadListeningStats();
    void saveListeningStats();
    void requestWaveformForCurrentTrack();
    void rebuildParsedLyrics();
    void recomputeSongMap();
    void loadHotCuesForCurrentTrack();
    void saveHotCuesForCurrentTrack();
    void updateCurrentLyricLine(qint64 posMs);
    void enforceAbLoop(qint64 rawPosMs);
    void updatePomodoroTick();
    void rebuildShuffleBag();
    int popNextShuffleIndex();
    void playAtInternal(int index, bool recordHistory);
    void syncEffectiveVolume();
    void loadActiveAlbumArtForPath(const QString &path);
    void resumeCrossfadeIfPaused();
    void loadAutoMixCatalog(const QString &musicDirPath);
    void applyAutoMixMetaToSong(const QString &filePath, SongMeta &meta) const;
    int peekNextTrackIndex() const;
    void finishCrossfadeTransition(bool resetIncomingRate = true);
    void startCrossfadeTransition();
    void updateCrossfadeTick();
    void updateSleepTimerTick();
    void updateDominantColor();
    void setAlbumArt(const QPixmap &pix);
    void loadFavorites();
    void saveFavorites();
    void loadTheme();
    void saveTheme();
    void loadSessionState();
    void saveSessionState();
    void scheduleSaveSessionState();
    void updatePrecisePosition();
    void loadLatencyOffset();
    void saveLatencyOffset();
    bool resolveStudioMasteringPaths(QString &outPythonExe, QString &outScriptPath, QString &outRepoRoot) const;
    QString stageTrackIntoLibraryDir(const QString &sourceFilePath) const;
    void startNextStudioIngestJob();
    void handleStudioIngestFinished(int exitCode, QProcess::ExitStatus exitStatus);

    QProcess *m_studioIngestProcess = nullptr;
    QStringList m_studioIngestQueue;
    QString m_activeStudioIngestFile;
    QString m_studioIngestLog;
    bool m_aiIngestActive = false;
    bool m_autoStudioIngestOnDrop = true;
    QString m_aiIngestStatus;

    // Dual-Engine AI Karaoke Stem Pipeline (Demucs GPU + Zero-Phase DSP)
    QProcess *m_karaokeStemProcess = nullptr;
    QString m_activeKaraokeStemTrack;
    QString m_activeKaraokeStemOutPath;
    QString m_karaokeStemLog;
    bool m_karaokeModeEnabled = false;
    bool m_usingAiKaraokeStem = false;
    bool m_karaokeStemGenerating = false;
    qint64 m_pendingStemSwapPosMs = -1;
    bool m_pendingStemSwapPlay = false;

    bool resolveKaraokeStemPaths(QString &outPythonExe, QString &outScriptPath, QString &outRepoRoot) const;
    void swapActiveMediaSourceAtCurrentPos(const QString &sourcePath, bool isAiStem);
    void handleKaraokeStemFinished(int exitCode, QProcess::ExitStatus exitStatus);

private slots:
    void loadMusicIntoPlayer(QStringList &musicFiles);
    void handleMediaStatusChanged(QMediaPlayer::MediaStatus status);
    void handleMetaDataChanged();

signals:
    void musicLoadDone(QStringList &musicFiles);
    void positionChanged(qint64);
    void durationChanged(qint64);
    void precisePositionMsChanged();
    void latencyOffsetMsChanged();
    void resetProgress();
    void currentSongChanged();
    void repeatModeChanged();
    void replayChanged();
    void shuffleChanged();
    void crossfadeChanged();
    void autoMixChanged();
    void autoMixActiveChanged();
    void audioOutputDevicesChanged();
    void sleepTimerChanged();
    void volumeChanged(qreal);
    void mutedChanged(bool);
    void albumArtChanged(QPixmap);
    void playlistChanged();
    void playStateChanged(bool isPlaying);
    void deckStateChanged();
    void needleSyncModeChanged();
    void playbackRateChanged();
    void favoriteChanged();
    void themeChanged();
    void playlistDrawerWidthChanged();
    void playlistCompactModeChanged();
    void currentLyricLineChanged();
    void parsedLyricsChanged();
    void currentWaveformChanged();
    void abLoopChanged();
    void activeSceneChanged();
    void signalPathChanged();
    void pomodoroChanged();
    void pomodoroPhaseCompleted(int finishedMode);
    void aiIngestChanged();
    void listeningStatsChanged();
    void soundLabModeChanged();
    void songMapChanged();
    void chorusJumped(qint64 posMs);
    void hotCuesChanged();
    void hotCueTriggered(int slot, qint64 posMs, bool wasSet);
    void userNoticeRequested(const QString &badge, const QString &message, const QString &accentHex);
};

#endif // MUSICLOADER_H
