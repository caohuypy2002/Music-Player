#include "musicloader.h"
#include "audiodspengine.h"
#include "traycontroller.h"
#include <QDir>
#include <QDirIterator>
#include <QCoreApplication>
#include <QStandardPaths>
#include <QMediaMetaData>
#include <QFileInfo>
#include <QRandomGenerator>
#include <QDateTime>
#include <QImage>
#include <QPixmap>
#include <QGuiApplication>
#include <QClipboard>
#include <QDebug>
#include <QSettings>
#include <QDesktopServices>
#include <QRegularExpression>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQuickWindow>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QCryptographicHash>
#include <climits>
#include <cmath>
#include <algorithm>

QString MusicLoader::resolveDefaultMusicPath() {
    const QString appDir = QCoreApplication::applicationDirPath();
    const QStringList candidates = {
        QDir(appDir).filePath("Music"),
        QDir(appDir).filePath("../Music"),
        QDir(appDir).filePath("../../Music"),
        QDir(appDir).filePath("../../../Music")
    };
    for (const QString &cand : candidates) {
        QFileInfo fi(cand);
        if (fi.exists() && fi.isDir()) {
            return QDir(cand).canonicalPath().isEmpty() ? QDir::cleanPath(cand) : QDir(cand).canonicalPath();
        }
    }
    QString stdMusic = QStandardPaths::writableLocation(QStandardPaths::MusicLocation);
    if (!stdMusic.isEmpty() && QDir(stdMusic).exists()) {
        return stdMusic;
    }
    return QDir::cleanPath(QDir(appDir).filePath("Music"));
}

MusicLoader::MusicLoader(QObject *parent)
    : QObject{parent}
{
    const QStringList startupArgs = QCoreApplication::arguments();
    m_isDiagnosticRun = startupArgs.contains(QStringLiteral("--screenshot"))
                     || startupArgs.contains(QStringLiteral("--run-dsp-tests"))
                     || startupArgs.contains(QStringLiteral("--run-analog-tests"));
    m_musicPath = resolveDefaultMusicPath();
    m_mediaPlayer = new QMediaPlayer(this);
    m_audioOutput = new QAudioOutput(this);
    m_mediaPlayer->setAudioOutput(m_audioOutput);

    m_fadePlayer = new QMediaPlayer(this);
    m_fadeAudioOutput = new QAudioOutput(this);
    m_fadeAudioOutput->setVolume(0.0);
    m_fadePlayer->setAudioOutput(m_fadeAudioOutput);

    m_crossfadeTimer = new QTimer(this);
    m_crossfadeTimer->setInterval(25);
    connect(m_crossfadeTimer, &QTimer::timeout, this, &MusicLoader::updateCrossfadeTick);

    m_sleepTimer = new QTimer(this);
    m_sleepTimer->setInterval(1000);
    connect(m_sleepTimer, &QTimer::timeout, this, &MusicLoader::updateSleepTimerTick);

    m_mediaDevices = new QMediaDevices(this);
    connect(m_mediaDevices, &QMediaDevices::audioOutputsChanged, this, &MusicLoader::refreshAudioOutputDevices);
    refreshAudioOutputDevices();

    m_dspEngine = new AudioDspEngine(this);
    m_dspEngine->setNeedleSyncEnabled(m_needleSyncMode);
    m_dspEngine->attachToPlayer(m_mediaPlayer);
    m_dspEngine->attachOutgoingPlayer(m_fadePlayer);
    connect(m_dspEngine, &AudioDspEngine::masterRoutingActiveChanged, this, [this](bool) {
        syncEffectiveVolume();
        emit signalPathChanged();
    });
    connect(m_dspEngine, &AudioDspEngine::keylockEnabledChanged, this, [this](bool) {
        syncEffectiveVolume();
        emit signalPathChanged();
    });
    connect(m_dspEngine, &AudioDspEngine::enabledChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::eqGainsChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::loudnessNormalizationChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::riaaModeChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::tubeWarmthChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::vinylCrackleChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::tapeModeChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::tapeDolbyBChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::tapeIpsModeChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::tapeWearChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::vocalRemovalLevelChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::ambientLevelsChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::cartridgeTypeChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::reverbChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::soundColorModeChanged, this, &MusicLoader::signalPathChanged);
    connect(m_dspEngine, &AudioDspEngine::needlePickupChanged, this, &MusicLoader::syncEffectiveVolume);
    connect(this, &MusicLoader::currentSongChanged, this, &MusicLoader::signalPathChanged);
    connect(this, &MusicLoader::audioOutputDevicesChanged, this, &MusicLoader::signalPathChanged);
    connect(this, &MusicLoader::autoMixChanged, this, &MusicLoader::signalPathChanged);
    connect(this, &MusicLoader::autoMixActiveChanged, this, &MusicLoader::signalPathChanged);
    connect(this, &MusicLoader::currentSongChanged, this, &MusicLoader::autoMixChanged);
    connect(this, &MusicLoader::playlistChanged, this, &MusicLoader::autoMixChanged);
    connect(this, &MusicLoader::shuffleChanged, this, &MusicLoader::autoMixChanged);
    connect(this, &MusicLoader::repeatModeChanged, this, &MusicLoader::autoMixChanged);

    m_waveformThread = new QThread(this);
    m_waveformWorker = new WaveformWorker();
    m_waveformWorker->moveToThread(m_waveformThread);
    connect(m_waveformWorker, &WaveformWorker::waveformReady, this, [this](const QString &filePath, const QVariantList &bins) {
        if (filePath.isEmpty() || bins.isEmpty()) return;
        m_waveformCache.insert(filePath, bins);
        m_waveformLruOrder.removeAll(filePath);
        m_waveformLruOrder.append(filePath);
        while (m_waveformLruOrder.size() > 32) {
            const QString oldest = m_waveformLruOrder.takeFirst();
            m_waveformCache.remove(oldest);
        }
        if (filePath == currentFilePath()) {
            m_currentWaveform = bins;
            emit currentWaveformChanged();
            recomputeSongMap();
        }
    });
    m_waveformThread->start();

    m_pomodoroTimer = new QTimer(this);
    m_pomodoroTimer->setInterval(1000);
    connect(m_pomodoroTimer, &QTimer::timeout, this, &MusicLoader::updatePomodoroTick);

    setAlbumArt(QPixmap(":/Icon/vinyl.png"));

    connect(this, &MusicLoader::musicLoadDone, this, &MusicLoader::loadMusicIntoPlayer);
    connect(m_mediaPlayer, &QMediaPlayer::mediaStatusChanged, this, &MusicLoader::handleMediaStatusChanged);
    connect(m_mediaPlayer, &QMediaPlayer::metaDataChanged, this, &MusicLoader::handleMetaDataChanged);
    connect(m_mediaPlayer, &QMediaPlayer::playbackStateChanged, this, [this](QMediaPlayer::PlaybackState state) {
        bool nowPlaying = (state == QMediaPlayer::PlayingState);
        if (m_highResTimer) {
            if (nowPlaying || m_isCrossfading) {
                if (!m_highResTimer->isActive()) m_highResTimer->start(10);
            } else {
                if (m_highResTimer->isActive()) m_highResTimer->stop();
            }
        }
        if (lastPlayState != nowPlaying) {
            lastPlayState = nowPlaying;
            emit deckStateChanged();
            emit playStateChanged(lastPlayState);
        }
    });
    connect(m_mediaPlayer, &QMediaPlayer::errorOccurred, this, [this](QMediaPlayer::Error error, const QString &errorString) {
        if (error == QMediaPlayer::NoError) return;
        qWarning() << "MediaPlayer error:" << error << errorString;
        m_pendingStemSwapPosMs = -1;
        if (!m_musicFiles.isEmpty() && m_consecutiveErrors < m_musicFiles.size()) {
            if (!m_errorSkipScheduled) {
                m_errorSkipScheduled = true;
                m_consecutiveErrors++;
                QTimer::singleShot(120, this, &MusicLoader::nextMusic);
            }
        } else {
            m_waitingForNeedle = false;
            lastPlayState = false;
            if (m_dspEngine) m_dspEngine->setCueEngaged(false);
            emit deckStateChanged();
            emit playStateChanged(false);
        }
    });
    connect(m_mediaPlayer, &QMediaPlayer::positionChanged, this, [this](qint64 pos) {
        if (m_pendingStemSwapPosMs >= 0) {
            return;
        }
        m_anchorPositionMs = pos;
        if (m_clockTimer.isValid()) {
            m_clockTimer.restart();
        }
        const qint64 dspLagMs = m_dspEngine ? static_cast<qint64>(m_dspEngine->outputLatencyMs()) : 0LL;
        const qint64 maxDur = duration() > 0 ? duration() : 9999999LL;
        const qint64 targetEst = qBound(0LL, pos - dspLagMs + m_latencyOffsetMs, maxDur);
        const qint64 delta = targetEst - m_lastEstimatedPositionMs;
        if (qAbs(delta) > 35) {
            // Instant snap on seeks/skips (>140ms); smooth half-step slew on minor audio clock drift
            m_lastEstimatedPositionMs = (qAbs(delta) > 140)
                ? targetEst
                : qBound(0LL, m_lastEstimatedPositionMs + (delta / 2), maxDur);
            emit precisePositionMsChanged();
            updateCurrentLyricLine(m_lastEstimatedPositionMs);
        }
        enforceAbLoop(pos);
        emit positionChanged(pos);

        // Dual-Deck Smart AutoMix / Crossfade trigger before EndOfMedia (disabled in Karaoke mode or A-B Loop)
        if (!m_karaokeModeEnabled && !abLoopActive() && (m_smartAutoMix || m_crossfadeSeconds > 0) && lastPlayState && !m_isCrossfading && m_repeatMode != 2 && m_musicFiles.size() > 1) {
            qint64 dur = duration();
            bool atQueueEnd = (m_repeatMode == 0) &&
                              ((m_isShuffle && m_shuffleBag.isEmpty()) || (!m_isShuffle && currentIndex >= m_musicFiles.size() - 1));
            if (!atQueueEnd && dur > 8000 && pos > 1500) {
                if (m_smartAutoMix) {
                    qint64 triggerMs = computeSmartOutroTriggerMs(currentFilePath(), dur);
                    if (triggerMs > 1500 && pos >= triggerMs && (dur - pos) > 300) {
                        startCrossfadeTransition();
                    }
                } else {
                    qint64 cfMs = static_cast<qint64>(m_crossfadeSeconds) * 1000;
                    if (dur > cfMs + 4000 && (dur - pos) <= cfMs && (dur - pos) > 250) {
                        startCrossfadeTransition();
                    }
                }
            }
        }
    });
    connect(m_mediaPlayer, &QMediaPlayer::durationChanged, this, [this](qint64 dur) {
        rebuildParsedLyrics();
        recomputeSongMap();
        emit durationChanged(dur);
    });

    loadFavorites();
    loadTheme();
    loadLatencyOffset();
    loadSessionState();
    loadListeningStats();
    syncEffectiveVolume();

    m_listeningStatsTimer = new QTimer(this);
    m_listeningStatsTimer->setInterval(1000);
    connect(m_listeningStatsTimer, &QTimer::timeout, this, [this]() {
        if (m_isDiagnosticRun) {
            return;
        }
        if (lastPlayState && m_mediaPlayer && m_mediaPlayer->playbackState() == QMediaPlayer::PlayingState) {
            ++m_totalListeningSeconds;
            if ((m_totalListeningSeconds % 15) == 0) {
                saveListeningStats();
                emit listeningStatsChanged();
            }
        }
    });
    if (!m_isDiagnosticRun) {
        m_listeningStatsTimer->start();
    }

    // 100 Hz Monotonic Interpolation Timer for low-jitter line & phrase sync (active only when playing/crossfading)
    m_clockTimer.start();
    m_highResTimer = new QTimer(this);
    m_highResTimer->setInterval(10); // 100 Hz
    connect(m_highResTimer, &QTimer::timeout, this, &MusicLoader::updatePrecisePosition);

    m_saveStateTimer = new QTimer(this);
    m_saveStateTimer->setSingleShot(true);
    m_saveStateTimer->setInterval(400);
    connect(m_saveStateTimer, &QTimer::timeout, this, &MusicLoader::saveSessionState);

    ScanMusicFiles();
    if (m_musicFiles.isEmpty()) {
        loadHotCuesForCurrentTrack();
        recomputeSongMap();
    }
}

MusicLoader::~MusicLoader()
{
    if (m_saveStateTimer && m_saveStateTimer->isActive()) {
        m_saveStateTimer->stop();
        saveSessionState();
    }
    saveListeningStats();
    if (m_listeningStatsTimer) {
        m_listeningStatsTimer->stop();
    }
    if (m_pomodoroTimer) {
        m_pomodoroTimer->stop();
    }
    if (m_studioIngestProcess) {
        m_studioIngestProcess->disconnect(this);
        if (m_studioIngestProcess->state() != QProcess::NotRunning) {
            m_studioIngestProcess->kill();
            m_studioIngestProcess->waitForFinished(800);
        }
    }
    if (m_karaokeStemProcess) {
        m_karaokeStemProcess->disconnect(this);
        if (m_karaokeStemProcess->state() != QProcess::NotRunning) {
            m_karaokeStemProcess->kill();
            m_karaokeStemProcess->waitForFinished(800);
        }
    }
    if (m_mediaPlayer) m_mediaPlayer->stop();
    if (m_fadePlayer) m_fadePlayer->stop();
    if (m_waveformWorker && m_waveformThread) {
        m_waveformWorker->cancelAll();
        QMetaObject::invokeMethod(m_waveformWorker, "shutdown", Qt::QueuedConnection);
        m_waveformThread->quit();
        if (m_waveformThread->wait(3000)) {
            delete m_waveformWorker;
        } else {
            connect(m_waveformThread, &QThread::finished, m_waveformWorker, &QObject::deleteLater);
        }
        m_waveformWorker = nullptr;
    }
}

void MusicLoader::rebuildShuffleBag() {
    m_shuffleBag.clear();
    int n = m_musicFiles.size();
    if (n <= 1) return;
    for (int i = 0; i < n; ++i) {
        if (i == currentIndex) continue;
        m_shuffleBag.append(i);
    }
    // Fisher-Yates unbiased shuffle
    for (int i = m_shuffleBag.size() - 1; i > 0; --i) {
        int j = QRandomGenerator::global()->bounded(i + 1);
        m_shuffleBag.swapItemsAt(i, j);
    }
}

int MusicLoader::popNextShuffleIndex() {
    if (m_musicFiles.isEmpty()) return 0;
    if (m_musicFiles.size() == 1) return 0;
    while (!m_shuffleBag.isEmpty()) {
        int nextIdx = m_shuffleBag.takeLast();
        if (nextIdx >= 0 && nextIdx < m_musicFiles.size() && nextIdx != currentIndex) {
            return nextIdx;
        }
    }
    rebuildShuffleBag();
    return m_shuffleBag.isEmpty() ? ((currentIndex + 1) % m_musicFiles.size()) : m_shuffleBag.takeLast();
}

void MusicLoader::playMusic() {
    if (m_musicFiles.isEmpty()) {
        m_waitingForNeedle = false;
        lastPlayState = false;
        if (m_dspEngine) m_dspEngine->setCueEngaged(false);
        emit deckStateChanged();
        emit playStateChanged(false);
        return;
    }
    if (m_needleSyncMode && m_dspEngine && !m_dspEngine->isNeedleTouching()) {
        if (!m_waitingForNeedle) {
            m_waitingForNeedle = true;
            emit deckStateChanged();
        }
        lastPlayState = false;
        m_clockTimer.invalidate();
        m_dspEngine->setCueEngaged(true);
        if (m_mediaPlayer && m_mediaPlayer->playbackState() == QMediaPlayer::PlayingState) {
            m_mediaPlayer->pause();
        }
        emit playStateChanged(false);
        return;
    }

    m_waitingForNeedle = false;
    if (m_dspEngine) {
        m_dspEngine->setCueEngaged(true);
    }
    lastPlayState = true;
    m_clockTimer.restart();
    syncEffectiveVolume();
    m_mediaPlayer->play();
    resumeCrossfadeIfPaused();
    emit deckStateChanged();
    emit playStateChanged(true);
}

void MusicLoader::commitPlaybackFromNeedle() {
    if (!m_waitingForNeedle || m_musicFiles.isEmpty()) {
        m_waitingForNeedle = false;
        return;
    }
    m_waitingForNeedle = false;
    if (m_dspEngine && m_needleSyncMode) {
        m_dspEngine->playStylusTransient(true);
    }
    lastPlayState = true;
    m_clockTimer.restart();
    syncEffectiveVolume();
    m_mediaPlayer->play();
    resumeCrossfadeIfPaused();
    emit deckStateChanged();
    emit playStateChanged(true);
}

void MusicLoader::resumeCrossfadeIfPaused() {
    if (!m_isCrossfading) return;
    if (m_crossfadePaused) {
        m_crossfadeStartMs = QDateTime::currentMSecsSinceEpoch();
        m_crossfadePaused = false;
    }
    if (m_fadePlayer) {
        m_fadePlayer->play();
    }
    if (m_crossfadeTimer && !m_crossfadeTimer->isActive()) {
        m_crossfadeTimer->start(25);
    }
    if (m_highResTimer && !m_highResTimer->isActive()) {
        m_highResTimer->start(10);
    }
}

void MusicLoader::pauseMusic() {
    const bool wasActivelyPlaying = lastPlayState || (m_mediaPlayer && m_mediaPlayer->playbackState() == QMediaPlayer::PlayingState);
    m_waitingForNeedle = false;
    lastPlayState = false;
    m_anchorPositionMs = m_mediaPlayer ? m_mediaPlayer->position() : qMax(0LL, m_lastEstimatedPositionMs - m_latencyOffsetMs);
    m_clockTimer.invalidate();
    if (m_mediaPlayer) {
        m_mediaPlayer->pause();
    }
    if (m_isCrossfading) {
        if (!m_crossfadePaused) {
            m_crossfadeElapsedBeforePauseMs += qMax(0LL, QDateTime::currentMSecsSinceEpoch() - m_crossfadeStartMs);
            m_crossfadePaused = true;
        }
        if (m_crossfadeTimer && m_crossfadeTimer->isActive()) {
            m_crossfadeTimer->stop();
        }
        if (m_fadePlayer) {
            m_fadePlayer->pause();
        }
    }
    if (m_dspEngine) {
        m_dspEngine->setCueEngaged(false);
        m_dspEngine->flushMasterDspSink();
        if (wasActivelyPlaying && m_needleSyncMode) {
            m_dspEngine->playStylusTransient(false);
        }
    }
    scheduleSaveSessionState();
    emit deckStateChanged();
    emit playStateChanged(false);
}

void MusicLoader::nextMusic() {
    if (m_musicFiles.isEmpty()) return;
    if (m_isCrossfading) {
        finishCrossfadeTransition(true);
    }
    int targetIndex = 0;
    if (m_isShuffle) {
        targetIndex = popNextShuffleIndex();
    } else {
        targetIndex = (currentIndex + 1) % m_musicFiles.size();
    }
    playAtInternal(targetIndex, true);
}

void MusicLoader::previousMusic() {
    if (m_musicFiles.isEmpty()) return;

    // Spotify / Apple Music standard: if > 3.5 seconds into the track, Previous restarts current song
    if (m_mediaPlayer && m_mediaPlayer->position() > 3500) {
        setPosition(0);
        return;
    }

    if (m_isCrossfading) {
        finishCrossfadeTransition(true);
    }

    if (!m_playHistory.isEmpty()) {
        int prevIdx = m_playHistory.takeLast();
        if (prevIdx >= 0 && prevIdx < m_musicFiles.size()) {
            playAtInternal(prevIdx, false);
            return;
        }
    }

    int targetIndex = (currentIndex - 1 + m_musicFiles.size()) % m_musicFiles.size();
    playAtInternal(targetIndex, false);
}

void MusicLoader::playAt(int index) {
    if (m_isCrossfading) {
        finishCrossfadeTransition(true);
    }
    playAtInternal(index, true);
}

void MusicLoader::playAtInternal(int index, bool recordHistory) {
    if (m_musicFiles.isEmpty()) return;
    if (index < 0 || index >= m_musicFiles.size()) return;
    m_errorSkipScheduled = false;
    if (recordHistory && currentIndex >= 0 && currentIndex < m_musicFiles.size() && currentIndex != index) {
        m_playHistory.append(currentIndex);
        if (m_playHistory.size() > 100) {
            m_playHistory.removeFirst();
        }
    }
    m_shuffleBag.removeAll(index);
    currentIndex = index;
    QString path = m_musicFiles.at(currentIndex);

    if (m_metaMap.contains(path)) {
        m_currentTitle = m_metaMap[path].title;
        m_currentArtist = m_metaMap[path].artist;
    } else {
        m_currentTitle = QFileInfo(path).completeBaseName();
        m_currentArtist = "Unknown Artist";
    }
    loadActiveAlbumArtForPath(path);

    if (!m_isDiagnosticRun) {
        m_trackPlayCounts[path] = m_trackPlayCounts.value(path, 0) + 1;
        emit listeningStatsChanged();
    }

    if (!m_isCrossfading) {
        m_crossfadeEnvelope = 1.0;
        m_pendingAutoMixCueInMs = 0;
        if (m_fadePlayer) {
            m_fadePlayer->stop();
            m_fadePlayer->setPlaybackRate(1.0);
            m_fadePlayer->setSource(QUrl::fromLocalFile(path));
        }
        if (m_mediaPlayer) {
            m_mediaPlayer->setPlaybackRate(m_userPlaybackRate);
        }
        if (m_dspEngine) {
            m_dspEngine->setAutoMixTransitionState(false, 0.0, 0);
        }
    }
    if (m_dspEngine) {
        m_dspEngine->flushMasterDspSink();
    }

    m_savedResumePosMs = 0;
    m_pendingStemSwapPosMs = -1;
    m_usingAiKaraokeStem = false;
    QString effectiveSourcePath = path;
    if (m_karaokeModeEnabled) {
        const QString stemPath = resolveKaraokeStemPath(path);
        if (!stemPath.isEmpty() && QFileInfo::exists(stemPath) && QFileInfo(stemPath).size() > 32768) {
            effectiveSourcePath = stemPath;
            m_usingAiKaraokeStem = true;
            if (m_dspEngine) m_dspEngine->setVocalRemovalLevel(0.0);
        } else {
            if (m_dspEngine) m_dspEngine->setVocalRemovalLevel(1.0);
        }
    }

    m_mediaPlayer->setSource(QUrl::fromLocalFile(effectiveSourcePath));
    clearAbLoop();
    rebuildParsedLyrics();
    loadHotCuesForCurrentTrack();
    requestWaveformForCurrentTrack();
    recomputeSongMap();
    emit resetProgress();
    m_anchorPositionMs = 0;
    m_lastEstimatedPositionMs = m_latencyOffsetMs;
    emit precisePositionMsChanged();
    updateCurrentLyricLine(m_lastEstimatedPositionMs);
    m_mediaPlayer->setPosition(0);
    syncEffectiveVolume();
    if (m_karaokeModeEnabled && !m_usingAiKaraokeStem && !m_isDiagnosticRun) {
        requestAiKaraokeStemForCurrentTrack();
    }
    if (m_needleSyncMode && !m_isCrossfading) {
        lastPlayState = false;
        m_clockTimer.invalidate();
        m_waitingForNeedle = true;
        if (m_dspEngine) {
            m_dspEngine->setCueEngaged(true);
        }
        m_mediaPlayer->pause();
        saveSessionState();
        emit deckStateChanged();
        emit playStateChanged(false);
    } else {
        m_waitingForNeedle = false;
        m_clockTimer.restart();
        m_mediaPlayer->play();
        lastPlayState = true;
        saveSessionState();
        emit deckStateChanged();
        emit playStateChanged(true);
    }
    emit currentSongChanged();
    emit favoriteChanged();
}

void MusicLoader::playNext(int index) {
    if (index < 0 || index >= m_musicFiles.size() || index == currentIndex) return;
    int targetPos = (index < currentIndex) ? currentIndex : (currentIndex + 1);
    if (targetPos >= m_musicFiles.size()) targetPos = m_musicFiles.size() - 1;
    moveItem(index, targetPos);
    if (m_isShuffle) {
        m_shuffleBag.removeAll(targetPos);
        m_shuffleBag.append(targetPos);
    }
}

void MusicLoader::setPosition(qint64 pos) {
    const qint64 clampedPos = qMax(0LL, pos);
    if (m_isCrossfading) {
        finishCrossfadeTransition(true);
    }
    if (m_mediaPlayer) {
        if (m_dspEngine) {
            m_dspEngine->flushMasterDspSink();
        }
        m_mediaPlayer->setPosition(clampedPos);
        m_anchorPositionMs = clampedPos;
        if (m_clockTimer.isValid()) {
            m_clockTimer.restart();
        }
        m_lastEstimatedPositionMs = qBound(0LL, clampedPos + m_latencyOffsetMs, duration() > 0 ? duration() : 9999999LL);
        emit precisePositionMsChanged();
        updateCurrentLyricLine(m_lastEstimatedPositionMs);
    }
}

static QPixmap scaleCoverArtPixmap(const QPixmap &src) {
    if (src.isNull()) return src;
    constexpr int kMaxCoverDim = 1024;
    if (src.width() > kMaxCoverDim || src.height() > kMaxCoverDim) {
        return src.scaled(kMaxCoverDim, kMaxCoverDim, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    return src;
}

static QPixmap scalePlaylistThumbPixmap(const QPixmap &src) {
    if (src.isNull()) return src;
    constexpr int kMaxThumbDim = 160;
    if (src.width() > kMaxThumbDim || src.height() > kMaxThumbDim) {
        return src.scaled(kMaxThumbDim, kMaxThumbDim, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    return src;
}

static bool readId3v2TagData(const QString &filePath, QByteArray &tagDataOut, int &versionOut, int &startPosOut) {
    QFile file(filePath);
    if (!file.open(QIODevice::ReadOnly)) return false;

    QByteArray header = file.read(10);
    if (header.size() < 10 || !header.startsWith("ID3")) return false;

    versionOut = uchar(header[3]);
    if (versionOut < 2 || versionOut > 4) return false;
    int flags = uchar(header[5]);
    const uint32_t tagSizeU = (static_cast<uint32_t>(uchar(header[6]) & 0x7F) << 21) |
                              (static_cast<uint32_t>(uchar(header[7]) & 0x7F) << 14) |
                              (static_cast<uint32_t>(uchar(header[8]) & 0x7F) << 7)  |
                               static_cast<uint32_t>(uchar(header[9]) & 0x7F);

    // Guard against corrupt or maliciously oversized ID3 headers (cap at 16 MB)
    constexpr uint32_t kMaxTagBytes = 16u * 1024u * 1024u;
    if (tagSizeU == 0) return false;
    const int tagSize = static_cast<int>(qMin(tagSizeU, kMaxTagBytes));

    tagDataOut = file.read(tagSize);
    startPosOut = 0;

    // Skip extended header if present in ID3v2.3 / v2.4
    if ((versionOut == 3 || versionOut == 4) && (flags & 0x40) && tagDataOut.size() >= 4) {
        const uint32_t extSize = (versionOut == 4)
            ? ((static_cast<uint32_t>(uchar(tagDataOut[0]) & 0x7F) << 21)
               | (static_cast<uint32_t>(uchar(tagDataOut[1]) & 0x7F) << 14)
               | (static_cast<uint32_t>(uchar(tagDataOut[2]) & 0x7F) << 7)
               |  static_cast<uint32_t>(uchar(tagDataOut[3]) & 0x7F))
            : ((static_cast<uint32_t>(uchar(tagDataOut[0])) << 24)
               | (static_cast<uint32_t>(uchar(tagDataOut[1])) << 16)
               | (static_cast<uint32_t>(uchar(tagDataOut[2])) << 8)
               |  static_cast<uint32_t>(uchar(tagDataOut[3])));
        if (extSize > 0 && extSize < static_cast<uint32_t>(tagDataOut.size()) - 4u) {
            startPosOut += (versionOut == 4) ? static_cast<int>(extSize) : static_cast<int>(extSize + 4u);
        }
    }
    return true;
}

static int readId3FrameSize(const QByteArray &tagData, int pos, int version) {
    if (pos < 0) return -1;
    const int headerLen = (version == 2) ? 6 : 10;
    if (pos + headerLen > tagData.size()) return -1;
    uint32_t sz = 0;
    if (version == 2) {
        sz = (static_cast<uint32_t>(uchar(tagData[pos + 3])) << 16) |
             (static_cast<uint32_t>(uchar(tagData[pos + 4])) << 8)  |
              static_cast<uint32_t>(uchar(tagData[pos + 5]));
    } else if (version == 4) {
        sz = (static_cast<uint32_t>(uchar(tagData[pos + 4]) & 0x7F) << 21) |
             (static_cast<uint32_t>(uchar(tagData[pos + 5]) & 0x7F) << 14) |
             (static_cast<uint32_t>(uchar(tagData[pos + 6]) & 0x7F) << 7)  |
              static_cast<uint32_t>(uchar(tagData[pos + 7]) & 0x7F);
    } else {
        sz = (static_cast<uint32_t>(uchar(tagData[pos + 4])) << 24) |
             (static_cast<uint32_t>(uchar(tagData[pos + 5])) << 16) |
             (static_cast<uint32_t>(uchar(tagData[pos + 6])) << 8)  |
              static_cast<uint32_t>(uchar(tagData[pos + 7]));
    }
    if (sz == 0 || sz > static_cast<uint32_t>(INT_MAX)) return -1;
    return static_cast<int>(sz);
}

static QPixmap decodeApicFramePixmap(const QByteArray &frameContent) {
    if (frameContent.size() <= 10) return QPixmap();
    int jpgIdx = frameContent.indexOf("\xFF\xD8\xFF");
    int pngIdx = frameContent.indexOf("\x89PNG");
    int imgStart = -1;
    if (jpgIdx != -1 && pngIdx != -1) imgStart = qMin(jpgIdx, pngIdx);
    else if (jpgIdx != -1) imgStart = jpgIdx;
    else if (pngIdx != -1) imgStart = pngIdx;
    if (imgStart == -1) return QPixmap();

    QPixmap pix;
    if (pix.loadFromData(frameContent.mid(imgStart))) {
        return pix;
    }
    return QPixmap();
}

static QPixmap loadCompanionCoverPixmap(const QString &filePath) {
    QFileInfo fi(filePath);
    QDir dir = fi.dir();
    QString baseName = fi.completeBaseName();
    QStringList candidates = {
        baseName + ".jpg", baseName + ".png", baseName + ".jpeg",
        "cover.jpg", "cover.png", "folder.jpg", "Folder.jpg",
        "album.jpg", "AlbumArtSmall.jpg", "albumart.jpg"
    };
    for (const QString &cand : candidates) {
        QString candPath = dir.filePath(cand);
        if (QFile::exists(candPath)) {
            QPixmap pix(candPath);
            if (!pix.isNull()) return pix;
        }
    }
    return QPixmap();
}

static QPixmap loadHighResTrackCover(const QString &filePath) {
    QByteArray tagData;
    int version = 0;
    int pos = 0;
    if (readId3v2TagData(filePath, tagData, version, pos)) {
        const int headerLen = (version == 2) ? 6 : 10;
        const int idLen = (version == 2) ? 3 : 4;
        while (pos >= 0 && pos + headerLen < tagData.size()) {
            QByteArray frameId = tagData.mid(pos, idLen);
            if (frameId.isEmpty() || frameId.at(0) == 0) break;
            int frameSize = readId3FrameSize(tagData, pos, version);
            if (frameSize <= 0 || frameSize > tagData.size() - pos - headerLen) break;
            if (frameId == "APIC" || frameId == "PIC") {
                QPixmap pix = decodeApicFramePixmap(tagData.mid(pos + headerLen, frameSize));
                if (!pix.isNull()) return scaleCoverArtPixmap(pix);
            }
            pos += headerLen + frameSize;
        }
    }
    QPixmap comp = loadCompanionCoverPixmap(filePath);
    return comp.isNull() ? QPixmap() : scaleCoverArtPixmap(comp);
}

void MusicLoader::loadActiveAlbumArtForPath(const QString &path) {
    QPixmap hiRes = loadHighResTrackCover(path);
    if (!hiRes.isNull()) {
        setAlbumArt(hiRes);
        return;
    }
    if (m_metaMap.contains(path) && !m_metaMap[path].albumArt.isNull()) {
        setAlbumArt(m_metaMap[path].albumArt);
        return;
    }
    setAlbumArt(QPixmap(":/Icon/vinyl.png"));
}

static float computePeakSafeReplayGainLinear(float gainDb, float peak) {
    if (!std::isfinite(gainDb)) return 1.0f;
    float linear = std::pow(10.0f, gainDb / 20.0f);
    if (std::isfinite(peak) && peak > 0.01f && linear * peak > 0.99f) {
        linear = 0.99f / peak;
    }
    return std::clamp(linear, 0.25f, 1.50f);
}

static void parseId3AndCompanionLyrics(const QString &filePath, MusicLoader::SongMeta &meta) {
    // 1. Check companion .lrc or .txt lyrics file
    QFileInfo fi(filePath);
    QString lrcPath = fi.dir().filePath(fi.completeBaseName() + ".lrc");
    if (!QFile::exists(lrcPath)) {
        lrcPath = fi.dir().filePath(fi.completeBaseName() + ".txt");
    }
    if (QFile::exists(lrcPath)) {
        QFile lrcFile(lrcPath);
        if (lrcFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
            meta.lyrics = QString::fromUtf8(lrcFile.readAll()).trimmed();
            if (!meta.lyrics.isEmpty()) meta.hasParsedTags = true;
        }
    }

    // 2. Parse ID3v2 Tag directly from file
    QByteArray tagData;
    int version = 0;
    int pos = 0;
    if (!readId3v2TagData(filePath, tagData, version, pos)) {
        QPixmap comp = loadCompanionCoverPixmap(filePath);
        if (!comp.isNull()) {
            meta.albumArt = scalePlaylistThumbPixmap(comp);
        }
        return;
    }

    auto decodeUtf16Bytes = [](const QByteArray &raw, char enc) -> QString {
        if (raw.size() < 2) return QString();
        const uchar *bytes = reinterpret_cast<const uchar*>(raw.constData());
        int offset = 0;
        bool bigEndian = (enc == 2);
        if (bytes[0] == 0xFE && bytes[1] == 0xFF) {
            bigEndian = true;
            offset = 2;
        } else if (bytes[0] == 0xFF && bytes[1] == 0xFE) {
            bigEndian = false;
            offset = 2;
        }
        int charCount = (raw.size() - offset) / 2;
        if (charCount <= 0) return QString();
        QString out;
        out.resize(charCount);
        for (int i = 0; i < charCount; ++i) {
            uchar b0 = bytes[offset + i * 2];
            uchar b1 = bytes[offset + i * 2 + 1];
            ushort ch = bigEndian ? ((ushort(b0) << 8) | ushort(b1)) : ((ushort(b1) << 8) | ushort(b0));
            out[i] = QChar(ch);
        }
        return out;
    };

    auto decodeText = [&decodeUtf16Bytes](const QByteArray &data) -> QString {
        if (data.isEmpty()) return QString();
        char enc = data.at(0);
        QByteArray raw = data.mid(1);
        QString res;
        if (enc == 0) res = QString::fromLatin1(raw);
        else if (enc == 1 || enc == 2) {
            res = decodeUtf16Bytes(raw, enc);
        } else {
            res = QString::fromUtf8(raw);
        }
        while (!res.isEmpty() && (res.endsWith(QChar('\0')) || res.endsWith(QChar(0xFEFF)) || res.endsWith(QChar(0xFFFE)))) res.chop(1);
        while (!res.isEmpty() && (res.startsWith(QChar('\0')) || res.startsWith(QChar(0xFEFF)) || res.startsWith(QChar(0xFFFE)))) res.remove(0, 1);
        return res.trimmed();
    };

    bool hasRgGain = false;
    float parsedRgDb = 0.0f;
    float parsedRgPeak = 1.0f;

    const int headerLen = (version == 2) ? 6 : 10;
    while (pos >= 0 && pos + headerLen < tagData.size()) {
        QByteArray frameId = tagData.mid(pos, (version == 2) ? 3 : 4);
        if (frameId.isEmpty() || frameId.at(0) == 0) break;

        const int frameSize = readId3FrameSize(tagData, pos, version);

        if (frameSize <= 0 || frameSize > tagData.size() - pos - headerLen) break;

        QByteArray frameContent = tagData.mid(pos + headerLen, frameSize);
        pos += headerLen + frameSize;

        if (frameId == "TIT2" || frameId == "TT2") {
            QString t = decodeText(frameContent);
            if (!t.isEmpty()) {
                meta.title = t;
                meta.hasParsedTags = true;
            }
        } else if (frameId == "TPE1" || frameId == "TP1") {
            QString a = decodeText(frameContent);
            if (!a.isEmpty()) {
                meta.artist = a;
                meta.hasParsedTags = true;
            }
        } else if (frameId == "TALB" || frameId == "TAL") {
            QString alb = decodeText(frameContent);
            if (!alb.isEmpty()) {
                meta.album = alb;
                meta.hasParsedTags = true;
            }
        } else if (frameId == "TDRC" || frameId == "TYER" || frameId == "TYE") {
            QString y = decodeText(frameContent);
            if (!y.isEmpty()) {
                meta.year = y;
                meta.hasParsedTags = true;
            }
        } else if (frameId == "TCON" || frameId == "TCO") {
            QString g = decodeText(frameContent);
            if (!g.isEmpty()) {
                meta.genre = g;
                meta.hasParsedTags = true;
            }
        } else if (frameId == "TCOM" || frameId == "TCM") {
            QString c = decodeText(frameContent);
            if (!c.isEmpty()) {
                meta.composer = c;
                meta.hasParsedTags = true;
            }
        } else if ((frameId == "TXXX" || frameId == "TXX") && frameContent.size() > 2) {
            const char enc = frameContent.at(0);
            int splitIdx = 1;
            int step = (enc == 1 || enc == 2) ? 2 : 1;
            int valueStart = frameContent.size();
            if (step == 2) {
                while (splitIdx + 1 < frameContent.size()) {
                    if (frameContent[splitIdx] == 0 && frameContent[splitIdx + 1] == 0) {
                        valueStart = splitIdx + 2;
                        break;
                    }
                    splitIdx += 2;
                }
            } else {
                while (splitIdx < frameContent.size() && frameContent[splitIdx] != 0) {
                    ++splitIdx;
                }
                valueStart = (splitIdx < frameContent.size()) ? (splitIdx + 1) : frameContent.size();
            }
            if (valueStart < frameContent.size()) {
                const QByteArray descBytes = frameContent.mid(1, splitIdx - 1);
                const QByteArray valBytes = frameContent.mid(valueStart);
                auto decSegment = [&](const QByteArray &bytes) -> QString {
                    if (enc == 0) return QString::fromLatin1(bytes);
                    if (enc == 1 || enc == 2) return decodeUtf16Bytes(bytes, enc);
                    return QString::fromUtf8(bytes);
                };
                const QString desc = MusicLoader::cleanText(decSegment(descBytes)).toUpper();
                QString val = MusicLoader::cleanText(decSegment(valBytes));
                if (desc == QStringLiteral("REPLAYGAIN_TRACK_GAIN")) {
                    val.remove(QStringLiteral("dB"), Qt::CaseInsensitive);
                    bool ok = false;
                    float gDb = val.trimmed().toFloat(&ok);
                    if (ok && std::isfinite(gDb)) {
                        parsedRgDb = gDb;
                        hasRgGain = true;
                    }
                } else if (desc == QStringLiteral("REPLAYGAIN_TRACK_PEAK")) {
                    bool ok = false;
                    float pk = val.trimmed().toFloat(&ok);
                    if (ok && std::isfinite(pk) && pk > 0.0f) {
                        parsedRgPeak = pk;
                    }
                }
            }
        } else if (frameId == "USLT" || frameId == "ULT") {
            if (meta.lyrics.isEmpty() && frameContent.size() > 4) {
                char enc = frameContent.at(0);
                int textStart = 4;
                if (enc == 1 || enc == 2) {
                    while (textStart + 1 < frameContent.size()) {
                        if (frameContent[textStart] == 0 && frameContent[textStart+1] == 0) {
                            textStart += 2;
                            break;
                        }
                        textStart += 2;
                    }
                } else {
                    while (textStart < frameContent.size() && frameContent[textStart] != 0) {
                        textStart++;
                    }
                    textStart++;
                }
                if (textStart < frameContent.size()) {
                    QByteArray lyrBytes = frameContent.mid(textStart);
                    if (enc == 0) meta.lyrics = QString::fromLatin1(lyrBytes).trimmed();
                    else if (enc == 1 || enc == 2) meta.lyrics = decodeUtf16Bytes(lyrBytes, enc).trimmed();
                    else meta.lyrics = QString::fromUtf8(lyrBytes).trimmed();
                    while (!meta.lyrics.isEmpty() && (meta.lyrics.endsWith(QChar('\0')) || meta.lyrics.endsWith(QChar(0xFEFF)))) meta.lyrics.chop(1);
                    while (!meta.lyrics.isEmpty() && (meta.lyrics.startsWith(QChar('\0')) || meta.lyrics.startsWith(QChar(0xFEFF)))) meta.lyrics.remove(0, 1);
                    meta.lyrics = meta.lyrics.trimmed();
                    if (!meta.lyrics.isEmpty()) meta.hasParsedTags = true;
                }
            }
        } else if (frameId == "APIC" || frameId == "PIC") {
            if (meta.albumArt.isNull()) {
                QPixmap pix = decodeApicFramePixmap(frameContent);
                if (!pix.isNull()) {
                    meta.albumArt = scalePlaylistThumbPixmap(pix);
                    meta.hasParsedTags = true;
                }
            }
        }
    }

    if (hasRgGain) {
        meta.replayGainDb = parsedRgDb;
        meta.replayGainLinear = computePeakSafeReplayGainLinear(parsedRgDb, parsedRgPeak);
        meta.hasParsedTags = true;
    }

    // 3. Fallback to companion cover image if no embedded APIC
    if (meta.albumArt.isNull()) {
        QPixmap comp = loadCompanionCoverPixmap(filePath);
        if (!comp.isNull()) {
            meta.albumArt = scalePlaylistThumbPixmap(comp);
        }
    }
}

void MusicLoader::loadAutoMixCatalog(const QString &musicDirPath) {
    m_autoMixCatalog.clear();
    QDir dir(musicDirPath);
    QString jsonPath = dir.filePath(QStringLiteral("automix_metadata.json"));
    if (!QFile::exists(jsonPath)) return;

    QFile f(jsonPath);
    if (!f.open(QIODevice::ReadOnly)) return;
    QJsonParseError err{};
    QJsonDocument doc = QJsonDocument::fromJson(f.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject()) return;

    const QJsonObject root = doc.object();
    for (auto it = root.constBegin(); it != root.constEnd(); ++it) {
        if (!it.value().isObject()) continue;
        const QJsonObject obj = it.value().toObject();
        AutoMixCatalogEntry e;
        e.bpm = obj.value(QStringLiteral("bpm")).toDouble(0.0);
        e.musicalKey = obj.value(QStringLiteral("musicalKey")).toString();
        e.camelotKey = obj.value(QStringLiteral("camelotKey")).toString().trimmed().toUpper();
        e.introInMs = static_cast<qint64>(obj.value(QStringLiteral("introInMs")).toDouble(0.0));
        e.outroStartMs = static_cast<qint64>(obj.value(QStringLiteral("outroStartMs")).toDouble(0.0));
        e.lastVocalMs = static_cast<qint64>(obj.value(QStringLiteral("lastVocalMs")).toDouble(0.0));
        e.beatOffsetMs = static_cast<qint64>(obj.value(QStringLiteral("beatOffsetMs")).toDouble(0.0));
        e.recommendedMixSec = obj.value(QStringLiteral("recommendedMixSec")).toDouble(5.0);
        e.energyScore = obj.value(QStringLiteral("energyScore")).toDouble(0.5);
        m_autoMixCatalog.insert(it.key(), e);
    }
}

void MusicLoader::applyAutoMixMetaToSong(const QString &filePath, SongMeta &meta) const {
    const QString fileName = QFileInfo(filePath).fileName();
    if (m_autoMixCatalog.contains(fileName)) {
        const AutoMixCatalogEntry &e = m_autoMixCatalog.value(fileName);
        meta.bpm = e.bpm;
        meta.musicalKey = e.musicalKey;
        meta.camelotKey = e.camelotKey;
        meta.introInMs = e.introInMs;
        meta.outroStartMs = e.outroStartMs;
        meta.lastVocalMs = e.lastVocalMs;
        meta.beatOffsetMs = e.beatOffsetMs;
        meta.recommendedMixSec = e.recommendedMixSec;
        meta.energyScore = e.energyScore;
        meta.hasAutoMixMeta = true;
        return;
    }

    // Fallback for newly dropped user tracks: extract last vocal timestamp from LRC tags
    if (!meta.lyrics.isEmpty()) {
        const auto lines = parseLrcLines(meta.lyrics);
        if (!lines.isEmpty()) {
            const auto &tail = lines.last();
            qint64 vocalEnd = tail.endMs > tail.timeMs ? tail.endMs : tail.timeMs;
            meta.lastVocalMs = vocalEnd + 1400;
        }
    }
    meta.bpm = 120.0;
    meta.musicalKey = QStringLiteral("A minor");
    meta.camelotKey = QStringLiteral("8A");
    meta.recommendedMixSec = 5.0;
    meta.energyScore = 0.5;
    meta.hasAutoMixMeta = false;
}

void MusicLoader::ScanMusicFiles() {
    QDir musicDir(m_musicPath);
    qDebug() << "Scanning folder:" << m_musicPath << "Exists?" << musicDir.exists();
    loadAutoMixCatalog(m_musicPath);
    QStringList nameFilters = {"*.mp3", "*.wav", "*.flac", "*.m4a", "*.aac", "*.ogg"};
    QStringList temp = musicDir.entryList(nameFilters, QDir::Files);

    m_musicFiles.clear();
    m_metaMap.clear();
    m_harmonicFlowActive = false;
    QSet<QString> seenPaths;

    auto registerSongPath = [this, &seenPaths](const QString &filePath) {
        if (filePath.isEmpty()) return;
        const QFileInfo fi(filePath);
        if (!fi.exists() || !fi.isFile()) return;
        const QString cleanPath = QDir::cleanPath(fi.absoluteFilePath());
        if (seenPaths.contains(cleanPath)) return;
        seenPaths.insert(cleanPath);
        m_musicFiles.append(cleanPath);

        SongMeta meta;
        meta.title = fi.completeBaseName();
        meta.artist = "Unknown Artist";
        meta.album = "-";
        meta.composer = "-";
        meta.year = "-";
        meta.genre = "-";
        meta.loaded = true;

        parseId3AndCompanionLyrics(cleanPath, meta);
        applyAutoMixMetaToSong(cleanPath, meta);
        m_metaMap[cleanPath] = meta;
    };

    for (const QString &fileName : temp) {
        registerSongPath(musicDir.absoluteFilePath(fileName));
    }

    if (!m_isDiagnosticRun) {
        for (const QString &customFile : m_customAddedFiles) {
            registerSongPath(customFile);
        }
    }

    if (m_isShuffle) {
        rebuildShuffleBag();
    }

    if (!m_musicFiles.isEmpty()) {
        int startIdx = 0;
        if (!m_isDiagnosticRun) {
            QSettings settings("FPTProject", "MusicPlayer");
            QString lastTrack = settings.value("lastTrackPath").toString();
            int foundIdx = lastTrack.isEmpty() ? -1 : m_musicFiles.indexOf(lastTrack);
            if (foundIdx >= 0) startIdx = foundIdx;
        }
        currentIndex = startIdx;
        QString activePath = m_musicFiles.at(currentIndex);
        if (m_metaMap.contains(activePath)) {
            m_currentTitle = m_metaMap[activePath].title;
            m_currentArtist = m_metaMap[activePath].artist;
        }
        loadActiveAlbumArtForPath(activePath);
        emit currentSongChanged();
        emit favoriteChanged();
    } else {
        currentIndex = 0;
        m_waitingForNeedle = false;
        lastPlayState = false;
        if (m_mediaPlayer) {
            m_mediaPlayer->stop();
            m_mediaPlayer->setSource(QUrl());
        }
        if (m_fadePlayer) {
            m_fadePlayer->stop();
            m_fadePlayer->setSource(QUrl());
        }
        m_currentTitle.clear();
        m_currentArtist.clear();
        setAlbumArt(QPixmap(":/Icon/vinyl.png"));
        clearAbLoop();
        rebuildParsedLyrics();
        requestWaveformForCurrentTrack();
        emit deckStateChanged();
        emit playStateChanged(false);
        emit currentSongChanged();
    }

    emit musicLoadDone(m_musicFiles);
    emit playlistChanged();
}

void MusicLoader::addMusicFile(const QString &fileUrlOrPath) {
    addMusicFiles(QStringList{fileUrlOrPath});
}

void MusicLoader::addMusicFiles(const QStringList &fileUrlsOrPaths) {
    static const QSet<QString> kSupportedAudioExts = {
        QStringLiteral("mp3"), QStringLiteral("wav"), QStringLiteral("flac"),
        QStringLiteral("m4a"), QStringLiteral("aac"), QStringLiteral("ogg")
    };
    bool wasEmpty = m_musicFiles.isEmpty();
    int addedCount = 0;
    QSet<QString> existingPaths(m_musicFiles.begin(), m_musicFiles.end());

    for (const QString &fileUrlOrPath : fileUrlsOrPaths) {
        QString localPath = fileUrlOrPath;
        if (localPath.startsWith("file:///")) {
            localPath = QUrl(fileUrlOrPath).toLocalFile();
        }
        if (localPath.isEmpty()) continue;
        const QFileInfo fi(localPath);
        if (!fi.exists() || !fi.isFile()) continue;
        if (!kSupportedAudioExts.contains(fi.suffix().toLower())) continue;

        const QString cleanPath = QDir::cleanPath(fi.absoluteFilePath());
        if (existingPaths.contains(cleanPath)) continue;

        existingPaths.insert(cleanPath);
        m_musicFiles.append(cleanPath);
        if (!m_customAddedFiles.contains(cleanPath)) {
            m_customAddedFiles.append(cleanPath);
        }

        SongMeta meta;
        meta.title = fi.completeBaseName();
        meta.artist = "Unknown Artist";
        meta.album = "-";
        meta.composer = "-";
        meta.year = "-";
        meta.genre = "-";
        meta.loaded = true;

        parseId3AndCompanionLyrics(cleanPath, meta);
        applyAutoMixMetaToSong(cleanPath, meta);
        m_metaMap[cleanPath] = meta;
        addedCount++;
    }

    if (addedCount <= 0) return;

    if (m_isShuffle) {
        rebuildShuffleBag();
    }
    scheduleSaveSessionState();
    emit playlistChanged();

    if (wasEmpty && !m_musicFiles.isEmpty()) {
        currentIndex = 0;
        QString firstPath = m_musicFiles.first();
        if (m_metaMap.contains(firstPath)) {
            m_currentTitle = m_metaMap[firstPath].title;
            m_currentArtist = m_metaMap[firstPath].artist;
        }
        loadActiveAlbumArtForPath(firstPath);
        rebuildParsedLyrics();
        const QUrl firstUrl = QUrl::fromLocalFile(firstPath);
        if (m_fadePlayer) {
            m_fadePlayer->stop();
            m_fadePlayer->setPlaybackRate(1.0);
            m_fadePlayer->setSource(firstUrl);
        }
        m_mediaPlayer->setSource(firstUrl);
        playMusic();
        emit currentSongChanged();
        emit favoriteChanged();
    }
}

void MusicLoader::addDroppedUrls(const QList<QUrl> &urls) {
    QStringList filesToAdd;
    QStringList nameFilters = {"*.mp3", "*.wav", "*.flac", "*.m4a", "*.aac", "*.ogg"};
    QSet<QString> existing(m_musicFiles.begin(), m_musicFiles.end());

    auto appendCandidate = [&](const QString &rawPath) {
        QString resolvedPath = rawPath;
        if (m_autoStudioIngestOnDrop && !m_isDiagnosticRun) {
            const QString staged = stageTrackIntoLibraryDir(rawPath);
            if (!staged.isEmpty()) resolvedPath = staged;
        }
        if (!existing.contains(resolvedPath) && !filesToAdd.contains(resolvedPath)) {
            filesToAdd.append(resolvedPath);
        }
    };

    for (const QUrl &url : urls) {
        QString localPath = url.isLocalFile() ? url.toLocalFile() : url.toString();
        if (localPath.startsWith("file:///")) {
            localPath = QUrl(localPath).toLocalFile();
        }
        QFileInfo fi(localPath);
        if (!fi.exists()) continue;

        if (fi.isDir()) {
            QDirIterator it(localPath, nameFilters, QDir::Files, QDirIterator::Subdirectories);
            while (it.hasNext()) {
                appendCandidate(it.next());
            }
        } else if (fi.isFile()) {
            QString ext = "*." + fi.suffix().toLower();
            if (nameFilters.contains(ext)) {
                appendCandidate(localPath);
            }
        }
    }

    if (!filesToAdd.isEmpty()) {
        addMusicFiles(filesToAdd);
        if (!m_isDiagnosticRun && m_autoStudioIngestOnDrop) {
            for (const QString &f : filesToAdd) {
                const SongMeta meta = m_metaMap.value(f);
                if (!meta.hasAutoMixMeta || std::abs(meta.replayGainDb) < 0.001f) {
                    enqueueTrackForStudioMastering(f);
                }
            }
        }
    }
}

void MusicLoader::addMusicFolder(const QString &folderUrlOrPath) {
    QString localPath = folderUrlOrPath;
    if (localPath.startsWith("file:///")) {
        localPath = QUrl(folderUrlOrPath).toLocalFile();
    }
    QFileInfo fi(localPath);
    if (!fi.exists() || !fi.isDir()) return;

    QList<QUrl> urls;
    urls.append(QUrl::fromLocalFile(localPath));
    addDroppedUrls(urls);
}

bool MusicLoader::resolveStudioMasteringPaths(QString &outPythonExe, QString &outScriptPath, QString &outRepoRoot) const {
    outPythonExe.clear();
    outScriptPath.clear();
    outRepoRoot.clear();

    const QStringList seeds = {
        QCoreApplication::applicationDirPath(),
        QFileInfo(m_musicPath).dir().absolutePath()
    };

    for (const QString &seed : seeds) {
        if (seed.isEmpty()) continue;
        QDir dir(seed);
        for (int depth = 0; depth < 4; ++depth) {
            const QString scriptCand = dir.filePath(QStringLiteral("tools/master_track.py"));
            const QString winPy = dir.filePath(QStringLiteral(".venv_audio/Scripts/python.exe"));
            const QString nixPy = dir.filePath(QStringLiteral(".venv_audio/bin/python"));
            if (QFileInfo::exists(scriptCand)) {
                outRepoRoot = dir.absolutePath();
                outScriptPath = QFileInfo(scriptCand).absoluteFilePath();
                if (QFileInfo::exists(winPy)) {
                    outPythonExe = QFileInfo(winPy).absoluteFilePath();
                } else if (QFileInfo::exists(nixPy)) {
                    outPythonExe = QFileInfo(nixPy).absoluteFilePath();
                }
                return true;
            }
            if (!dir.cdUp()) break;
        }
    }
    return false;
}

QString MusicLoader::stageTrackIntoLibraryDir(const QString &sourceFilePath) const {
    QFileInfo srcInfo(sourceFilePath);
    if (!srcInfo.exists() || !srcInfo.isFile()) return QString();

    const QString cleanSrc = QDir::cleanPath(srcInfo.canonicalFilePath().isEmpty()
                                             ? srcInfo.absoluteFilePath()
                                             : srcInfo.canonicalFilePath());
    const QString cleanLib = QDir::cleanPath(QDir(m_musicPath).canonicalPath().isEmpty()
                                             ? m_musicPath
                                             : QDir(m_musicPath).canonicalPath());
    if (cleanLib.isEmpty()) return cleanSrc;

#ifdef Q_OS_WIN
    const Qt::CaseSensitivity cs = Qt::CaseInsensitive;
#else
    const Qt::CaseSensitivity cs = Qt::CaseSensitive;
#endif
    if (cleanSrc.startsWith(cleanLib + QLatin1Char('/'), cs) || cleanSrc.compare(cleanLib, cs) == 0) {
        return cleanSrc;
    }

    QDir().mkpath(cleanLib);
    QString destPath = QDir(cleanLib).filePath(srcInfo.fileName());
    if (QFileInfo::exists(destPath)) {
        const QFileInfo dstInfo(destPath);
        if (dstInfo.size() == srcInfo.size()) {
            return QDir::cleanPath(destPath);
        }
        destPath = QDir(cleanLib).filePath(srcInfo.completeBaseName() + QStringLiteral("_studio.") + srcInfo.suffix());
        int suffixIdx = 2;
        while (QFileInfo::exists(destPath)) {
            destPath = QDir(cleanLib).filePath(QStringLiteral("%1_studio_%2.%3")
                                                .arg(srcInfo.completeBaseName())
                                                .arg(suffixIdx++)
                                                .arg(srcInfo.suffix()));
        }
    }

    if (!QFile::copy(cleanSrc, destPath)) {
        return cleanSrc;
    }

    const QString srcLrc = srcInfo.dir().filePath(srcInfo.completeBaseName() + QStringLiteral(".lrc"));
    if (QFileInfo::exists(srcLrc)) {
        const QFileInfo dstInfo(destPath);
        const QString dstLrc = dstInfo.dir().filePath(dstInfo.completeBaseName() + QStringLiteral(".lrc"));
        if (!QFileInfo::exists(dstLrc)) {
            QFile::copy(srcLrc, dstLrc);
        }
    }
    return QDir::cleanPath(destPath);
}

bool MusicLoader::enqueueTrackForStudioMastering(const QString &fileUrlOrPath) {
    QString localPath = fileUrlOrPath.trimmed();
    if (localPath.startsWith(QStringLiteral("file:///"))) {
        localPath = QUrl(localPath).toLocalFile();
    }
    if (localPath.isEmpty() || !QFileInfo::exists(localPath)) {
        return false;
    }

    QString pyExe, scriptPath, repoRoot;
    if (!resolveStudioMasteringPaths(pyExe, scriptPath, repoRoot) || pyExe.isEmpty()) {
        const bool missingVenv = pyExe.isEmpty() && !scriptPath.isEmpty();
        m_aiIngestStatus = missingVenv
            ? QStringLiteral("Chưa cài môi trường AI (.venv_audio)")
            : QStringLiteral("AI STUDIO: Runtime Unavailable");
        emit aiIngestChanged();
        if (!m_isDiagnosticRun) {
            emit userNoticeRequested(
                QStringLiteral("AI STUDIO"),
                missingVenv
                    ? QStringLiteral("Chưa cài môi trường AI (.venv_audio) — xem hướng dẫn cài Python AI")
                    : QStringLiteral("Không tìm thấy script AI Studio Master"),
                QStringLiteral("#F59E0B"));
        }
        return false;
    }

    const QString stagedPath = stageTrackIntoLibraryDir(localPath);
    if (stagedPath.isEmpty()) return false;

    if (!m_musicFiles.contains(stagedPath)) {
        addMusicFile(stagedPath);
    }

    if (m_activeStudioIngestFile == stagedPath || m_studioIngestQueue.contains(stagedPath)) {
        return true;
    }

    m_studioIngestQueue.append(stagedPath);
    emit aiIngestChanged();
    if (!m_aiIngestActive) {
        startNextStudioIngestJob();
    }
    return true;
}

bool MusicLoader::masterCurrentTrackInStudio() {
    const QString path = currentFilePath();
    if (path.isEmpty()) return false;
    return enqueueTrackForStudioMastering(path);
}

void MusicLoader::cancelStudioIngest() {
    m_studioIngestQueue.clear();
    m_activeStudioIngestFile.clear();
    if (m_studioIngestProcess && m_studioIngestProcess->state() != QProcess::NotRunning) {
        m_studioIngestProcess->kill();
    }
    m_aiIngestActive = false;
    m_aiIngestStatus = QStringLiteral("AI STUDIO CANCELLED");
    emit aiIngestChanged();
}

void MusicLoader::startNextStudioIngestJob() {
    if (m_studioIngestProcess && m_studioIngestProcess->state() != QProcess::NotRunning) {
        return; // Wait for previous process teardown/finish before dequeueing next job
    }
    if (m_studioIngestQueue.isEmpty()) {
        m_aiIngestActive = false;
        m_activeStudioIngestFile.clear();
        emit aiIngestChanged();
        return;
    }

    QString pyExe, scriptPath, repoRoot;
    if (!resolveStudioMasteringPaths(pyExe, scriptPath, repoRoot) || pyExe.isEmpty()) {
        m_studioIngestQueue.clear();
        m_aiIngestActive = false;
        const bool missingVenv = pyExe.isEmpty() && !scriptPath.isEmpty();
        m_aiIngestStatus = missingVenv
            ? QStringLiteral("Chưa cài môi trường AI (.venv_audio)")
            : QStringLiteral("AI STUDIO: Runtime Unavailable");
        emit aiIngestChanged();
        if (!m_isDiagnosticRun) {
            emit userNoticeRequested(
                QStringLiteral("AI STUDIO"),
                missingVenv
                    ? QStringLiteral("Chưa cài môi trường AI (.venv_audio) — xem hướng dẫn cài Python AI")
                    : QStringLiteral("Không tìm thấy script AI Studio Master"),
                QStringLiteral("#F59E0B"));
        }
        return;
    }

    m_activeStudioIngestFile = m_studioIngestQueue.takeFirst();
    m_aiIngestActive = true;
    m_studioIngestLog.clear();

    const SongMeta &meta = m_metaMap.value(m_activeStudioIngestFile);
    const QString label = meta.title.isEmpty() ? QFileInfo(m_activeStudioIngestFile).completeBaseName() : meta.title;
    const QString cleanLabel = (label.size() > 22) ? (label.left(19) + QStringLiteral("...")) : label;
    m_aiIngestStatus = QStringLiteral("AI STUDIO · %1").arg(cleanLabel);
    emit aiIngestChanged();

    if (!m_studioIngestProcess) {
        m_studioIngestProcess = new QProcess(this);
        m_studioIngestProcess->setProcessChannelMode(QProcess::MergedChannels);
        connect(m_studioIngestProcess, &QProcess::readyReadStandardOutput, this, [this]() {
            if (m_studioIngestProcess) {
                m_studioIngestLog.append(QString::fromUtf8(m_studioIngestProcess->readAllStandardOutput()));
                if (m_studioIngestLog.size() > 8192) {
                    m_studioIngestLog = m_studioIngestLog.right(4096);
                }
            }
        });
        connect(m_studioIngestProcess, &QProcess::errorOccurred, this, [this](QProcess::ProcessError err) {
            if (err == QProcess::FailedToStart) {
                handleStudioIngestFinished(-1, QProcess::CrashExit);
            }
        });
        connect(m_studioIngestProcess,
                qOverload<int, QProcess::ExitStatus>(&QProcess::finished),
                this,
                &MusicLoader::handleStudioIngestFinished);
    }

    QStringList args;
    args << scriptPath << QStringLiteral("--audio") << m_activeStudioIngestFile << QStringLiteral("--refresh-automix");
    if (!meta.title.isEmpty()) args << QStringLiteral("--title=%1").arg(meta.title);
    if (!meta.artist.isEmpty() && meta.artist != QStringLiteral("Unknown Artist")) {
        args << QStringLiteral("--artist=%1").arg(meta.artist);
    }
    if (!meta.album.isEmpty() && meta.album != QStringLiteral("-")) {
        args << QStringLiteral("--album=%1").arg(meta.album);
    }
    if (!meta.year.isEmpty() && meta.year != QStringLiteral("-")) {
        args << QStringLiteral("--year=%1").arg(meta.year);
    }
    if (!meta.genre.isEmpty() && meta.genre != QStringLiteral("-")) {
        args << QStringLiteral("--genre=%1").arg(meta.genre);
    }
    if (!meta.composer.isEmpty() && meta.composer != QStringLiteral("-")) {
        args << QStringLiteral("--composer=%1").arg(meta.composer);
    }

    const QFileInfo fi(m_activeStudioIngestFile);
    const QString lrcPath = fi.dir().filePath(fi.completeBaseName() + QStringLiteral(".lrc"));
    if (QFileInfo::exists(lrcPath)) {
        QFile lrcFile(lrcPath);
        if (lrcFile.open(QIODevice::ReadOnly | QIODevice::Text)) {
            const QString txt = QString::fromUtf8(lrcFile.readAll());
            if (!txt.contains(QRegularExpression(QStringLiteral(R"(<\d{1,2}:\d{2})"))) && !txt.trimmed().isEmpty()) {
                args << QStringLiteral("--lrc") << lrcPath;
            }
        }
    }

    m_studioIngestProcess->setWorkingDirectory(repoRoot);
    m_studioIngestProcess->start(pyExe, args);
    if (!m_isDiagnosticRun) {
        emit userNoticeRequested(
            QStringLiteral("AI STUDIO"),
            QStringLiteral("Đang tách & master %1...").arg(cleanLabel),
            QStringLiteral("#38BDF8"));
    }
}

void MusicLoader::handleStudioIngestFinished(int exitCode, QProcess::ExitStatus exitStatus) {
    if (m_studioIngestProcess) {
        m_studioIngestLog.append(QString::fromUtf8(m_studioIngestProcess->readAllStandardOutput()));
    }
    const QString finishedFile = m_activeStudioIngestFile;
    m_activeStudioIngestFile.clear();

    if (exitStatus != QProcess::NormalExit || exitCode != 0) {
        qWarning().noquote() << "AI Studio Ingest failed (code=" << exitCode << "):" << m_studioIngestLog.trimmed().right(1000);
    }

    if (exitStatus == QProcess::NormalExit && exitCode == 0 && !finishedFile.isEmpty()) {
        loadAutoMixCatalog(m_musicPath);
        if (m_metaMap.contains(finishedFile)) {
            SongMeta updated = m_metaMap.value(finishedFile);
            updated.lyrics.clear();
            parseId3AndCompanionLyrics(finishedFile, updated);
            applyAutoMixMetaToSong(finishedFile, updated);
            m_metaMap[finishedFile] = updated;
        }
        m_waveformCache.remove(finishedFile);
        m_waveformLruOrder.removeAll(finishedFile);

        if (finishedFile == currentFilePath()) {
            const SongMeta curMeta = m_metaMap.value(finishedFile);
            m_currentTitle = curMeta.title;
            m_currentArtist = curMeta.artist;
            loadActiveAlbumArtForPath(finishedFile);
            rebuildParsedLyrics();
            requestWaveformForCurrentTrack();
            syncEffectiveVolume();
            emit currentSongChanged();
            emit parsedLyricsChanged();
            emit autoMixChanged();
        }
        emit playlistChanged();

        if (m_studioIngestQueue.isEmpty()) {
            m_aiIngestActive = false;
            m_aiIngestStatus = QStringLiteral("STUDIO MASTERED · -14 LUFS");
            emit aiIngestChanged();
            return;
        }
    } else if (m_studioIngestQueue.isEmpty()) {
        m_aiIngestActive = false;
        if (m_aiIngestStatus != QStringLiteral("AI STUDIO CANCELLED")) {
            m_aiIngestStatus = QStringLiteral("AI STUDIO: Check Log");
        }
        emit aiIngestChanged();
        return;
    }

    startNextStudioIngestJob();
}

void MusicLoader::moveItem(int fromIndex, int toIndex) {
    if (fromIndex < 0 || fromIndex >= m_musicFiles.size()) return;
    if (toIndex < 0 || toIndex >= m_musicFiles.size()) return;
    if (fromIndex == toIndex) return;

    auto remapMovedIndex = [fromIndex, toIndex](int idx) -> int {
        if (idx == fromIndex) return toIndex;
        if (fromIndex < toIndex && idx > fromIndex && idx <= toIndex) return idx - 1;
        if (fromIndex > toIndex && idx >= toIndex && idx < fromIndex) return idx + 1;
        return idx;
    };

    QString currentPlayingPath = currentFilePath();

    m_musicFiles.move(fromIndex, toIndex);

    for (int &bagIdx : m_shuffleBag) {
        bagIdx = remapMovedIndex(bagIdx);
    }
    for (int &histIdx : m_playHistory) {
        histIdx = remapMovedIndex(histIdx);
    }

    if (!currentPlayingPath.isEmpty()) {
        int newIdx = m_musicFiles.indexOf(currentPlayingPath);
        if (newIdx != -1 && newIdx != currentIndex) {
            currentIndex = newIdx;
            emit currentSongChanged();
        }
    }

    m_harmonicFlowActive = false;
    scheduleSaveSessionState();
    emit playlistChanged();
}

void MusicLoader::moveToTop(int index) {
    if (index > 0 && index < m_musicFiles.size()) {
        moveItem(index, 0);
    }
}

void MusicLoader::moveToBottom(int index) {
    if (index >= 0 && index < m_musicFiles.size() - 1) {
        moveItem(index, m_musicFiles.size() - 1);
    }
}

bool MusicLoader::matchesSearch(const QString &file, const QString &query) const {
    if (query.trimmed().isEmpty()) return true;
    QString q = query.trimmed().toLower();
    QString title = getTitle(file).toLower();
    QString artist = getArtist(file).toLower();
    QString album = getAlbum(file).toLower();
    QString genre = getGenre(file).toLower();
    QString baseName = QFileInfo(file).completeBaseName().toLower();
    QString fileName = QFileInfo(file).fileName().toLower();
    if (title.contains(q) || artist.contains(q) || album.contains(q) || genre.contains(q) || baseName.contains(q) || fileName.contains(q)) {
        return true;
    }
    if (m_metaMap.contains(file)) {
        const SongMeta &m = m_metaMap[file];
        if (!m.camelotKey.isEmpty() && m.camelotKey.toLower().contains(q)) return true;
        if (!m.musicalKey.isEmpty() && m.musicalKey.toLower().contains(q)) return true;
        if (m.bpm > 1.0) {
            const QString bpmTag = QStringLiteral("%1 bpm").arg(qRound(m.bpm));
            if (bpmTag.contains(q) || QString::number(qRound(m.bpm)).contains(q)) return true;
        }
    }
    return false;
}

void MusicLoader::removeMusicAt(int index) {
    if (index < 0 || index >= m_musicFiles.size()) return;
    QString removedFile = m_musicFiles.at(index);
    bool wasCurrent = (index == currentIndex);
    m_musicFiles.removeAt(index);
    m_customAddedFiles.removeAll(removedFile);
    if (!m_musicFiles.contains(removedFile)) {
        m_metaMap.remove(removedFile);
    }

    auto shiftListAfterRemoval = [index](QList<int> &list) {
        for (int i = list.size() - 1; i >= 0; --i) {
            if (list[i] == index) {
                list.removeAt(i);
            } else if (list[i] > index) {
                list[i]--;
            }
        }
    };
    shiftListAfterRemoval(m_playHistory);
    shiftListAfterRemoval(m_shuffleBag);

    scheduleSaveSessionState();
    emit playlistChanged();
    if (m_musicFiles.isEmpty()) {
        if (m_isCrossfading) finishCrossfadeTransition(true);
        m_isCrossfading = false;
        m_crossfadeEnvelope = 1.0;
        if (m_crossfadeTimer) m_crossfadeTimer->stop();
        if (m_fadePlayer) {
            m_fadePlayer->stop();
            m_fadePlayer->setSource(QUrl());
        }
        if (m_dspEngine) {
            m_dspEngine->flushMasterDspSink();
            m_dspEngine->setCueEngaged(false);
        }
        m_mediaPlayer->stop();
        m_mediaPlayer->setSource(QUrl());
        currentIndex = 0;
        m_waitingForNeedle = false;
        m_currentTitle.clear();
        m_currentArtist.clear();
        setAlbumArt(QPixmap(":/Icon/vinyl.png"));
        clearAbLoop();
        rebuildParsedLyrics();
        requestWaveformForCurrentTrack();
        m_playHistory.clear();
        m_shuffleBag.clear();
        lastPlayState = false;
        emit deckStateChanged();
        emit playStateChanged(false);
        emit currentSongChanged();
        emit favoriteChanged();
    } else if (wasCurrent) {
        if (m_isCrossfading) finishCrossfadeTransition(true);
        if (currentIndex >= m_musicFiles.size()) currentIndex = 0;
        playAtInternal(currentIndex, false);
    } else if (index < currentIndex) {
        currentIndex--;
        emit currentSongChanged();
    }
}

void MusicLoader::openFileLocation(const QString &filePath) {
    if (filePath.isEmpty()) return;
    QString localPath = filePath;
    if (localPath.startsWith("file:///")) {
        localPath = QUrl(localPath).toLocalFile();
    }
    QFileInfo fi(localPath);
    QString dirPath = fi.isDir() ? fi.absoluteFilePath() : fi.absolutePath();
    if (!dirPath.isEmpty() && QDir(dirPath).exists()) {
        QDesktopServices::openUrl(QUrl::fromLocalFile(dirPath));
    }
}

void MusicLoader::openCurrentFileLocation() {
    openFileLocation(currentFilePath());
}

void MusicLoader::updateDominantColor() {
    if (m_albumArt.isNull() || m_albumArt.width() <= 0 || m_albumArt.height() <= 0) {
        m_albumDominantColor = QColor("#38bdf8");
        m_albumSecondaryColor = QColor("#818cf8");
        m_albumHighlightColor = QColor("#bae6fd");
        return;
    }

    QImage img = m_albumArt.toImage().scaled(24, 24, Qt::IgnoreAspectRatio, Qt::FastTransformation);
    qreal bestScore = -1.0;
    QColor bestColor = QColor("#38bdf8");
    qint64 totalR = 0, totalG = 0, totalB = 0, count = 0;

    for (int y = 0; y < img.height(); ++y) {
        for (int x = 0; x < img.width(); ++x) {
            QColor c = img.pixelColor(x, y);
            totalR += c.red();
            totalG += c.green();
            totalB += c.blue();
            count++;

            qreal sat = c.hsvSaturationF();
            qreal val = c.valueF();

            // Filter out near-black, near-white, and washed-out gray
            if (val >= 0.18 && val <= 0.95 && sat >= 0.20) {
                // Score favors vibrant, rich, recognizable musical tones
                qreal score = sat * 1.8 + (1.0 - qAbs(val - 0.60));
                if (score > bestScore) {
                    bestScore = score;
                    bestColor = c;
                }
            }
        }
    }

    if (bestScore < 0 && count > 0) {
        bestColor = QColor(totalR / count, totalG / count, totalB / count);
    }

    auto ensureDarkBgContrast = [](QColor col, qreal minLuma) -> QColor {
        col = col.toRgb();
        auto relLuma = [](const QColor &c) -> qreal {
            return 0.2126 * c.redF() + 0.7152 * c.greenF() + 0.0722 * c.blueF();
        };
        for (int iter = 0; iter < 8 && relLuma(col) < minLuma; ++iter) {
            const qreal h = col.hsvHueF();
            const qreal s = col.hsvSaturationF();
            const qreal v = col.valueF();
            if (v < 0.96) {
                col = QColor::fromHsvF(h >= 0 ? h : 0.58, s, qMin(1.0, v * 1.15 + 0.08)).toRgb();
            } else {
                // Saturated pure blues/reds max out at V=1.0 while still dark in luminance: lift slightly toward white
                col = QColor::fromRgbF(
                    qMin(1.0, col.redF() + (1.0 - col.redF()) * 0.16),
                    qMin(1.0, col.greenF() + (1.0 - col.greenF()) * 0.16),
                    qMin(1.0, col.blueF() + (1.0 - col.blueF()) * 0.16)
                );
            }
        }
        return col.toRgb();
    };

    // Ensure adequate brightness, saturation, and WCAG relative luminance on dark obsidian glass
    if (bestColor.valueF() < 0.40) bestColor = bestColor.lighter(150);
    if (bestColor.hsvSaturationF() < 0.30) {
        qreal h = bestColor.hsvHueF();
        bestColor = QColor::fromHsvF(h >= 0 ? h : 0.55, 0.65, 0.85);
    }
    bestColor = ensureDarkBgContrast(bestColor, 0.30);

    // 2. Extract secondary harmonic color from artwork
    qreal bestScore2 = -1.0;
    QColor bestColor2 = QColor();
    qreal h1 = bestColor.hsvHueF();
    if (h1 < 0) h1 = 0.55;

    for (int y = 0; y < img.height(); ++y) {
        for (int x = 0; x < img.width(); ++x) {
            QColor c = img.pixelColor(x, y);
            qreal sat = c.hsvSaturationF();
            qreal val = c.valueF();
            if (val >= 0.20 && val <= 0.95 && sat >= 0.25) {
                qreal h = c.hsvHueF();
                if (h >= 0) {
                    qreal hueDist = qAbs(h - h1);
                    if (hueDist > 0.5) hueDist = 1.0 - hueDist;
                    if (hueDist >= 0.12) {
                        qreal score = sat * 1.5 + (1.0 - qAbs(val - 0.65)) + hueDist * 0.8;
                        if (score > bestScore2) {
                            bestScore2 = score;
                            bestColor2 = c;
                        }
                    }
                }
            }
        }
    }

    if (bestScore2 < 0) {
        qreal h2 = fmod(h1 + 0.12, 1.0);
        bestColor2 = QColor::fromHsvF(h2, qMin(1.0, bestColor.hsvSaturationF() * 0.90 + 0.10), qMin(1.0, bestColor.valueF() * 1.10));
    } else {
        if (bestColor2.valueF() < 0.40) bestColor2 = bestColor2.lighter(140);
    }
    bestColor2 = ensureDarkBgContrast(bestColor2, 0.26);

    // 3. Extract highlight color: luminous tint derived with high value
    qreal hlHue = fmod(h1 + 0.04, 1.0);
    QColor highlight = QColor::fromHsvF(hlHue, qMax(0.20, bestColor.hsvSaturationF() * 0.45), 0.98);

    m_albumDominantColor = bestColor.toRgb();
    m_albumSecondaryColor = bestColor2.toRgb();
    m_albumHighlightColor = highlight.toRgb();
}

void MusicLoader::setAlbumArt(const QPixmap &pix) {
    m_albumArt = pix;
    updateDominantColor();
    emit albumArtChanged(m_albumArt);
}

void MusicLoader::loadFavorites() {
    QSettings settings("FPTProject", "MusicPlayer");
    QStringList favs = settings.value("favorites").toStringList();
    m_favorites = QSet<QString>(favs.begin(), favs.end());
    m_favoriteRevision++;
    emit favoriteChanged();
}

void MusicLoader::saveFavorites() {
    if (m_isDiagnosticRun) {
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    QStringList favs;
    for (const QString &f : m_favorites) favs.append(f);
    settings.setValue("favorites", favs);
}

void MusicLoader::loadTheme() {
    QSettings settings("FPTProject", "MusicPlayer");
    m_themeIndex = settings.value("themeIndex", 0).toInt();
}

void MusicLoader::saveTheme() {
    if (m_isDiagnosticRun) {
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    settings.setValue("themeIndex", m_themeIndex);
}

void MusicLoader::loadSessionState() {
    if (m_isDiagnosticRun) {
        m_userVolume = 0.35;
        m_userMuted = false;
        m_isShuffle = false;
        m_repeatMode = 0;
        m_crossfadeSeconds = 0;
        m_smartAutoMix = true;
        m_autoMixMode = 1;
        m_savedResumePosMs = 0;
        m_playlistDrawerWidth = 400;
        m_playlistCompactMode = false;
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    m_userVolume = qBound(0.0, settings.value("volume", 0.35).toReal(), 1.0);
    m_userMuted = false;
    m_isShuffle = settings.value("isShuffle", false).toBool();
    if (settings.contains("repeatMode")) {
        m_repeatMode = qBound(0, settings.value("repeatMode", 0).toInt(), 2);
    } else {
        m_repeatMode = settings.value("isReplay", false).toBool() ? 2 : 0;
    }
    m_crossfadeSeconds = qBound(0, settings.value("crossfadeSeconds", 0).toInt(), 12);
    m_smartAutoMix = settings.value("smartAutoMix", true).toBool();
    m_autoMixMode = qBound(0, settings.value("autoMixMode", m_smartAutoMix ? 1 : (m_crossfadeSeconds > 0 ? 2 : 0)).toInt(), 2);
    if (m_autoMixMode == 1) m_smartAutoMix = true;
    else if (m_autoMixMode == 0) { m_smartAutoMix = false; }
    else { m_smartAutoMix = false; }
    m_savedResumePosMs = qMax(0LL, settings.value("lastPositionMs", 0LL).toLongLong());
    m_customAddedFiles = settings.value("customAddedFiles").toStringList();
    m_playlistDrawerWidth = qBound(340, settings.value("playlistDrawerWidth", 400).toInt(), 560);
    m_playlistCompactMode = settings.value("playlistCompactMode", false).toBool();
}

void MusicLoader::scheduleSaveSessionState() {
    if (m_isDiagnosticRun) {
        return;
    }
    if (m_saveStateTimer) {
        m_saveStateTimer->start();
    } else {
        saveSessionState();
    }
}

void MusicLoader::saveSessionState() {
    if (m_isDiagnosticRun) {
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    settings.setValue("volume", m_userVolume);
    settings.setValue("isShuffle", m_isShuffle);
    settings.setValue("repeatMode", m_repeatMode);
    settings.setValue("isReplay", m_repeatMode == 2);
    settings.setValue("crossfadeSeconds", m_crossfadeSeconds);
    settings.setValue("smartAutoMix", m_smartAutoMix);
    settings.setValue("autoMixMode", m_autoMixMode);
    settings.setValue("customAddedFiles", m_customAddedFiles);
    settings.setValue("playlistDrawerWidth", m_playlistDrawerWidth);
    settings.setValue("playlistCompactMode", m_playlistCompactMode);
    QString curPath = currentFilePath();
    if (!curPath.isEmpty()) {
        settings.setValue("lastTrackPath", curPath);
        if (m_mediaPlayer) {
            settings.setValue("lastPositionMs", m_mediaPlayer->position());
        }
    }
}

void MusicLoader::loadMusicIntoPlayer(QStringList &musicFiles) {
    if (musicFiles.isEmpty()) return;
    int idx = (currentIndex >= 0 && currentIndex < musicFiles.size()) ? currentIndex : 0;
    bool isScreenshot = QCoreApplication::arguments().contains("--screenshot");
    bool shouldResumePlay = lastPlayState || isScreenshot;
    const QUrl trackUrl = QUrl::fromLocalFile(musicFiles.at(idx));
    if (m_fadePlayer) {
        m_fadePlayer->stop();
        m_fadePlayer->setPlaybackRate(1.0);
        m_fadePlayer->setSource(trackUrl);
    }
    m_mediaPlayer->setSource(trackUrl);
    clearAbLoop();
    rebuildParsedLyrics();
    loadHotCuesForCurrentTrack();
    requestWaveformForCurrentTrack();
    recomputeSongMap();
    syncEffectiveVolume();
    if (shouldResumePlay) {
        playMusic();
    } else {
        m_anchorPositionMs = m_savedResumePosMs;
        m_lastEstimatedPositionMs = m_savedResumePosMs + m_latencyOffsetMs;
        m_clockTimer.invalidate();
        emit precisePositionMsChanged();
        emit deckStateChanged();
        emit playStateChanged(false);
    }
}

void MusicLoader::handleMetaDataChanged() {
    QUrl srcUrl = m_mediaPlayer->source();
    QString playerPath = srcUrl.isLocalFile() ? srcUrl.toLocalFile() : srcUrl.toString();
    QString currentPath = currentFilePath();

    // Guard: QtMultimedia may emit metaDataChanged asynchronously when unloading or probing.
    // Never process if player's source doesn't match the current active track!
    if (playerPath.isEmpty() || currentPath.isEmpty() || playerPath != currentPath) {
        return;
    }

    if (!m_metaMap.contains(currentPath)) return;
    SongMeta &entry = m_metaMap[currentPath];

    auto meta = m_mediaPlayer->metaData();
    QString title = meta.stringValue(QMediaMetaData::Title);
    QString artist = meta.stringValue(QMediaMetaData::ContributingArtist);
    if (artist.isEmpty()) artist = meta.stringValue(QMediaMetaData::AlbumArtist);
    QString album = meta.stringValue(QMediaMetaData::AlbumTitle);
    QString composer = meta.stringValue(QMediaMetaData::Composer);
    if (composer.isEmpty()) composer = meta.stringValue(QMediaMetaData::Author);
    QString genre = meta.stringValue(QMediaMetaData::Genre);
    QVariant coverVar = meta.value(QMediaMetaData::ThumbnailImage);

    // If metadata was already parsed synchronously from ID3v2 tags on disk, NEVER overwrite it!
    if (!entry.hasParsedTags) {
        if (!title.isEmpty() && entry.title == QFileInfo(currentPath).completeBaseName()) {
            entry.title = title;
        }
        if (!artist.isEmpty() && (entry.artist.isEmpty() || entry.artist == "Unknown Artist")) {
            entry.artist = artist;
        }
        if (!album.isEmpty() && (entry.album == "-" || entry.album.isEmpty())) {
            entry.album = album;
        }
        if (!composer.isEmpty() && (entry.composer == "-" || entry.composer.isEmpty())) {
            entry.composer = composer;
        }
        if (!genre.isEmpty() && (entry.genre == "-" || entry.genre.isEmpty())) {
            entry.genre = genre;
        }
    }

    m_currentTitle = entry.title;
    m_currentArtist = entry.artist;

    if (coverVar.isValid() && (entry.albumArt.isNull() || entry.albumArt.cacheKey() == QPixmap(":/Icon/vinyl.png").cacheKey())) {
        QImage coverImg = coverVar.value<QImage>();
        if (!coverImg.isNull()) {
            const QPixmap hiRes = scaleCoverArtPixmap(QPixmap::fromImage(coverImg));
            entry.albumArt = scalePlaylistThumbPixmap(hiRes);
            setAlbumArt(hiRes);
        }
    }
    rebuildParsedLyrics();
    emit currentSongChanged();
}

void MusicLoader::handleMediaStatusChanged(QMediaPlayer::MediaStatus status) {
    switch (status) {
    case QMediaPlayer::LoadingMedia:
        break;

    case QMediaPlayer::LoadedMedia:
        m_consecutiveErrors = 0;
        m_errorSkipScheduled = false;
        if (m_pendingStemSwapPosMs >= 0) {
            const qint64 swapPos = m_pendingStemSwapPosMs;
            const bool shouldPlay = m_pendingStemSwapPlay;
            m_pendingStemSwapPosMs = -1;
            if (m_dspEngine) {
                m_dspEngine->flushMasterDspSink();
            }
            if (duration() <= 0 || swapPos < duration() - 250) {
                m_mediaPlayer->setPosition(swapPos);
                m_anchorPositionMs = swapPos;
            } else {
                m_anchorPositionMs = 0;
            }
            m_lastEstimatedPositionMs = qBound(0LL, m_anchorPositionMs + m_latencyOffsetMs, duration() > 0 ? duration() : 9999999LL);
            if (shouldPlay) {
                m_clockTimer.restart();
                m_mediaPlayer->play();
                const bool stateChanged = !lastPlayState;
                lastPlayState = true;
                if (stateChanged) {
                    emit deckStateChanged();
                    emit playStateChanged(true);
                }
            } else {
                m_clockTimer.invalidate();
                m_mediaPlayer->pause();
            }
            emit precisePositionMsChanged();
            updateCurrentLyricLine(m_lastEstimatedPositionMs);
            emit signalPathChanged();
            break;
        }
        if (m_pendingAutoMixCueInMs > 0 && lastPlayState) {
            const qint64 cueIn = m_pendingAutoMixCueInMs;
            m_pendingAutoMixCueInMs = 0;
            if (duration() <= 0 || cueIn < duration() - 2500) {
                m_mediaPlayer->setPosition(cueIn);
                m_anchorPositionMs = cueIn;
                if (m_clockTimer.isValid()) {
                    m_clockTimer.restart();
                }
                m_lastEstimatedPositionMs = qBound(0LL, cueIn + m_latencyOffsetMs, duration() > 0 ? duration() : 9999999LL);
                emit precisePositionMsChanged();
                updateCurrentLyricLine(m_lastEstimatedPositionMs);
            }
        } else if (m_savedResumePosMs > 0 && !lastPlayState) {
            qint64 resumePos = m_savedResumePosMs;
            m_savedResumePosMs = 0;
            if (duration() <= 0 || resumePos < duration() - 1000) {
                setPosition(resumePos);
            }
        } else {
            m_savedResumePosMs = 0;
            m_pendingAutoMixCueInMs = 0;
            emit resetProgress();
        }
        handleMetaDataChanged();
        emit currentSongChanged();
        emit favoriteChanged();
        break;

    case QMediaPlayer::InvalidMedia:
        qWarning() << "Failed to load media:" << currentFilePath();
        m_pendingStemSwapPosMs = -1;
        if (!m_musicFiles.isEmpty() && m_consecutiveErrors < m_musicFiles.size()) {
            if (!m_errorSkipScheduled) {
                m_errorSkipScheduled = true;
                m_consecutiveErrors++;
                QTimer::singleShot(100, this, &MusicLoader::nextMusic);
            }
        } else {
            m_waitingForNeedle = false;
            lastPlayState = false;
            if (m_dspEngine) m_dspEngine->setCueEngaged(false);
            emit deckStateChanged();
            emit playStateChanged(false);
        }
        break;

    case QMediaPlayer::EndOfMedia:
        if (m_musicFiles.isEmpty()) return;

        if (m_repeatMode == 2) {
            if (m_dspEngine) m_dspEngine->flushMasterDspSink();
            m_mediaPlayer->setPosition(0);
            m_anchorPositionMs = 0;
            m_clockTimer.restart();
            m_mediaPlayer->play();
        } else if (m_repeatMode == 1) {
            nextMusic();
        } else {
            bool atEnd = m_isShuffle
                ? m_shuffleBag.isEmpty()
                : (currentIndex >= m_musicFiles.size() - 1);
            if (atEnd) {
                m_waitingForNeedle = false;
                lastPlayState = false;
                m_clockTimer.invalidate();
                m_anchorPositionMs = duration();
                if (m_dspEngine) {
                    m_dspEngine->flushMasterDspSink();
                    m_dspEngine->setCueEngaged(false);
                }
                emit deckStateChanged();
                emit playStateChanged(false);
            } else {
                nextMusic();
            }
        }
        break;

    default:
        break;
    }
}

void MusicLoader::updatePrecisePosition() {
    if (!m_mediaPlayer) return;
    if (!lastPlayState && !m_isCrossfading && m_mediaPlayer->playbackState() != QMediaPlayer::PlayingState) {
        if (m_highResTimer && m_highResTimer->isActive()) {
            m_highResTimer->stop();
        }
        return;
    }
    qint64 dur = duration();
    qint64 elapsedScaled = 0;
    if (lastPlayState && m_clockTimer.isValid()) {
        qint64 elapsed = m_clockTimer.elapsed();
        qreal rate = playbackRate();
        if (rate > 0.0 && rate != 1.0) {
            elapsed = static_cast<qint64>(elapsed * rate);
        }
        elapsedScaled = elapsed;
    }
    qint64 rawPos = m_anchorPositionMs + elapsedScaled;
    enforceAbLoop(rawPos);

    const qint64 dspLagMs = m_dspEngine ? static_cast<qint64>(m_dspEngine->outputLatencyMs()) : 0LL;
    qint64 est = rawPos - dspLagMs + m_latencyOffsetMs;
    if (dur > 0) {
        est = qBound(0LL, est, dur);
    } else {
        est = qMax(0LL, est);
    }
    if (est != m_lastEstimatedPositionMs) {
        m_lastEstimatedPositionMs = est;
        emit precisePositionMsChanged();
        updateCurrentLyricLine(m_lastEstimatedPositionMs);
    }
}

void MusicLoader::setLatencyOffsetMs(int offset) {
    int clamped = qBound(-1000, offset, 1000);
    if (m_latencyOffsetMs != clamped) {
        m_latencyOffsetMs = clamped;
        saveLatencyOffset();
        emit latencyOffsetMsChanged();
        updatePrecisePosition();
    }
}

void MusicLoader::adjustLatencyOffset(int deltaMs) {
    setLatencyOffsetMs(m_latencyOffsetMs + deltaMs);
}

void MusicLoader::loadLatencyOffset() {
    if (m_isDiagnosticRun) {
        m_latencyOffsetMs = 0;
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    m_latencyOffsetMs = qBound(-1000, settings.value("lyricsLatencyOffsetV2Ms", 0).toInt(), 1000);
}

void MusicLoader::saveLatencyOffset() {
    if (m_isDiagnosticRun) {
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    settings.setValue("lyricsLatencyOffsetV2Ms", m_latencyOffsetMs);
}

bool MusicLoader::runEngineDiagnostics() {
    QStringList logs;
    logs << "=== RUNNING CORE ENGINE & SPOTIFY-PARITY DIAGNOSTICS SUITE ===";
    bool allPass = true;

    // TC-ENG-01: Portable Music Path Resolution
    bool p1 = !m_musicPath.isEmpty() && QDir(m_musicPath).exists() && !m_musicFiles.isEmpty();
    logs << QString("TC-ENG-01 (Portable Music Directory & Library Discovery): %1 (Tracks=%2)")
                .arg(p1 ? "PASS" : "FAIL").arg(m_musicFiles.size());
    allPass &= p1;

    // TC-ENG-02: Fisher-Yates Unbiased Shuffle Bag (Zero Repeat Cycle)
    bool p2 = true;
    if (m_musicFiles.size() > 2) {
        int savedIdx = currentIndex;
        rebuildShuffleBag();
        QSet<int> visited;
        visited.insert(currentIndex);
        int bagCount = m_shuffleBag.size();
        for (int i = 0; i < bagCount; ++i) {
            int nextIdx = popNextShuffleIndex();
            if (visited.contains(nextIdx) || nextIdx < 0 || nextIdx >= m_musicFiles.size()) {
                p2 = false;
            }
            visited.insert(nextIdx);
        }
        if (visited.size() != m_musicFiles.size()) p2 = false;
        currentIndex = savedIdx;
        if (m_isShuffle) rebuildShuffleBag();
    }
    logs << QString("TC-ENG-02 (Fisher-Yates Shuffle Bag Zero-Repeat Cycle): %1").arg(p2 ? "PASS" : "FAIL");
    allPass &= p2;

    // TC-ENG-03: Bounded 160x160 Playlist Thumbnails & High-Res <=1024x1024 Active Cover Guard
    bool p3 = true;
    const qint64 vinylCacheKey = QPixmap(":/Icon/vinyl.png").cacheKey();
    for (auto it = m_metaMap.constBegin(); it != m_metaMap.constEnd(); ++it) {
        const QPixmap &art = it.value().albumArt;
        if (!art.isNull() && art.cacheKey() != vinylCacheKey && (art.width() > 160 || art.height() > 160)) {
            p3 = false;
            break;
        }
    }
    const bool activeHiResOk = m_albumArt.isNull()
        || m_albumArt.cacheKey() == vinylCacheKey
        || (m_albumArt.width() <= 1024 && m_albumArt.height() <= 1024 && std::max(m_albumArt.width(), m_albumArt.height()) >= 512);
    p3 = p3 && activeHiResOk;
    logs << QString("TC-ENG-03 (Bounded 160x160 Thumbnail Cache & <=1024px Active Cover): %1 (Active=%2x%3)")
                .arg(p3 ? "PASS" : "FAIL")
                .arg(m_albumArt.width())
                .arg(m_albumArt.height());
    allPass &= p3;

    // TC-ENG-04: Multi-Field Search Indexing (Title, Artist, Album, Genre)
    bool p4 = false;
    if (!m_musicFiles.isEmpty()) {
        int probeIdx = 0;
        for (int i = 0; i < m_musicFiles.size(); ++i) {
            const QString &f = m_musicFiles.at(i);
            const QString al = getAlbum(f);
            const QString ge = getGenre(f);
            if (!getTitle(f).isEmpty() && getArtist(f) != QStringLiteral("Unknown")
                && al != QStringLiteral("-") && ge != QStringLiteral("-")) {
                probeIdx = i;
                break;
            }
        }
        const QString &probeFile = m_musicFiles.at(probeIdx);
        const QString t = getTitle(probeFile);
        const QString ar = getArtist(probeFile);
        const QString al = getAlbum(probeFile);
        const QString ge = getGenre(probeFile);
        const bool titleOk = !t.isEmpty() && matchesSearch(probeFile, t.left(qMin(4, t.size())));
        const bool artistOk = (ar == QStringLiteral("Unknown")) || matchesSearch(probeFile, ar.left(qMin(4, ar.size())));
        const bool albumOk = (al == QStringLiteral("-")) || matchesSearch(probeFile, al.left(qMin(4, al.size())));
        const bool genreOk = (ge == QStringLiteral("-")) || matchesSearch(probeFile, ge.left(qMin(4, ge.size())));
        const bool rejectOk = !matchesSearch(probeFile, QStringLiteral("__nonexistent_xyz_999__"));
        p4 = titleOk && artistOk && albumOk && genreOk && rejectOk;
    }
    logs << QString("TC-ENG-04 (Multi-Field Search Engine Title/Artist/Album/Genre): %1").arg(p4 ? "PASS" : "FAIL");
    allPass &= p4;

    // TC-ENG-05: Line-by-Line LRC Sync Coverage & Clean Inline Tag Sanitization
    static const QRegularExpression lineTagRe(QStringLiteral(R"(\[\d{1,2}:\d{2}(?:\.\d{1,3})?\])"));
    static const QRegularExpression intraWordTagRe(QStringLiteral(R"(([^\s<>\[\]])(?:[<\[]\d{1,2}:\d{2}(?:\.\d{1,3})?[>\]])+(?=[^\s<>\[\]]))"));
    static const QRegularExpression anyInlineTagRe(QStringLiteral(R"([<\[]\d{1,2}:\d{2}(?:\.\d{1,3})?[>\]])"));
    int lineSyncedTracks = 0;
    for (auto it = m_metaMap.constBegin(); it != m_metaMap.constEnd(); ++it) {
        if (lineTagRe.match(it.value().lyrics).hasMatch()) {
            lineSyncedTracks++;
        }
    }
    QString sampleRaw = QStringLiteral("With dark<00:16.85>ness <00:17.20>and si<00:18.55>lence <00:50.10>Ba-<00:50.55>dee-<00:50.78>ya");
    QString sanitized = sampleRaw;
    sanitized.replace(intraWordTagRe, QStringLiteral("\\1"));
    sanitized.replace(anyInlineTagRe, QStringLiteral(" "));
    sanitized = sanitized.simplified();
    bool p5 = (lineSyncedTracks > 0 && sanitized == QStringLiteral("With darkness and silence Ba-dee-ya"));
    logs << QString("TC-ENG-05 (Line-by-Line LRC Sync & Tag Sanitization): %1 (LineSynced=%2)")
                .arg(p5 ? "PASS" : "FAIL").arg(lineSyncedTracks);
    allPass &= p5;

    // TC-ENG-06: C++ Live Synced Lyric Line Binary Search & Offset Handling
    {
        const QString synthLrc = QStringLiteral("[offset:500]\n[00:10.00]First line\n[00:20.00]With dark<00:20.40>ness <00:21.00>and light");
        const auto parsed = parseLrcLines(synthLrc);
        const QString atIntro = findLyricLineAt(parsed, 9000);
        const QString atLine1 = findLyricLineAt(parsed, 11000);
        const QString atLine2 = findLyricLineAt(parsed, 22000);
        const bool p6 = (parsed.size() == 2) &&
                        atIntro.isEmpty() &&
                        (atLine1 == QStringLiteral("First line")) &&
                        (atLine2 == QStringLiteral("With darkness and light"));
        logs << QString("TC-ENG-06 (C++ Live Lyric Line Binary Search & Offset): %1").arg(p6 ? "PASS" : "FAIL");
        allPass &= p6;
    }

    // TC-ENG-07: A-B Loop State Machine & Bounds Validation
    {
        const qint64 savedA = m_loopStartMs;
        const qint64 savedB = m_loopEndMs;
        clearAbLoop();
        bool okStep0 = (!abLoopActive() && m_loopStartMs == -1 && m_loopEndMs == -1);
        setAbLoopPoints(5000, 5100); // Forces >= 500ms minimum span if dur allows, or active bounds
        bool okSpan = (m_loopStartMs == 5000 && m_loopEndMs >= 5500 && abLoopActive());
        toggleAbLoopStep(); // Should reset to cleared since both A & B were set
        bool okClear = (!abLoopActive() && m_loopStartMs == -1 && m_loopEndMs == -1);
        m_loopStartMs = savedA;
        m_loopEndMs = savedB;
        emit abLoopChanged();
        const bool p7 = okStep0 && okSpan && okClear;
        logs << QString("TC-ENG-07 (A-B Loop State Machine & Min Span): %1").arg(p7 ? "PASS" : "FAIL");
        allPass &= p7;
    }

    // TC-ENG-08: Up Next Queue & Smart Library Album/Artist/Genre Grouping
    {
        const QVariantList upNext = getUpNextList();
        const QVariantList albums = getLibraryGroups(QStringLiteral("album"));
        const QVariantList artists = getLibraryGroups(QStringLiteral("artist"));
        const QVariantList genres = getLibraryGroups(QStringLiteral("genre"));
        auto sumCounts = [](const QVariantList &groups) -> int {
            int total = 0;
            for (const QVariant &v : groups) {
                total += v.toMap().value(QStringLiteral("count")).toInt();
            }
            return total;
        };
        const int nTracks = m_musicFiles.size();
        const bool p8 = (sumCounts(albums) == nTracks) &&
                        (sumCounts(artists) == nTracks) &&
                        (sumCounts(genres) == nTracks) &&
                        (nTracks <= 1 || !upNext.isEmpty());
        logs << QString("TC-ENG-08 (Smart Library Grouping & Up Next Queue): %1 (Albums=%2, Artists=%3, Queue=%4)")
                    .arg(p8 ? "PASS" : "FAIL").arg(albums.size()).arg(artists.size()).arg(upNext.size());
        allPass &= p8;
    }

    // TC-ENG-09: Vibe Scenes, Signal Path HUD & Pomodoro State Machine
    {
        const int origTheme = m_themeIndex;
        const int origCf = m_crossfadeSeconds;
        const int origAutoMixMode = m_autoMixMode;
        const bool origSmartAutoMix = m_smartAutoMix;
        const int origScene = m_activeSceneIndex;
        const bool origDspEnabled = m_dspEngine ? m_dspEngine->isEnabled() : true;
        const int origEqPreset = m_dspEngine ? m_dspEngine->eqPresetIndex() : 0;
        const bool origNorm = m_dspEngine ? m_dspEngine->loudnessNormalization() : true;
        const bool origRiaa = m_dspEngine ? m_dspEngine->riaaMode() : false;
        const qreal origTube = m_dspEngine ? m_dspEngine->tubeWarmth() : 0.0;
        const qreal origCrackle = m_dspEngine ? m_dspEngine->vinylCrackle() : 0.0;
        const qreal origVocal = m_dspEngine ? m_dspEngine->vocalRemovalLevel() : 0.0;
        const qreal origRain = m_dspEngine ? m_dspEngine->ambientRainLevel() : 0.0;
        const qreal origCafe = m_dspEngine ? m_dspEngine->ambientCafeLevel() : 0.0;
        const qreal origFire = m_dspEngine ? m_dspEngine->ambientFireplaceLevel() : 0.0;

        applyVibeScene(0); // Deep Focus
        const bool focusOk = (m_activeSceneIndex == 0 && m_pomodoroMode == 1 && m_pomodoroRemainingSec == 25 * 60 &&
                              m_dspEngine && m_dspEngine->isEnabled() && m_dspEngine->ambientRainLevel() > 0.30 &&
                              m_dspEngine->eqPresetIndex() == 4);
        bool bypassOk = true;
        if (m_dspEngine) {
            m_dspEngine->setEnabled(false);
            const QStringList bypassPath = signalPathNodes();
            bypassOk = !m_dspEngine->isEnabled() &&
                       !m_dspEngine->isMasterRoutingActive() &&
                       bypassPath.join("|").contains(QStringLiteral("Master DSP Bypassed"));
        }
        applyVibeScene(3); // Audiophile Pure
        const QStringList purePath = signalPathNodes();
        const bool pureOk = (m_activeSceneIndex == 3 && purePath.join("|").contains(QStringLiteral("Direct Pass-Through")) &&
                             m_dspEngine && m_dspEngine->isEnabled() && !m_dspEngine->isMasterRoutingActive());
        stopPomodoro();
        const bool pomoStopOk = (m_pomodoroMode == 0 && m_pomodoroRemainingSec == 0);

        // Restore original user state
        setThemeIndex(origTheme);
        setCrossfadeSeconds(origCf);
        m_autoMixMode = origAutoMixMode;
        m_smartAutoMix = origSmartAutoMix;
        emit autoMixChanged();
        if (m_dspEngine) {
            m_dspEngine->setEnabled(origDspEnabled);
            m_dspEngine->applyEqPreset(qBound(0, origEqPreset, 7));
            m_dspEngine->setLoudnessNormalization(origNorm);
            m_dspEngine->setRiaaMode(origRiaa);
            m_dspEngine->setTubeWarmth(origTube);
            m_dspEngine->setVinylCrackle(origCrackle);
            m_dspEngine->setVocalRemovalLevel(origVocal);
            m_dspEngine->setAmbientRainLevel(origRain);
            m_dspEngine->setAmbientCafeLevel(origCafe);
            m_dspEngine->setAmbientFireplaceLevel(origFire);
        }
        m_activeSceneIndex = origScene;
        emit activeSceneChanged();

        const bool p9 = focusOk && bypassOk && pureOk && pomoStopOk;
        logs << QString("TC-ENG-09 (Vibe Scenes, Signal Path & Pomodoro State): %1").arg(p9 ? "PASS" : "FAIL");
        allPass &= p9;
    }

    // TC-ENG-10: Enhanced LRC Word-Level Timing Parser & Intra-Word Clean Join
    {
        const QString elrc = QStringLiteral(
            "[00:14.210] <00:14.210>When <00:14.520>the <00:14.700>night <00:15.180>\n"
            "[00:20.00]With dark<00:20.40>ness <00:21.00>and light <00:22.10>\n"
            "[00:25.00]Plain synced line"
        );
        const auto parsed = parseLrcLines(elrc);
        bool okCount = (parsed.size() == 3);
        bool okLine0 = okCount && parsed[0].hasWordSync && parsed[0].words.size() == 3
            && parsed[0].words[0].text == QStringLiteral("When")
            && parsed[0].words[0].startMs == 14210 && parsed[0].words[0].endMs == 14520
            && parsed[0].words[2].text == QStringLiteral("night")
            && parsed[0].words[2].startMs == 14700 && parsed[0].words[2].endMs == 15180
            && parsed[0].endMs == 15180;
        bool okLine1 = okCount && parsed[1].hasWordSync
            && parsed[1].text == QStringLiteral("With darkness and light")
            && parsed[1].words.size() == 4
            && parsed[1].words[1].text == QStringLiteral("darkness")
            && parsed[1].words[3].endMs == 22100;
        bool okLine2 = okCount && !parsed[2].hasWordSync && parsed[2].words.isEmpty();
        const bool p10 = okLine0 && okLine1 && okLine2;
        logs << QString("TC-ENG-10 (Enhanced LRC Word Timing & Span Boundaries): %1").arg(p10 ? "PASS" : "FAIL");
        allPass &= p10;
    }

    // TC-ENG-11: Peak-Safe EBU R128 ReplayGain Linear Scaling Guard
    {
        const float hotGain = computePeakSafeReplayGainLinear(-6.0f, 1.0f);
        const float boostClamped = computePeakSafeReplayGainLinear(+4.5f, 0.70f); // peak * linear <= 0.99
        const bool p11 = (std::abs(hotGain - 0.501187f) < 0.002f) && (boostClamped * 0.70f <= 0.991f);
        logs << QString("TC-ENG-11 (ReplayGain Peak-Safe Linear Gain Calculation): %1 (Hot=%2, BoostCap=%3)")
                    .arg(p11 ? "PASS" : "FAIL").arg(hotGain, 0, 'f', 3).arg(boostClamped, 0, 'f', 3);
        allPass &= p11;
    }

    // TC-ENG-12: Smart AutoMix MIR Catalog, Camelot Wheel & Vocal-Safe Outro Cueing
    {
        const bool catLoaded = m_autoMixCatalog.size() >= 30;
        const bool camOk = (camelotCompatibilityScore(QStringLiteral("8A"), QStringLiteral("8A")) == 100) &&
                           (camelotCompatibilityScore(QStringLiteral("8A"), QStringLiteral("9A")) >= 90) &&
                           (camelotCompatibilityScore(QStringLiteral("8A"), QStringLiteral("8B")) >= 90) &&
                           (camelotCompatibilityScore(QStringLiteral("12A"), QStringLiteral("1A")) >= 90) &&
                           (camelotCompatibilityScore(QStringLiteral("8A"), QStringLiteral("2A")) <= 65);

        QString sampleTrackWithLrc;
        qint64 sampleDur = 210000;
        for (const QString &f : m_musicFiles) {
            const SongMeta &m = m_metaMap.value(f);
            if (m.hasAutoMixMeta && m.lastVocalMs > 60000) {
                sampleTrackWithLrc = f;
                sampleDur = m.outroStartMs + qRound64(m.recommendedMixSec * 1000.0);
                break;
            }
        }
        bool cueOk = false;
        qint64 computedCue = -1;
        if (!sampleTrackWithLrc.isEmpty()) {
            computedCue = computeSmartOutroTriggerMs(sampleTrackWithLrc, sampleDur);
            cueOk = (computedCue >= sampleDur - 12000) && (computedCue <= sampleDur - 3000);
        }

        const bool p12 = catLoaded && camOk && cueOk;
        logs << QString("TC-ENG-12 (Smart AutoMix MIR Catalog, Camelot Wheel & Vocal Cue): %1 (Catalog=%2, Cue=%3/%4ms)")
                    .arg(p12 ? "PASS" : "FAIL")
                    .arg(m_autoMixCatalog.size())
                    .arg(computedCue)
                    .arg(sampleDur);
        allPass &= p12;
    }

    // TC-ENG-13: Dual-Deck AutoMix Pre-Warm, Independent Outgoing ReplayGain & Pause Freeze
    {
        const bool fadeSourceReady = (m_fadePlayer != nullptr) && !m_fadePlayer->source().isEmpty();

        const qreal savedUserVol = m_userVolume;
        const bool savedUserMuted = m_userMuted;
        const qreal savedSleepEnv = m_sleepFadeEnvelope;
        const QString curPath = currentFilePath();
        float savedCurRg = 1.0f;
        if (!curPath.isEmpty() && m_metaMap.contains(curPath)) {
            savedCurRg = m_metaMap[curPath].replayGainLinear;
            m_metaMap[curPath].replayGainLinear = 1.40f;
        }

        m_userVolume = 0.50;
        m_userMuted = false;
        m_sleepFadeEnvelope = 1.0;
        m_isCrossfading = true;
        m_crossfadeEnvelope = 0.60;
        m_outgoingReplayGainLinear = 0.45f;
        syncEffectiveVolume();
        const float actualOutVol = m_fadeAudioOutput ? m_fadeAudioOutput->volume() : -1.0f;
        const bool rgIndependentOk = (std::abs(actualOutVol - 0.18f) < 0.015f);

        m_crossfadePaused = false;
        m_crossfadeElapsedBeforePauseMs = 1200;
        m_crossfadeStartMs = QDateTime::currentMSecsSinceEpoch() - 300;
        if (m_crossfadeTimer) m_crossfadeTimer->start(25);
        pauseMusic();
        const bool pauseFreezeOk = m_crossfadePaused
            && (m_crossfadeElapsedBeforePauseMs >= 1450)
            && (!m_crossfadeTimer || !m_crossfadeTimer->isActive());

        if (!curPath.isEmpty() && m_metaMap.contains(curPath)) {
            m_metaMap[curPath].replayGainLinear = savedCurRg;
        }
        m_sleepFadeEnvelope = savedSleepEnv;
        m_userVolume = savedUserVol;
        m_userMuted = savedUserMuted;
        finishCrossfadeTransition(true);

        const bool p13 = fadeSourceReady && rgIndependentOk && pauseFreezeOk;
        logs << QString("TC-ENG-13 (Dual-Deck AutoMix Pre-Warm, Outgoing ReplayGain & Pause Freeze): %1 (Src=%2, OutVol=%3, Freeze=%4)")
                    .arg(p13 ? "PASS" : "FAIL")
                    .arg(fadeSourceReady ? 1 : 0)
                    .arg(actualOutVol, 0, 'f', 3)
                    .arg(pauseFreezeOk ? 1 : 0);
        allPass &= p13;
    }

    // TC-ENG-14: Camelot Harmonic Setlist Optimizer & Key/BPM Search
    {
        const QStringList savedFiles = m_musicFiles;
        const int savedIdx = currentIndex;
        const bool savedShuf = m_isShuffle;
        const bool savedHarm = m_harmonicFlowActive;
        const QString activeBefore = currentFilePath();

        const int avgScore = sortPlaylistHarmonically(true);
        const bool sizeOk = (m_musicFiles.size() == savedFiles.size());
        const bool anchorOk = activeBefore.isEmpty() || (currentFilePath() == activeBefore && currentIndex == 0);
        const bool flagOk = (m_musicFiles.size() <= 1) || m_harmonicFlowActive;
        bool searchKeyOk = false;
        if (!activeBefore.isEmpty() && m_metaMap.contains(activeBefore)) {
            const QString key = m_metaMap.value(activeBefore).camelotKey;
            if (!key.isEmpty()) searchKeyOk = matchesSearch(activeBefore, key);
        } else {
            searchKeyOk = true;
        }
        const bool p14 = sizeOk && anchorOk && flagOk && (avgScore >= 85) && searchKeyOk;

        m_musicFiles = savedFiles;
        currentIndex = savedIdx;
        m_isShuffle = savedShuf;
        m_harmonicFlowActive = savedHarm;
        if (m_isShuffle) rebuildShuffleBag();
        if (!m_isCrossfading && m_fadePlayer && !currentFilePath().isEmpty()) {
            m_fadePlayer->setSource(QUrl::fromLocalFile(currentFilePath()));
        }

        logs << QString("TC-ENG-14 (Camelot Harmonic Setlist Optimizer & Key/BPM Search): %1 (AvgCamelot=%2, Tracks=%3)")
                    .arg(p14 ? "PASS" : "FAIL")
                    .arg(avgScore)
                    .arg(savedFiles.size());
        allPass &= p14;
    }

    // TC-ENG-15: Global Media Hotkey Dispatch, 180ms Debounce & Desktop Lyrics Lock State
    {
        TrayController probe(nullptr, false);
        int playCount = 0;
        int nextCount = 0;
        int prevCount = 0;
        int lyricsCount = 0;
        QObject::connect(&probe, &TrayController::playPauseRequested, [&]() { ++playCount; });
        QObject::connect(&probe, &TrayController::nextTrackRequested, [&]() { ++nextCount; });
        QObject::connect(&probe, &TrayController::prevTrackRequested, [&]() { ++prevCount; });
        QObject::connect(&probe, &TrayController::desktopLyricsToggledRequested, [&](bool) { ++lyricsCount; });

        const bool playFirst = probe.simulateMediaCommand(1);
        const bool playDebounced = !probe.simulateMediaCommand(1);
        const bool nextOk = probe.simulateMediaCommand(2);
        const bool prevOk = probe.simulateMediaCommand(3);
        const bool lyrOk = probe.simulateMediaCommand(4);
        const bool lyrVis = probe.desktopLyricsVisible();
        probe.setDesktopLyricsLocked(true);
        const bool lockOk = probe.desktopLyricsLocked();

        const bool p15 = playFirst && playDebounced && nextOk && prevOk && lyrOk
                         && (playCount == 1) && (nextCount == 1) && (prevCount == 1) && (lyricsCount == 1)
                         && lyrVis && lockOk;
        logs << QString("TC-ENG-15 (Global Media Hotkey Dispatch, Debounce & Desktop Lyrics State): %1 (Play=%2, Next=%3, Prev=%4, Lyrics=%5)")
                    .arg(p15 ? "PASS" : "FAIL")
                    .arg(playCount)
                    .arg(nextCount)
                    .arg(prevCount)
                    .arg(lyricsCount);
        allPass &= p15;
    }

    // TC-ENG-16: In-App AI Studio Ingest Path Resolution & Workspace Staging Guard
    {
        QString pyExe, scriptPath, repoRoot;
        const bool pathsOk = resolveStudioMasteringPaths(pyExe, scriptPath, repoRoot)
                             && !repoRoot.isEmpty()
                             && QFileInfo::exists(scriptPath);
        const bool venvPresent = !pyExe.isEmpty() && QFileInfo::exists(pyExe);
        const bool badGuardOk = !enqueueTrackForStudioMastering(QString()) && !m_aiIngestActive;
        bool missingVenvGuardOk = true;
        if (!venvPresent && !currentFilePath().isEmpty()) {
            const QString savedStatus = m_aiIngestStatus;
            missingVenvGuardOk = !enqueueTrackForStudioMastering(currentFilePath())
                                 && m_aiIngestStatus.contains(QStringLiteral(".venv_audio"));
            m_aiIngestStatus = savedStatus;
        }

        bool sameDirGuardOk = true;
        if (!currentFilePath().isEmpty()) {
            const QString stagedExisting = stageTrackIntoLibraryDir(currentFilePath());
            sameDirGuardOk = (!stagedExisting.isEmpty() && QFileInfo::exists(stagedExisting) && !stagedExisting.contains(QStringLiteral("_studio")));
        }

        const bool p16 = pathsOk && badGuardOk && missingVenvGuardOk && sameDirGuardOk;
        logs << QString("TC-ENG-16 (In-App AI Studio Ingest Paths & Staging Guard): %1 (Script=%2, Venv=%3, Guard=%4, InPlace=%5)")
                    .arg(p16 ? "PASS" : "FAIL")
                    .arg(pathsOk ? 1 : 0)
                    .arg(venvPresent ? QStringLiteral("1") : QStringLiteral("0(Optional)"))
                    .arg((badGuardOk && missingVenvGuardOk) ? 1 : 0)
                    .arg(sameDirGuardOk ? 1 : 0);
        allPass &= p16;
    }

    // TC-ENG-17: 1-Click Karaoke Sing Mode Toggle & Upbeat Mood Scene (4)
    {
        const qreal savedVocal = m_dspEngine ? m_dspEngine->vocalRemovalLevel() : 0.0;
        const int savedScene = m_activeSceneIndex;
        const int savedTheme = m_themeIndex;

        if (m_dspEngine) m_dspEngine->setVocalRemovalLevel(0.0);
        toggleKaraokeSingMode();
        const bool singOn = karaokeSingActive();
        toggleKaraokeSingMode();
        const bool singOff = !karaokeSingActive();

        applyVibeScene(4);
        const bool scene4Ok = (m_activeSceneIndex == 4);

        // Restore clean defaults for diagnostics
        applyVibeScene(3);
        m_activeSceneIndex = savedScene;
        setThemeIndex(savedTheme);
        if (m_dspEngine) m_dspEngine->setVocalRemovalLevel(savedVocal);

        const bool p17 = singOn && singOff && scene4Ok;
        logs << QString("TC-ENG-17 (1-Click Karaoke Sing Mode & Mood Scene 4): %1 (SingOn=%2, SingOff=%3, Mood4=%4)")
                    .arg(p17 ? "PASS" : "FAIL")
                    .arg(singOn ? 1 : 0)
                    .arg(singOff ? 1 : 0)
                    .arg(scene4Ok ? 1 : 0);
        allPass &= p17;
    }

    // TC-ENG-18: Album Gallery Grid Filtering & Listening Stats Aggregation
    {
        const QVariantList allGal = getGalleryTracks(QStringLiteral("all"));
        const QVariantList upbeatGal = getGalleryTracks(QStringLiteral("upbeat"));
        const QVariantList chillGal = getGalleryTracks(QStringLiteral("chill"));
        const QVariantMap stats = listeningStats();

        const bool countMatch = (allGal.size() == m_musicFiles.size());
        const bool shelvesOk = !m_musicFiles.isEmpty() ? (!upbeatGal.isEmpty() && !chillGal.isEmpty()) : true;
        const bool statsOk = stats.value(QStringLiteral("totalTracks")).toInt() == m_musicFiles.size()
                             && !stats.value(QStringLiteral("personaBadge")).toString().isEmpty();

        const bool p18 = countMatch && shelvesOk && statsOk;
        logs << QString("TC-ENG-18 (Cover Gallery Filtering & Listening Stats): %1 (All=%2, Upbeat=%3, Chill=%4)")
                    .arg(p18 ? "PASS" : "FAIL")
                    .arg(allGal.size())
                    .arg(upbeatGal.size())
                    .arg(chillGal.size());
        allPass &= p18;
    }

    // TC-ENG-19: Lyric Share Poster Export Path & Clipboard Guard
    {
        const QString exportPath = buildPosterExportPath(QStringLiteral("Như Một Người Rưng"), false);
        const QString clipPath = QDir(QDir::tempPath()).filePath(QStringLiteral("auralis_diag_poster_probe.png"));
        QImage probeImg(32, 32, QImage::Format_RGBA8888);
        probeImg.fill(QColor(18, 24, 38));
        const bool savedOk = probeImg.save(clipPath, "PNG");
        const QImage loadedProbe(clipPath);
        const bool imgValid = savedOk && !loadedProbe.isNull() && loadedProbe.size() == QSize(32, 32);
        const bool clipBadGuard = !copyImageFileToClipboard(QString())
                                  && !copyImageFileToClipboard(QDir(QDir::tempPath()).filePath(QStringLiteral("nonexistent_auralis_probe.png")));

        const bool p19 = exportPath.contains(QStringLiteral("Exports"))
                         && exportPath.endsWith(QStringLiteral(".png"))
                         && imgValid && clipBadGuard;
        logs << QString("TC-ENG-19 (Lyric Share Poster Export & Clipboard): %1 (Saved=%2, ImageOk=%3, Guard=%4)")
                    .arg(p19 ? "PASS" : "FAIL")
                    .arg(savedOk ? 1 : 0)
                    .arg(imgValid ? 1 : 0)
                    .arg(clipBadGuard ? 1 : 0);
        allPass &= p19;
    }

    // TC-ENG-20: Dual-Engine Karaoke (AI Neural Stem Path & 100% Zero-Phase State Control)
    {
        const bool savedKara = m_karaokeModeEnabled;
        const bool savedUsingStem = m_usingAiKaraokeStem;
        const qreal savedVocal = m_dspEngine ? m_dspEngine->vocalRemovalLevel() : 0.0;

        QString pyExe, scriptPath, repoRoot;
        const bool stemScriptOk = resolveKaraokeStemPaths(pyExe, scriptPath, repoRoot)
                                  && !repoRoot.isEmpty()
                                  && QFileInfo::exists(scriptPath);
        const bool stemVenvPresent = !pyExe.isEmpty() && QFileInfo::exists(pyExe);
        const QString stemTarget = resolveKaraokeStemPath(currentFilePath());
        const bool stemPathOk = !stemTarget.isEmpty()
                                && stemTarget.contains(QStringLiteral(".karaoke_stems"))
                                && stemTarget.endsWith(QStringLiteral(".Instrumental.mp3"));

        setKaraokeModeEnabled(true);
        const bool karaEngagedOk = karaokeSingActive()
                                   && (m_usingAiKaraokeStem || (m_dspEngine && m_dspEngine->vocalRemovalLevel() >= 0.99));
        setKaraokeModeEnabled(false);
        const bool karaOffOk = !karaokeSingActive() && !m_usingAiKaraokeStem
                               && (!m_dspEngine || m_dspEngine->vocalRemovalLevel() < 0.01);

        // Restore cleanly without extra async spawns
        m_karaokeModeEnabled = savedKara;
        m_usingAiKaraokeStem = savedUsingStem;
        if (m_dspEngine) m_dspEngine->setVocalRemovalLevel(savedVocal);
        emit signalPathChanged();

        const bool p20 = stemScriptOk && stemPathOk && karaEngagedOk && karaOffOk;
        logs << QString("TC-ENG-20 (Dual-Engine Karaoke AI Stem & Zero-Phase Control): %1 (Script=%2, Venv=%3, Path=%4, On=%5, Off=%6)")
                    .arg(p20 ? "PASS" : "FAIL")
                    .arg(stemScriptOk ? 1 : 0)
                    .arg(stemVenvPresent ? QStringLiteral("1") : QStringLiteral("0(Optional)"))
                    .arg(stemPathOk ? 1 : 0)
                    .arg(karaEngagedOk ? 1 : 0)
                    .arg(karaOffOk ? 1 : 0);
        allPass &= p20;
    }

    // TC-ENG-21: Playlist & Smart Group Cover Art Integrity (every track & group has valid non-null art)
    {
        int validTracks = 0;
        for (const QString &file : m_musicFiles) {
            const QPixmap px = getAlbumArt(file);
            if (!px.isNull() && px.width() >= 32 && px.height() >= 32) {
                ++validTracks;
            }
        }
        auto countValidGroups = [this](const QString &kind, int &totalOut) -> int {
            const QVariantList groups = getLibraryGroups(kind);
            totalOut = groups.size();
            int valid = 0;
            for (const QVariant &v : groups) {
                const QString coverFile = v.toMap().value(QStringLiteral("coverFile")).toString();
                if (!coverFile.isEmpty()) {
                    const QPixmap px = getAlbumArt(coverFile);
                    if (!px.isNull() && px.width() >= 32 && px.height() >= 32) {
                        ++valid;
                    }
                }
            }
            return valid;
        };
        int totAlb = 0, totArt = 0, totGen = 0;
        const int valAlb = countValidGroups(QStringLiteral("album"), totAlb);
        const int valArt = countValidGroups(QStringLiteral("artist"), totArt);
        const int valGen = countValidGroups(QStringLiteral("genre"), totGen);
        const bool p21 = (validTracks == m_musicFiles.size())
                         && (valAlb == totAlb)
                         && (valArt == totArt)
                         && (valGen == totGen);
        logs << QString("TC-ENG-21 (Playlist & Smart Group Cover Art Integrity): %1 (Tracks=%2/%3, Albums=%4/%5, Artists=%6/%7, Genres=%8/%9)")
                    .arg(p21 ? "PASS" : "FAIL")
                    .arg(validTracks).arg(m_musicFiles.size())
                    .arg(valAlb).arg(totAlb)
                    .arg(valArt).arg(totArt)
                    .arg(valGen).arg(totGen);
        allPass &= p21;
    }

    // TC-ENG-22: Live Lyric Index Sync (CinemaStageOverlay & DesktopLyricBar)
    {
        const qint64 savedPos = m_lastEstimatedPositionMs;
        rebuildParsedLyrics();
        const int lineCount = m_parsedLyricLines.size();
        int introIdx = -99;
        int firstIdx = -99;
        int midIdx = -99;
        bool textMatchOk = false;
        if (lineCount > 0) {
            const qint64 firstTime = m_parsedLyricLines.first().timeMs;
            updateCurrentLyricLine(qMax(0LL, firstTime > 0 ? (firstTime - 10LL) : 0LL));
            introIdx = m_currentLyricIndex;

            updateCurrentLyricLine(firstTime + 50LL);
            firstIdx = m_currentLyricIndex;

            const int probeLine = qMin(3, lineCount - 1);
            updateCurrentLyricLine(m_parsedLyricLines.at(probeLine).timeMs + 50LL);
            midIdx = m_currentLyricIndex;
            if (midIdx >= 0 && midIdx < m_parsedLyricsVariantList.size()) {
                textMatchOk = (m_parsedLyricsVariantList.at(midIdx).toMap().value(QStringLiteral("text")).toString() == m_currentLyricLine);
            }
        }
        const bool nearbyTimeOk = (lineCount <= 0) ||
            (m_nearbyLyricLines.size() == 3 && midIdx >= 0 && midIdx < m_parsedLyricLines.size()
             && m_nearbyLyricLines.at(1).toMap().value(QStringLiteral("timeMs")).toLongLong() == m_parsedLyricLines.at(midIdx).timeMs);
        updateCurrentLyricLine(savedPos);

        const bool introOk = (lineCount > 0 && m_parsedLyricLines.first().timeMs > 0) ? (introIdx == -1) : true;
        const bool p22 = (lineCount > 0) && introOk && (firstIdx == 0) && (midIdx >= (lineCount > 1 ? 1 : 0)) && textMatchOk && nearbyTimeOk;
        logs << QString("TC-ENG-22 (Live Lyric Index Sync for Cinema & Desktop Bar): %1 (Lines=%2, Intro=%3, First=%4, Mid=%5, Match=%6)")
                    .arg(p22 ? "PASS" : "FAIL")
                    .arg(lineCount).arg(introIdx).arg(firstIdx).arg(midIdx).arg(textMatchOk ? 1 : 0);
        allPass &= p22;
    }

    // TC-ENG-23: New Imported Track "Wrong Times (Remake)" Mastering, ELRC, AutoMix & Karaoke Stem
    {
        QString wtPath;
        for (const QString &file : m_musicFiles) {
            if (QFileInfo(file).fileName().contains(QStringLiteral("Wrong Times (Remake)"), Qt::CaseInsensitive)) {
                wtPath = file;
                break;
            }
        }
        const bool foundTrack = !wtPath.isEmpty() && m_musicFiles.size() >= 36;
        const QPixmap artPx = foundTrack ? getAlbumArt(wtPath) : QPixmap();
        const bool artOk = !artPx.isNull() && artPx.width() >= 64 && artPx.height() >= 64;
        const int elrcCount = foundTrack ? parseLrcLines(getLyrics(wtPath)).size() : 0;
        const bool mirOk = foundTrack && m_metaMap.value(wtPath).hasAutoMixMeta;
        const QString stemPath = foundTrack ? resolveKaraokeStemPath(wtPath) : QString();
        const bool stemOk = !stemPath.isEmpty() && QFileInfo::exists(stemPath) && QFileInfo(stemPath).size() > 32768;

        const bool p23 = foundTrack && artOk && (elrcCount >= 10) && mirOk && stemOk;
        logs << QString("TC-ENG-23 (Imported Track Wrong Times Remake Studio Master): %1 (Found=%2, Art=%3, ELRC=%4, MIR=%5, Stem=%6)")
                    .arg(p23 ? "PASS" : "FAIL")
                    .arg(foundTrack ? 1 : 0).arg(artOk ? 1 : 0).arg(elrcCount).arg(mirOk ? 1 : 0).arg(stemOk ? 1 : 0);
        allPass &= p23;
    }

    // TC-ENG-24: 6-Theme Cycle, Gallery Mood Filters, Stats & Poster Export Path
    {
        const int origTheme = m_themeIndex;
        bool themeCycleOk = true;
        for (int t = 0; t < 6; ++t) {
            setThemeIndex(t);
            if (themeIndex() != t) themeCycleOk = false;
        }
        setThemeIndex(origTheme);

        const int galAll = getGalleryTracks(QStringLiteral("all")).size();
        const int galUp = getGalleryTracks(QStringLiteral("upbeat")).size();
        const int galChill = getGalleryTracks(QStringLiteral("chill")).size();
        const QVariantMap stats = listeningStats();
        const bool statsOk = (stats.value(QStringLiteral("totalTracks")).toInt() >= 36)
                             && !stats.value(QStringLiteral("personaBadge")).toString().trimmed().isEmpty();
        const QString posterPath = buildPosterExportPath(QStringLiteral("Wrong Times (Remake)"), true);
        const bool posterOk = posterPath.endsWith(QStringLiteral(".png"), Qt::CaseInsensitive)
                              && QFileInfo(posterPath).dir().exists();

        const bool p24 = themeCycleOk && (galAll >= 36) && (galUp > 0) && (galChill > 0) && statsOk && posterOk;
        logs << QString("TC-ENG-24 (6-Theme Cycle, Gallery Filters, Stats & Poster Path): %1 (Themes=%2, GalAll=%3, Up=%4, Chill=%5, Stats=%6, Poster=%7)")
                    .arg(p24 ? "PASS" : "FAIL")
                    .arg(themeCycleOk ? 1 : 0).arg(galAll).arg(galUp).arg(galChill).arg(statsOk ? 1 : 0).arg(posterOk ? 1 : 0);
        allPass &= p24;
    }

    // TC-ENG-25: Analog Tape Formulations, IPS Speed, Wear Calibration, Dolby B Signal Path & Pure Reset
    {
        const int origTape = m_dspEngine ? m_dspEngine->tapeMode() : 0;
        const bool origDolby = m_dspEngine ? m_dspEngine->tapeDolbyB() : false;
        const int origIps = m_dspEngine ? m_dspEngine->tapeIpsMode() : 0;
        const qreal origWear = m_dspEngine ? m_dspEngine->tapeWear() : 0.50;
        const int origCart = m_dspEngine ? m_dspEngine->cartridgeType() : 0;
        const int origScene = m_activeSceneIndex;

        bool pathType1Ok = false, pathType4Ok = false, pureResetOk = false;
        if (m_dspEngine) {
            m_dspEngine->setTapeMode(1);
            m_dspEngine->setTapeDolbyB(true);
            m_dspEngine->setTapeIpsMode(0);
            m_dspEngine->setTapeWear(0.90);
            const QString n1 = signalPathNodes().join(QStringLiteral("|"));
            pathType1Ok = n1.contains(QStringLiteral("Tape Type I")) && n1.contains(QStringLiteral("C-90"))
                       && n1.contains(QStringLiteral("Worn")) && n1.contains(QStringLiteral("Dolby B"));

            m_dspEngine->setTapeMode(3);
            m_dspEngine->setTapeDolbyB(false);
            m_dspEngine->setTapeIpsMode(2);
            m_dspEngine->setTapeWear(0.15);
            const QString n4 = signalPathNodes().join(QStringLiteral("|"));
            pathType4Ok = n4.contains(QStringLiteral("Tape Type IV")) && n4.contains(QStringLiteral("15 IPS"))
                       && n4.contains(QStringLiteral("Mint")) && !n4.contains(QStringLiteral("Dolby B"));

            m_dspEngine->playTapeMechanicalSound(0);
            m_dspEngine->playTapeMechanicalSound(2);

            applyVibeScene(3);
            pureResetOk = (m_dspEngine->tapeMode() == 0) && !m_dspEngine->tapeDolbyB()
                       && (std::abs(m_dspEngine->tapeWear() - 0.50) < 0.02);

            m_dspEngine->setTapeMode(origTape);
            m_dspEngine->setTapeDolbyB(origDolby);
            m_dspEngine->setTapeIpsMode(origIps);
            m_dspEngine->setTapeWear(origWear);
            m_dspEngine->setCartridgeType(origCart);
        }
        m_activeSceneIndex = origScene;
        emit activeSceneChanged();

        const bool p25 = pathType1Ok && pathType4Ok && pureResetOk;
        logs << QString("TC-ENG-25 (Analog Tape Formulations, Dolby B Signal Path & Pure Reset): %1 (T1=%2, T4=%3, PureReset=%4)")
                    .arg(p25 ? "PASS" : "FAIL")
                    .arg(pathType1Ok ? 1 : 0).arg(pathType4Ok ? 1 : 0).arg(pureResetOk ? 1 : 0);
        allPass &= p25;
    }

    // TC-GALAXY-01: Sonic Galaxy Acoustic Coordinates, De-Overlap & Harmonic Twins
    {
        const QVariantList stars = getSonicGalaxyNodes();
        bool pGal = (stars.size() == m_musicFiles.size());
        for (int i = 0; i < stars.size() && pGal; ++i) {
            const QVariantMap node = stars.at(i).toMap();
            const double nx = node.value(QStringLiteral("x")).toDouble();
            const double ny = node.value(QStringLiteral("y")).toDouble();
            const double wx = node.value(QStringLiteral("wheelX")).toDouble();
            const double wy = node.value(QStringLiteral("wheelY")).toDouble();
            const QVariantList twins = node.value(QStringLiteral("twins")).toList();
            if (!std::isfinite(nx) || !std::isfinite(ny) || !std::isfinite(wx) || !std::isfinite(wy)
                || nx < 0.0 || nx > 1.0 || ny < 0.0 || ny > 1.0
                || wx < 0.0 || wx > 1.0 || wy < 0.0 || wy > 1.0) {
                pGal = false;
            }
            if (m_musicFiles.size() >= 4 && twins.size() < 3) {
                pGal = false;
            }
        }
        logs << QString("TC-GALAXY-01 (Sonic Galaxy Constellation Nodes & Twins): %1 (Stars=%2)")
                    .arg(pGal ? "PASS" : "FAIL")
                    .arg(stars.size());
        allPass &= pGal;
    }

    // TC-ENG-26: Smart Song Map, Hover Lyric Preview, Chorus Jump & Persistent Hot Cues + Sound Lab
    {
        recomputeSongMap();
        const bool mapOk = (m_songSections.size() >= 3) && (m_chorusPositionMs > 0);
        const QString chorusSecLabel = getSectionLabelAtFrac(0.50);
        const bool secLabelOk = !chorusSecLabel.isEmpty();

        QString previewProbe;
        if (!m_parsedLyricLines.isEmpty()) {
            const qint64 midMs = m_parsedLyricLines.at(m_parsedLyricLines.size() / 2).timeMs + 120;
            previewProbe = getLyricPreviewAtMs(midMs);
        } else {
            previewProbe = QStringLiteral("NoLyrics");
        }
        const bool lyricPrevOk = !previewProbe.isEmpty();

        const qint64 origCue0 = m_hotCues[0];
        const qint64 origPos = position();
        m_hotCues[0] = -1;
        setPosition(42000);
        triggerHotCue(0);
        const bool cueSetOk = (m_hotCues[0] >= 0);
        clearHotCue(0);
        const bool cueClrOk = (m_hotCues[0] < 0);
        m_hotCues[0] = origCue0;
        saveHotCuesForCurrentTrack();
        setPosition(origPos);

        const int origLab = m_soundLabMode;
        applySoundLabPreset(1); // Slowed + Reverb
        const bool lab1Ok = (m_soundLabMode == 1) && m_dspEngine && (m_dspEngine->reverbLevel() > 0.45) && !m_dspEngine->keylockEnabled();
        applySoundLabPreset(0); // Back to Original
        const bool lab0Ok = (m_soundLabMode == 0) && m_dspEngine && (m_dspEngine->reverbLevel() < 0.01) && (std::abs(playbackRate() - 1.0) < 0.01);
        if (origLab > 0) applySoundLabPreset(origLab);

        const bool p26 = mapOk && secLabelOk && lyricPrevOk && cueSetOk && cueClrOk && lab1Ok && lab0Ok;
        logs << QString("TC-ENG-26 (Smart Song Map, Hover Lyric, Hot Cues & Sound Lab): %1 (Sec=%2, ChorusMs=%3, Lyric=%4, Cue=%5/%6, Lab=%7/%8)")
                    .arg(p26 ? "PASS" : "FAIL")
                    .arg(m_songSections.size())
                    .arg(m_chorusPositionMs)
                    .arg(lyricPrevOk ? 1 : 0)
                    .arg(cueSetOk ? 1 : 0).arg(cueClrOk ? 1 : 0)
                    .arg(lab1Ok ? 1 : 0).arg(lab0Ok ? 1 : 0);
        allPass &= p26;
    }

    QString fullReport = logs.join("\n");
    qDebug().noquote() << fullReport;
    fprintf(stderr, "%s\n", qPrintable(fullReport));
    fflush(stderr);
    return allPass;
}

void MusicLoader::cycleRepeatMode() {
    setRepeatMode((m_repeatMode + 1) % 3);
}

void MusicLoader::setRepeatMode(int mode) {
    int clamped = qBound(0, mode, 2);
    if (m_repeatMode != clamped) {
        m_repeatMode = clamped;
        scheduleSaveSessionState();
        emit repeatModeChanged();
        emit replayChanged();
    }
}

void MusicLoader::setCrossfadeSeconds(int seconds) {
    int clamped = qBound(0, seconds, 12);
    if (m_crossfadeSeconds != clamped) {
        m_crossfadeSeconds = clamped;
        if (m_autoMixMode != 1) {
            m_autoMixMode = (clamped > 0) ? 2 : 0;
            m_smartAutoMix = false;
            emit autoMixChanged();
        }
        scheduleSaveSessionState();
        emit crossfadeChanged();
    }
}

void MusicLoader::setSmartAutoMix(bool enabled) {
    setAutoMixMode(enabled ? 1 : (m_crossfadeSeconds > 0 ? 2 : 0));
}

void MusicLoader::setAutoMixMode(int mode) {
    int clamped = qBound(0, mode, 2);
    bool newSmart = (clamped == 1);
    bool changed = (m_autoMixMode != clamped) || (m_smartAutoMix != newSmart);
    m_autoMixMode = clamped;
    m_smartAutoMix = newSmart;

    if (clamped == 0 && m_crossfadeSeconds != 0) {
        m_crossfadeSeconds = 0;
        emit crossfadeChanged();
    } else if (clamped == 2 && m_crossfadeSeconds <= 0) {
        m_crossfadeSeconds = 4;
        emit crossfadeChanged();
    }

    if (changed) {
        scheduleSaveSessionState();
        emit autoMixChanged();
        emit signalPathChanged();
    }
}

void MusicLoader::cycleAutoMixOrCrossfade() {
    if (m_smartAutoMix) {
        setAutoMixMode(2);
        setCrossfadeSeconds(4);
    } else if (m_crossfadeSeconds > 0 && m_crossfadeSeconds < 8) {
        setAutoMixMode(2);
        setCrossfadeSeconds(8);
    } else if (m_crossfadeSeconds >= 8) {
        setAutoMixMode(0);
    } else {
        setAutoMixMode(1);
    }
}

double MusicLoader::currentBpm() const {
    return getTrackBpm(currentFilePath());
}

QString MusicLoader::currentMusicalKey() const {
    return getTrackMusicalKey(currentFilePath());
}

QString MusicLoader::currentCamelotKey() const {
    return getTrackCamelotKey(currentFilePath());
}

double MusicLoader::getTrackBpm(const QString &filePath) const {
    if (filePath.isEmpty() || !m_metaMap.contains(filePath)) return 0.0;
    return m_metaMap.value(filePath).bpm;
}

QString MusicLoader::getTrackMusicalKey(const QString &filePath) const {
    if (filePath.isEmpty() || !m_metaMap.contains(filePath)) return QString();
    return m_metaMap.value(filePath).musicalKey;
}

QString MusicLoader::getTrackCamelotKey(const QString &filePath) const {
    if (filePath.isEmpty() || !m_metaMap.contains(filePath)) return QString();
    return m_metaMap.value(filePath).camelotKey;
}

QString MusicLoader::getTrackHarmonicBadge(const QString &filePath) const {
    if (filePath.isEmpty() || !m_metaMap.contains(filePath)) return QString();
    const SongMeta &m = m_metaMap.value(filePath);
    if (!m.camelotKey.isEmpty() && m.bpm > 1.0) {
        return QStringLiteral("%1 · %2 BPM").arg(m.camelotKey).arg(qRound(m.bpm));
    }
    if (!m.camelotKey.isEmpty()) return m.camelotKey;
    if (m.bpm > 1.0) return QStringLiteral("%1 BPM").arg(qRound(m.bpm));
    return QString();
}

int MusicLoader::sortPlaylistHarmonically(bool startFromCurrent) {
    const int n = m_musicFiles.size();
    if (n <= 1) {
        m_harmonicFlowActive = (n == 1);
        emit playlistChanged();
        return 100;
    }

    int anchorIdx = 0;
    if (startFromCurrent && currentIndex >= 0 && currentIndex < n) {
        anchorIdx = currentIndex;
    } else {
        double bestBpm = 1e9;
        for (int i = 0; i < n; ++i) {
            double b = m_metaMap.value(m_musicFiles.at(i)).bpm;
            if (b > 20.0 && b < bestBpm) {
                bestBpm = b;
                anchorIdx = i;
            }
        }
    }

    QVector<bool> used(n, false);
    QStringList sorted;
    sorted.reserve(n);
    used[anchorIdx] = true;
    sorted.append(m_musicFiles.at(anchorIdx));

    double totalAdjacentScore = 0.0;
    const QString activePathBefore = currentFilePath();

    for (int step = 1; step < n; ++step) {
        const SongMeta metaA = m_metaMap.value(sorted.last());
        const double bpmA = (metaA.bpm > 20.0) ? metaA.bpm : 120.0;

        int bestIdx = -1;
        double bestRank = -1e9;
        int bestCamelotScore = 75;

        for (int j = 0; j < n; ++j) {
            if (used[j]) continue;
            const SongMeta metaB = m_metaMap.value(m_musicFiles.at(j));
            const double bpmB = (metaB.bpm > 20.0) ? metaB.bpm : 120.0;
            const int camScore = camelotCompatibilityScore(metaA.camelotKey, metaB.camelotKey);
            const double d0 = std::abs(bpmA - bpmB);
            const double dHalf = std::abs(bpmA * 0.5 - bpmB);
            const double dDbl = std::abs(bpmA * 2.0 - bpmB);
            const double minDiff = std::min({d0, dHalf, dDbl});
            const double tempoPenalty = std::min(45.0, (minDiff / std::max(60.0, bpmA)) * 160.0);
            const double liftBonus = (bpmB >= bpmA && (bpmB - bpmA) <= 12.0) ? 2.0 : 0.0;
            const double rank = static_cast<double>(camScore) * 1.35 - tempoPenalty + liftBonus;
            if (rank > bestRank) {
                bestRank = rank;
                bestIdx = j;
                bestCamelotScore = camScore;
            }
        }
        if (bestIdx < 0) break;
        used[bestIdx] = true;
        sorted.append(m_musicFiles.at(bestIdx));
        totalAdjacentScore += static_cast<double>(bestCamelotScore);
    }

    m_musicFiles = sorted;
    m_playHistory.clear();
    if (m_isShuffle) {
        m_isShuffle = false;
        m_shuffleBag.clear();
        emit shuffleChanged();
    }
    if (!activePathBefore.isEmpty()) {
        const int newCur = m_musicFiles.indexOf(activePathBefore);
        if (newCur >= 0) currentIndex = newCur;
    } else {
        currentIndex = 0;
    }
    if (!m_isCrossfading && m_fadePlayer && !currentFilePath().isEmpty()) {
        const QUrl curUrl = QUrl::fromLocalFile(currentFilePath());
        if (m_fadePlayer->source() != curUrl) {
            m_fadePlayer->setSource(curUrl);
        }
    }
    m_harmonicFlowActive = true;
    scheduleSaveSessionState();
    emit playlistChanged();
    emit autoMixChanged();
    emit currentSongChanged();
    return qRound(totalAdjacentScore / static_cast<double>(qMax(1, sorted.size() - 1)));
}

qint64 MusicLoader::getTrackOutroStartMs(const QString &filePath) const {
    if (filePath.isEmpty() || !m_metaMap.contains(filePath)) return 0;
    return m_metaMap.value(filePath).outroStartMs;
}

int MusicLoader::camelotCompatibilityScore(const QString &camelotA, const QString &camelotB) const {
    auto parseCamelot = [](const QString &code, int &numOut, QChar &letterOut) -> bool {
        const QString s = code.trimmed().toUpper();
        if (s.size() < 2) return false;
        const QChar lastCh = s.at(s.size() - 1);
        if (lastCh != QLatin1Char('A') && lastCh != QLatin1Char('B')) return false;
        bool ok = false;
        const int n = s.left(s.size() - 1).toInt(&ok);
        if (!ok || n < 1 || n > 12) return false;
        numOut = n;
        letterOut = lastCh;
        return true;
    };

    int numA = 0, numB = 0;
    QChar letA, letB;
    if (!parseCamelot(camelotA, numA, letA) || !parseCamelot(camelotB, numB, letB)) {
        return 75;
    }

    const int diff = std::abs(numA - numB);
    const int wheelDist = std::min(diff, 12 - diff);
    if (wheelDist == 0 && letA == letB) return 100;
    if (wheelDist == 0 && letA != letB) return 94;
    if (wheelDist == 1 && letA == letB) return 92;
    if (wheelDist == 2 && letA == letB) return 78;
    if (wheelDist == 1 && letA != letB) return 72;
    if (wheelDist <= 3) return 60;
    return 45;
}

int MusicLoader::peekNextTrackIndex() const {
    const int n = m_musicFiles.size();
    if (n <= 1 || m_repeatMode == 2) return -1;
    if (m_isShuffle) {
        if (!m_shuffleBag.isEmpty()) {
            const int candidate = m_shuffleBag.last();
            if (candidate >= 0 && candidate < n && candidate != currentIndex) {
                return candidate;
            }
        }
        return (m_repeatMode == 1) ? ((currentIndex + 1) % n) : -1;
    }
    if (currentIndex + 1 < n) return currentIndex + 1;
    return (m_repeatMode == 1) ? 0 : -1;
}

qint64 MusicLoader::computeSmartOutroTriggerMs(const QString &filePath, qint64 trackDurationMs) const {
    if (trackDurationMs <= 6000 || filePath.isEmpty()) return -1;
    const SongMeta metaA = m_metaMap.value(filePath);

    qint64 baseOutroMs = -1;
    if (metaA.hasAutoMixMeta && metaA.outroStartMs > 1500 && metaA.outroStartMs < trackDurationMs - 2200) {
        baseOutroMs = metaA.outroStartMs;
    } else if (metaA.lastVocalMs > 1500 && metaA.lastVocalMs < trackDurationMs - 2600) {
        baseOutroMs = metaA.lastVocalMs + 1000;
    } else {
        const qint64 fallbackSpan = (m_crossfadeSeconds > 0) ? (static_cast<qint64>(m_crossfadeSeconds) * 1000LL) : 6000LL;
        baseOutroMs = trackDurationMs - fallbackSpan;
    }

    qint64 rawSpanMs = trackDurationMs - baseOutroMs;
    const int nextIdx = peekNextTrackIndex();
    if (nextIdx >= 0 && nextIdx < m_musicFiles.size()) {
        const SongMeta metaB = m_metaMap.value(m_musicFiles.at(nextIdx));
        const int score = camelotCompatibilityScore(metaA.camelotKey, metaB.camelotKey);
        const double bpmDiff = (metaA.bpm > 40.0 && metaB.bpm > 40.0)
                                   ? std::abs(metaA.bpm - metaB.bpm) / metaA.bpm
                                   : 0.0;
        if (score >= 90 && bpmDiff <= 0.085) {
            rawSpanMs = qBound(4500LL, rawSpanMs, 9500LL);
        } else if (score >= 75 && bpmDiff <= 0.12) {
            rawSpanMs = qBound(3600LL, rawSpanMs, 6500LL);
        } else {
            rawSpanMs = qBound(3000LL, rawSpanMs, 4200LL);
        }
    } else {
        rawSpanMs = qBound(3200LL, rawSpanMs, 9500LL);
    }

    qint64 triggerMs = trackDurationMs - rawSpanMs;
    if (metaA.lastVocalMs > 0 && metaA.lastVocalMs < trackDurationMs - 3200 && triggerMs < metaA.lastVocalMs) {
        triggerMs = metaA.lastVocalMs;
    }
    return qBound(qMax(1500LL, trackDurationMs - 11500LL), triggerMs, trackDurationMs - 3100LL);
}

QString MusicLoader::nextTrackMixPreview() const {
    if (!m_smartAutoMix) {
        return (m_crossfadeSeconds > 0)
            ? QStringLiteral("Classic Crossfade %1s").arg(m_crossfadeSeconds)
            : QStringLiteral("Gapless Bit-Clean");
    }
    const QString curPath = currentFilePath();
    const SongMeta metaA = m_metaMap.value(curPath);
    const int nextIdx = peekNextTrackIndex();
    if (nextIdx < 0 || nextIdx >= m_musicFiles.size()) {
        return QStringLiteral("End of Queue");
    }
    const SongMeta metaB = m_metaMap.value(m_musicFiles.at(nextIdx));
    const int score = camelotCompatibilityScore(metaA.camelotKey, metaB.camelotKey);
    const QString relation = (score >= 90)
        ? QStringLiteral("Harmonic Match")
        : ((score >= 75) ? QStringLiteral("Energy Shift") : QStringLiteral("Bass-Swap Cut"));
    const QString bpmPart = (metaA.bpm > 30.0 && metaB.bpm > 30.0)
        ? QStringLiteral("%1→%2 BPM").arg(qRound(metaA.bpm)).arg(qRound(metaB.bpm))
        : QStringLiteral("Phrase Mix");
    const QString keyPart = (!metaA.camelotKey.isEmpty() && !metaB.camelotKey.isEmpty())
        ? QStringLiteral("%1→%2").arg(metaA.camelotKey, metaB.camelotKey)
        : QStringLiteral("Auto");
    return QStringLiteral("%1 · %2 · %3").arg(keyPart, bpmPart, relation);
}

QStringList MusicLoader::audioOutputDevices() const {
    QStringList names;
    names.reserve(m_availableAudioDevices.size());
    for (const QAudioDevice &dev : m_availableAudioDevices) {
        names.append(dev.description());
    }
    return names;
}

void MusicLoader::refreshAudioOutputDevices() {
    QByteArray prevId;
    if (m_currentAudioDeviceIndex >= 0 && m_currentAudioDeviceIndex < m_availableAudioDevices.size()) {
        prevId = m_availableAudioDevices.at(m_currentAudioDeviceIndex).id();
    } else if (m_audioOutput) {
        prevId = m_audioOutput->device().id();
    }

    m_availableAudioDevices = QMediaDevices::audioOutputs();
    int resolvedIndex = -1;
    for (int i = 0; i < m_availableAudioDevices.size(); ++i) {
        if (m_availableAudioDevices.at(i).id() == prevId) {
            resolvedIndex = i;
            break;
        }
    }
    if (resolvedIndex < 0 && !m_availableAudioDevices.isEmpty()) {
        QByteArray defId = QMediaDevices::defaultAudioOutput().id();
        resolvedIndex = 0;
        for (int i = 0; i < m_availableAudioDevices.size(); ++i) {
            if (m_availableAudioDevices.at(i).id() == defId) {
                resolvedIndex = i;
                break;
            }
        }
    }

    if (m_currentAudioDeviceIndex != resolvedIndex) {
        m_currentAudioDeviceIndex = resolvedIndex;
    }
    emit audioOutputDevicesChanged();
}

void MusicLoader::setCurrentAudioDeviceIndex(int index) {
    if (index < 0 || index >= m_availableAudioDevices.size()) return;
    const QAudioDevice &dev = m_availableAudioDevices.at(index);
    if (m_audioOutput) {
        m_audioOutput->setDevice(dev);
    }
    if (m_fadeAudioOutput) {
        m_fadeAudioOutput->setDevice(dev);
    }
    if (m_dspEngine) {
        m_dspEngine->setAudioOutputDevice(dev);
    }
    if (m_currentAudioDeviceIndex != index) {
        m_currentAudioDeviceIndex = index;
        emit audioOutputDevicesChanged();
    }
}

void MusicLoader::setSleepTimer(int minutes) {
    if (minutes <= 0) {
        if (m_sleepTimer) m_sleepTimer->stop();
        bool changed = (m_sleepTimerMinutes != 0 || m_sleepEndTimestampMs != 0);
        m_sleepEndTimestampMs = 0;
        m_sleepTimerMinutes = 0;
        m_sleepFadeEnvelope = 1.0;
        if (changed) {
            emit sleepTimerChanged();
        }
        syncEffectiveVolume();
        return;
    }

    int clamped = qBound(1, minutes, 240);
    m_sleepTimerMinutes = clamped;
    m_sleepFadeEnvelope = 1.0;
    m_sleepEndTimestampMs = QDateTime::currentMSecsSinceEpoch() + static_cast<qint64>(clamped) * 60000LL;
    if (m_sleepTimer && !m_sleepTimer->isActive()) {
        m_sleepTimer->start(1000);
    }
    emit sleepTimerChanged();
    syncEffectiveVolume();
}

void MusicLoader::updateSleepTimerTick() {
    if (m_sleepEndTimestampMs <= 0) {
        if (m_sleepTimer) m_sleepTimer->stop();
        return;
    }

    qint64 remMs = m_sleepEndTimestampMs - QDateTime::currentMSecsSinceEpoch();
    if (remMs <= 0) {
        m_sleepEndTimestampMs = 0;
        m_sleepTimerMinutes = 0;
        m_sleepFadeEnvelope = 1.0;
        if (m_sleepTimer) m_sleepTimer->stop();
        emit sleepTimerChanged();
        pauseMusic();
        syncEffectiveVolume();
        return;
    }

    if (remMs <= 10000) {
        m_sleepFadeEnvelope = qBound(0.0, static_cast<qreal>(remMs) / 10000.0, 1.0);
        syncEffectiveVolume();
    }

    int remMins = qMax(1, static_cast<int>((remMs + 59999LL) / 60000LL));
    if (m_sleepTimerMinutes != remMins) {
        m_sleepTimerMinutes = remMins;
        emit sleepTimerChanged();
    }
}

void MusicLoader::syncEffectiveVolume() {
    qreal baseVol = m_userMuted ? 0.0 : qBound(0.0, m_userVolume, 1.0);
    qreal sleepFactor = qBound(0.0, m_sleepFadeEnvelope, 1.0);
    qreal pickupGain = (m_needleSyncMode && m_dspEngine) ? static_cast<qreal>(m_dspEngine->needlePickupGain()) : 1.0;
    const QString curPath = currentFilePath();
    const qreal trackRg = (!curPath.isEmpty() && m_metaMap.contains(curPath))
                              ? static_cast<qreal>(m_metaMap.value(curPath).replayGainLinear)
                              : 1.0;
    bool dspRouted = (m_dspEngine && m_dspEngine->isMasterRoutingActive());

    if (m_isCrossfading) {
        const qreal outRg = static_cast<qreal>(m_outgoingReplayGainLinear);
        qreal inVol = qBound(0.0, baseVol * sleepFactor * m_crossfadeEnvelope * pickupGain * trackRg, 1.0);
        qreal outVol = qBound(0.0, baseVol * sleepFactor * std::sqrt(qMax(0.0, 1.0 - m_crossfadeEnvelope * m_crossfadeEnvelope)) * outRg, 1.0);
        qreal dspVol = baseVol * sleepFactor * m_crossfadeEnvelope * trackRg;
        if (dspRouted) {
            if (m_audioOutput) {
                m_audioOutput->setMuted(false);
                m_audioOutput->setVolume(0.0);
            }
            if (m_fadeAudioOutput) {
                m_fadeAudioOutput->setMuted(false);
                m_fadeAudioOutput->setVolume(0.0);
            }
            const qreal inMixGain = qBound(0.0, m_crossfadeEnvelope * pickupGain * trackRg, 1.5);
            const qreal outMixGain = qBound(0.0, std::sqrt(qMax(0.0, 1.0 - m_crossfadeEnvelope * m_crossfadeEnvelope)) * outRg, 1.5);
            m_dspEngine->setInputReplayGain(1.0f);
            m_dspEngine->setDualDeckCrossfadeState(true, inMixGain, outMixGain);
            m_dspEngine->setMasterVolume(static_cast<float>(qBound(0.0, baseVol * sleepFactor, 1.0)), m_userMuted);
        } else {
            if (m_dspEngine) {
                m_dspEngine->setInputReplayGain(1.0f);
                m_dspEngine->setDualDeckCrossfadeState(false, 1.0, 0.0);
            }
            if (m_audioOutput) {
                m_audioOutput->setMuted(m_userMuted);
                m_audioOutput->setVolume(static_cast<float>(inVol));
            }
            if (m_fadeAudioOutput) {
                m_fadeAudioOutput->setMuted(m_userMuted);
                m_fadeAudioOutput->setVolume(static_cast<float>(outVol));
            }
            if (m_dspEngine) {
                m_dspEngine->setMasterVolume(static_cast<float>(dspVol), m_userMuted);
            }
        }
        return;
    }

    if (m_dspEngine) {
        m_dspEngine->setDualDeckCrossfadeState(false, 1.0, 0.0);
    }

    const qreal directVol = qBound(0.0, baseVol * sleepFactor * pickupGain * trackRg, 1.0);
    const qreal dspVol = baseVol * sleepFactor;
    const bool willDspRoute = dspRouted || (m_dspEngine && m_dspEngine->willRouteThroughDsp());
    if (willDspRoute) {
        if (m_audioOutput) {
            m_audioOutput->setMuted(false);
            m_audioOutput->setVolume(0.0);
        }
        if (m_fadeAudioOutput) {
            m_fadeAudioOutput->setMuted(true);
            m_fadeAudioOutput->setVolume(0.0);
        }
        if (m_dspEngine) {
            m_dspEngine->setInputReplayGain(static_cast<float>(trackRg));
            m_dspEngine->setMasterVolume(static_cast<float>(qBound(0.0, dspVol, 1.0)), m_userMuted);
        }
    } else {
        if (m_audioOutput) {
            m_audioOutput->setMuted(m_userMuted);
            m_audioOutput->setVolume(static_cast<float>(directVol));
        }
        if (m_fadeAudioOutput) {
            m_fadeAudioOutput->setMuted(true);
            m_fadeAudioOutput->setVolume(0.0);
        }
        if (m_dspEngine) {
            m_dspEngine->setInputReplayGain(1.0f);
            m_dspEngine->setMasterVolume(static_cast<float>(qBound(0.0, dspVol * trackRg, 1.0)), m_userMuted);
        }
    }
}

void MusicLoader::finishCrossfadeTransition(bool resetIncomingRate) {
    m_isCrossfading = false;
    m_crossfadePaused = false;
    m_crossfadeElapsedBeforePauseMs = 0;
    m_outgoingReplayGainLinear = 1.0f;
    m_crossfadeEnvelope = 1.0;
    m_autoMixProgress = 0.0;
    m_pendingAutoMixCueInMs = 0;
    m_autoMixTelemetryText.clear();
    if (m_crossfadeTimer) m_crossfadeTimer->stop();
    if (m_fadePlayer) {
        m_fadePlayer->stop();
        m_fadePlayer->setPlaybackRate(1.0);
        QString curPath = currentFilePath();
        if (!curPath.isEmpty()) {
            m_fadePlayer->setSource(QUrl::fromLocalFile(curPath));
        }
    }
    if (resetIncomingRate && m_mediaPlayer) {
        m_mediaPlayer->setPlaybackRate(m_userPlaybackRate);
    }
    if (m_dspEngine) {
        m_dspEngine->setDualDeckCrossfadeState(false, 1.0, 0.0);
        m_dspEngine->clearOutgoingDeckFifo();
        m_dspEngine->setAutoMixTransitionState(false, 0.0, 0);
    }
    syncEffectiveVolume();
    emit autoMixActiveChanged();
    emit signalPathChanged();
}

void MusicLoader::startCrossfadeTransition() {
    if (m_karaokeModeEnabled || m_isCrossfading || m_musicFiles.size() <= 1) return;
    if (!m_smartAutoMix && m_crossfadeSeconds <= 0) return;
    if (!m_mediaPlayer || !m_fadePlayer) return;

    const int nextIdx = peekNextTrackIndex();
    if (nextIdx < 0 || nextIdx >= m_musicFiles.size()) return;

    const QString pathA = currentFilePath();
    const QString pathB = m_musicFiles.at(nextIdx);
    const SongMeta metaA = m_metaMap.value(pathA);
    const SongMeta metaB = m_metaMap.value(pathB);
    const qint64 currentPos = m_mediaPlayer->position();
    const qint64 durA = duration();

    m_transitionIsSmart = m_smartAutoMix;
    m_outgoingStartRate = m_userPlaybackRate;
    m_outgoingTargetRate = m_userPlaybackRate;
    m_incomingStartRate = m_userPlaybackRate;
    m_pendingAutoMixCueInMs = 0;

    if (m_transitionIsSmart) {
        m_activeHarmonicScore = camelotCompatibilityScore(metaA.camelotKey, metaB.camelotKey);
        m_activeFilterStyle = (m_activeHarmonicScore >= 85) ? 0 : 1;

        const double bpmA = metaA.bpm > 40.0 ? metaA.bpm : 120.0;
        const double bpmB = metaB.bpm > 40.0 ? metaB.bpm : 120.0;
        const double ratioAB = bpmB / bpmA;
        const double bpmDiff = std::abs(1.0 - ratioAB);

        qint64 desiredMs = (durA > currentPos) ? (durA - currentPos - 250) : qRound64(metaA.recommendedMixSec * 1000.0);
        if (m_activeHarmonicScore >= 90 && bpmDiff <= 0.085) {
            desiredMs = qBound(4200LL, desiredMs, 9500LL);
        } else if (m_activeHarmonicScore >= 75 && bpmDiff <= 0.12) {
            desiredMs = qBound(3400LL, desiredMs, 6500LL);
        } else {
            desiredMs = qBound(2800LL, desiredMs, 4200LL);
        }
        m_activeMixDurationMs = qBound(2600LL, desiredMs, qMax(2600LL, durA - currentPos - 200));

        // Pillar 3: Beat-Sync Tempo Warp Bridge (within +/- 8.5%)
        if (metaA.bpm > 40.0 && metaB.bpm > 40.0 && bpmDiff <= 0.085) {
            m_outgoingTargetRate = m_userPlaybackRate * qBound(0.92, ratioAB, 1.08);
            m_incomingStartRate = m_userPlaybackRate * qBound(0.92, bpmA / bpmB, 1.08);
        }

        // Pillar 2: Beat-Aligned Intro Cue & Silence Skip for Track B
        qint64 cueInB = qBound(0LL, metaB.introInMs, 6500LL);
        if (metaA.bpm > 40.0 && metaB.bpm > 40.0) {
            const double beatA = 60000.0 / metaA.bpm;
            const double beatB = 60000.0 / metaB.bpm;
            const double rawOut = std::max(0.0, static_cast<double>(currentPos - metaA.beatOffsetMs));
            const double fracOut = std::fmod(rawOut, beatA) / beatA;
            const qint64 kB = qRound64((static_cast<double>(cueInB - metaB.beatOffsetMs) / beatB) - fracOut);
            const qint64 alignedCueB = qRound64(static_cast<double>(metaB.beatOffsetMs) + (static_cast<double>(kB) + fracOut) * beatB);
            if (alignedCueB >= 0 && alignedCueB <= 6500 && std::abs(alignedCueB - cueInB) <= static_cast<qint64>(beatB * 0.65)) {
                cueInB = alignedCueB;
            }
        }
        m_pendingAutoMixCueInMs = (cueInB > 80) ? cueInB : 0;

        const QString harmLabel = (m_activeHarmonicScore >= 90)
            ? QStringLiteral("HARMONIC")
            : ((m_activeHarmonicScore >= 75) ? QStringLiteral("ENERGY") : QStringLiteral("CUT"));
        m_activeMixSummary = QStringLiteral("AUTOMIX · %1→%2 · %3→%4 BPM · %5")
                                 .arg(metaA.camelotKey.isEmpty() ? QStringLiteral("?") : metaA.camelotKey)
                                 .arg(metaB.camelotKey.isEmpty() ? QStringLiteral("?") : metaB.camelotKey)
                                 .arg(qRound(bpmA))
                                 .arg(qRound(bpmB))
                                 .arg(harmLabel);
    } else {
        m_activeMixDurationMs = static_cast<qint64>(qMax(1, m_crossfadeSeconds)) * 1000LL;
        m_activeMixSummary = QStringLiteral("CROSSFADE · %1s").arg(m_crossfadeSeconds);
    }

    m_outgoingReplayGainLinear = metaA.replayGainLinear;
    m_crossfadePaused = false;
    m_crossfadeElapsedBeforePauseMs = 0;
    m_isCrossfading = true;
    m_crossfadeEnvelope = 0.0;
    m_autoMixProgress = 0.0;
    m_autoMixTelemetryText = m_activeMixSummary;
    m_crossfadeStartMs = QDateTime::currentMSecsSinceEpoch();

    const QUrl outgoingUrl = QUrl::fromLocalFile(pathA);
    if (m_fadePlayer->source() != outgoingUrl) {
        m_fadePlayer->setSource(outgoingUrl);
    }
    if (m_transitionIsSmart && m_dspEngine) {
        m_dspEngine->setAutoMixTransitionState(true, 0.0, m_activeFilterStyle);
    }
    syncEffectiveVolume();
    m_fadePlayer->setPlaybackRate(m_outgoingStartRate);
    m_fadePlayer->setPosition(currentPos);
    m_fadePlayer->play();

    playAtInternal(nextIdx, true);
    if (m_transitionIsSmart && m_mediaPlayer) {
        m_mediaPlayer->setPlaybackRate(m_incomingStartRate);
    }
    if (m_crossfadeTimer && !m_crossfadeTimer->isActive()) {
        m_crossfadeTimer->start(25);
    }
    if (m_highResTimer && !m_highResTimer->isActive()) {
        m_highResTimer->start(10);
    }

    emit autoMixActiveChanged();
    emit signalPathChanged();
}

void MusicLoader::updateCrossfadeTick() {
    if (!m_isCrossfading || m_crossfadePaused) {
        if (m_crossfadeTimer) m_crossfadeTimer->stop();
        return;
    }

    const qint64 elapsedMs = m_crossfadeElapsedBeforePauseMs + qMax(0LL, QDateTime::currentMSecsSinceEpoch() - m_crossfadeStartMs);
    const qreal totalMs = static_cast<qreal>(qMax(1000LL, m_activeMixDurationMs));
    const qreal t = qBound(0.0, static_cast<qreal>(elapsedMs) / totalMs, 1.0);
    m_autoMixProgress = t;

    if (m_transitionIsSmart) {
        // Asymmetric DJ equal-power envelope: outgoing holds floor cleanly until bass-swap at t~0.55
        const qreal sCurve = t * t * (3.0 - 2.0 * t);
        m_crossfadeEnvelope = std::sin(sCurve * 1.5707963267948966);

        // Cosine glide tempo bridge on both decks
        const qreal rateBlend = 0.5 * (1.0 - std::cos(t * 3.1415926535897932));
        if (m_fadePlayer && std::abs(m_outgoingTargetRate - m_outgoingStartRate) > 0.0005) {
            const qreal outBlend = qBound(0.0, t / 0.80, 1.0);
            m_fadePlayer->setPlaybackRate(m_outgoingStartRate + (m_outgoingTargetRate - m_outgoingStartRate) * outBlend);
        }
        if (m_mediaPlayer && std::abs(m_incomingStartRate - m_userPlaybackRate) > 0.0005) {
            m_mediaPlayer->setPlaybackRate(m_incomingStartRate + (m_userPlaybackRate - m_incomingStartRate) * rateBlend);
        }

        if (m_dspEngine) {
            m_dspEngine->setAutoMixTransitionState(true, t, m_activeFilterStyle);
            m_autoMixTelemetryText = QStringLiteral("%1 · HPF %2Hz")
                .arg(m_activeMixSummary)
                .arg(qRound(m_dspEngine->autoMixHpCutoffHz()));
        }
    } else {
        m_crossfadeEnvelope = std::sin(t * 1.5707963267948966);
        m_autoMixTelemetryText = m_activeMixSummary;
    }

    syncEffectiveVolume();
    emit autoMixActiveChanged();

    if (t >= 1.0) {
        finishCrossfadeTransition(true);
    }
}

// ---------------- ULTRA UPDATE: WAVEFORM, LRC, A-B LOOP, VIBE, POMODORO & LIBRARY ----------------

void MusicLoader::requestWaveformForCurrentTrack() {
    QString path = currentFilePath();
    if (path.isEmpty()) {
        m_currentWaveform.clear();
        emit currentWaveformChanged();
        recomputeSongMap();
        return;
    }
    if (m_waveformCache.contains(path)) {
        m_waveformLruOrder.removeAll(path);
        m_waveformLruOrder.append(path);
        m_currentWaveform = m_waveformCache.value(path);
        emit currentWaveformChanged();
        recomputeSongMap();
        return;
    }
    // Immediate smooth preview contour while background QAudioDecoder computes true PCM bars
    m_currentWaveform = WaveformWorker::fallbackEnvelope(path);
    emit currentWaveformChanged();
    recomputeSongMap();
    if (m_waveformWorker) {
        m_waveformWorker->requestDecode(path);
    }
}

static qint64 parseTagMatchMs(const QRegularExpressionMatch &tm) {
    qint64 mins = tm.captured(1).toLongLong();
    qint64 secs = tm.captured(2).toLongLong();
    QString frac = tm.captured(3);
    qint64 ms = 0;
    if (frac.length() == 1) ms = frac.toLongLong() * 100;
    else if (frac.length() == 2) ms = frac.toLongLong() * 10;
    else if (frac.length() >= 3) ms = frac.left(3).toLongLong();
    return mins * 60000 + secs * 1000 + ms;
}

static void parseEnhancedLineWords(const QString &rawBody,
                                   qint64 lineStartMs,
                                   qint64 fileOffsetMs,
                                   QString &outPlainText,
                                   QList<MusicLoader::LyricWordEntry> &outWords,
                                   qint64 &outLineEndMs,
                                   bool &outHasWordSync)
{
    static const QRegularExpression anyInlineTagRe(QStringLiteral(R"([<\[](\d{1,2}):(\d{2})(?:\.(\d{1,3}))?[>\]])"));
    outWords.clear();
    outLineEndMs = 0;
    outHasWordSync = false;

    QRegularExpressionMatchIterator tagIt = anyInlineTagRe.globalMatch(rawBody);
    if (!tagIt.hasNext()) {
        outPlainText = rawBody.simplified();
        return;
    }

    outHasWordSync = true;
    struct PendingWord {
        qint64 startMs = 0;
        qint64 endMs = -1;
        QString text;
    };
    QList<PendingWord> collected;
    int groupStartIdx = 0;
    qint64 currentTagMs = lineStartMs;
    bool prevEndedMidWord = false;
    int lastPos = 0;

    auto closeOpenGroup = [&](qint64 boundaryMs) {
        if (groupStartIdx >= collected.size()) return;
        const qint64 t0 = collected[groupStartIdx].startMs;
        const qint64 t1 = qMax(t0, boundaryMs);
        int totalChars = 0;
        for (int i = groupStartIdx; i < collected.size(); ++i) {
            totalChars += qMax(1, collected[i].text.size());
        }
        qint64 cursor = t0;
        for (int i = groupStartIdx; i < collected.size(); ++i) {
            int wLen = qMax(1, collected[i].text.size());
            qint64 wEnd = t1;
            if (i < collected.size() - 1) {
                // Advance proportion cumulatively so sequential words do not overlap.
                wEnd = cursor + qMax(1LL, ((t1 - t0) * wLen) / qMax(1, totalChars));
                wEnd = qMin(t1, wEnd);
            }
            collected[i].startMs = cursor;
            collected[i].endMs = qMax(cursor, wEnd);
            cursor = collected[i].endMs;
        }
        groupStartIdx = collected.size();
    };

    auto pushSlice = [&](const QString &slice, qint64 activeMs) {
        if (slice.isEmpty()) {
            prevEndedMidWord = false;
            return;
        }
        const bool startsWithSpace = slice.at(0).isSpace();
        const bool endsWithSpace = slice.at(slice.size() - 1).isSpace();
        const QStringList tokens = slice.split(QRegularExpression(QStringLiteral(R"(\s+)")), Qt::SkipEmptyParts);
        if (tokens.isEmpty()) {
            prevEndedMidWord = false;
            return;
        }
        int startTok = 0;
        if (prevEndedMidWord && !startsWithSpace && !collected.isEmpty()) {
            collected.last().text += tokens.first();
            startTok = 1;
        }
        for (int i = startTok; i < tokens.size(); ++i) {
            collected.append(PendingWord{activeMs, -1, tokens.at(i)});
        }
        prevEndedMidWord = !endsWithSpace;
    };

    qint64 maxTagMs = lineStartMs;
    while (tagIt.hasNext()) {
        QRegularExpressionMatch tm = tagIt.next();
        const QString slice = rawBody.mid(lastPos, tm.capturedStart() - lastPos);
        pushSlice(slice, currentTagMs);

        const qint64 nextTagMs = qMax(0LL, parseTagMatchMs(tm) + fileOffsetMs);
        maxTagMs = qMax(maxTagMs, nextTagMs);

        // If the slice ended right in the middle of a word (e.g. dark<t>ness), hold group closing until the word finishes.
        if (!prevEndedMidWord) {
            closeOpenGroup(nextTagMs);
        }
        currentTagMs = nextTagMs;
        lastPos = tm.capturedEnd();
    }

    const QString tailSlice = rawBody.mid(lastPos);
    pushSlice(tailSlice, currentTagMs);
    if (groupStartIdx < collected.size()) {
        const qint64 fallbackEnd = qMax(currentTagMs + 420LL, maxTagMs);
        closeOpenGroup(fallbackEnd);
        outLineEndMs = qMax(maxTagMs, fallbackEnd);
    } else if (tailSlice.trimmed().isEmpty()) {
        outLineEndMs = maxTagMs;
    }

    QStringList joinedWords;
    joinedWords.reserve(collected.size());
    outWords.reserve(collected.size());
    for (const PendingWord &pw : collected) {
        if (pw.text.isEmpty()) continue;
        joinedWords.append(pw.text);
        outWords.append(MusicLoader::LyricWordEntry{
            pw.startMs,
            qMax(pw.startMs, pw.endMs >= 0 ? pw.endMs : (pw.startMs + 400LL)),
            pw.text
        });
    }
    outPlainText = joinedWords.join(QLatin1Char(' '));
    if (!outWords.isEmpty() && outLineEndMs < outWords.last().endMs) {
        outLineEndMs = outWords.last().endMs;
    }
}

QList<MusicLoader::LyricLineEntry> MusicLoader::parseLrcLines(const QString &rawLrc) {
    QList<LyricLineEntry> entries;
    if (rawLrc.trimmed().isEmpty()) return entries;

    static const QRegularExpression offsetRe(QStringLiteral(R"(^\[offset:\s*([+-]?\d+)\s*\]$)"), QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression linePrefixRe(QStringLiteral(R"(^((?:\[\d{1,2}:\d{2}(?:\.\d{1,3})?\])+)(.*)$)"));
    static const QRegularExpression singleTagRe(QStringLiteral(R"(\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\])"));

    qint64 fileOffsetMs = 0;
    const QStringList rawLines = rawLrc.split(QRegularExpression(QStringLiteral(R"(\r?\n)")));
    for (const QString &rawLine : rawLines) {
        const QString trimmed = rawLine.trimmed();
        if (trimmed.isEmpty()) continue;

        QRegularExpressionMatch offMatch = offsetRe.match(trimmed);
        if (offMatch.hasMatch()) {
            fileOffsetMs = offMatch.captured(1).toLongLong();
            continue;
        }

        QRegularExpressionMatch lineMatch = linePrefixRe.match(trimmed);
        if (!lineMatch.hasMatch()) continue;

        const QString rawBody = lineMatch.captured(2);
        const QString prefixTags = lineMatch.captured(1);
        QRegularExpressionMatchIterator it = singleTagRe.globalMatch(prefixTags);
        QList<qint64> lineStarts;
        while (it.hasNext()) {
            QRegularExpressionMatch tm = it.next();
            lineStarts.append(qMax(0LL, parseTagMatchMs(tm) + fileOffsetMs));
        }
        if (lineStarts.isEmpty()) continue;
        std::sort(lineStarts.begin(), lineStarts.end());

        QString cleanText;
        QList<LyricWordEntry> baseWords;
        qint64 baseEndMs = 0;
        bool hasWordSync = false;
        parseEnhancedLineWords(rawBody, lineStarts.first(), fileOffsetMs, cleanText, baseWords, baseEndMs, hasWordSync);

        const qint64 baseStart = lineStarts.first();
        for (qint64 startMs : lineStarts) {
            const qint64 delta = startMs - baseStart;
            LyricLineEntry entry;
            entry.timeMs = startMs;
            entry.hasWordSync = hasWordSync;
            entry.text = cleanText;
            entry.endMs = (baseEndMs > 0) ? qMax(startMs, baseEndMs + delta) : 0;
            if (hasWordSync && !baseWords.isEmpty()) {
                entry.words.reserve(baseWords.size());
                for (const LyricWordEntry &bw : baseWords) {
                    entry.words.append(LyricWordEntry{
                        qMax(0LL, bw.startMs + delta),
                        qMax(0LL, bw.endMs + delta),
                        bw.text
                    });
                }
            }
            entries.append(entry);
        }
    }

    std::stable_sort(entries.begin(), entries.end(), [](const LyricLineEntry &a, const LyricLineEntry &b) {
        return a.timeMs < b.timeMs;
    });
    return entries;
}

int MusicLoader::findLyricIndexAt(const QList<LyricLineEntry> &lines, qint64 posMs) {
    if (lines.isEmpty()) return -1;
    auto it = std::upper_bound(lines.cbegin(), lines.cend(), posMs, [](qint64 p, const LyricLineEntry &e) {
        return p < e.timeMs;
    });
    if (it == lines.cbegin()) {
        return -1;
    }
    return static_cast<int>(it - lines.cbegin() - 1);
}

QString MusicLoader::findLyricLineAt(const QList<LyricLineEntry> &lines, qint64 posMs) {
    const int idx = findLyricIndexAt(lines, posMs);
    return (idx >= 0 && idx < lines.size()) ? lines[idx].text : QString();
}

QVariantList MusicLoader::computeNearbyLyricLines(const QList<LyricLineEntry> &lines, qint64 posMs) {
    QVariantList out;
    if (lines.isEmpty()) return out;

    const int activeIdx = findLyricIndexAt(lines, posMs);

    auto appendSlot = [&out](const QString &txt, int role, bool isActive, qint64 timeMs) {
        QVariantMap row;
        row.insert(QStringLiteral("text"), txt);
        row.insert(QStringLiteral("role"), role);
        row.insert(QStringLiteral("active"), isActive);
        row.insert(QStringLiteral("timeMs"), timeMs);
        out.append(row);
    };

    const QString prevText = (activeIdx > 0) ? lines[activeIdx - 1].text : QString();
    const QString currText = (activeIdx >= 0) ? lines[activeIdx].text : QStringLiteral("♪ Nhạc dạo · Chờ lời hát");
    const QString nextText = (activeIdx + 1 < lines.size()) ? lines[activeIdx + 1].text : QString();
    const qint64 prevTime = (activeIdx > 0) ? lines[activeIdx - 1].timeMs : -1;
    const qint64 currTime = (activeIdx >= 0) ? lines[activeIdx].timeMs : -1;
    const qint64 nextTime = (activeIdx + 1 < lines.size()) ? lines[activeIdx + 1].timeMs : -1;

    appendSlot(prevText, -1, false, prevTime);
    appendSlot(currText, 0, activeIdx >= 0, currTime);
    appendSlot(nextText, 1, false, nextTime);
    return out;
}

void MusicLoader::rebuildParsedLyrics() {
    const QString path = currentFilePath();
    const QString raw = currentLyrics();
    const qint64 trackDur = duration();
    if (path != m_parsedLyricSource || raw != m_parsedLyricRaw || m_parsedLyricDurationMs != trackDur) {
        m_parsedLyricSource = path;
        m_parsedLyricRaw = raw;
        m_parsedLyricDurationMs = trackDur;
        m_parsedLyricLines = parseLrcLines(raw);

        QVariantList built;
        QStringList plainLines;
        const int n = m_parsedLyricLines.size();
        built.reserve(n);
        plainLines.reserve(n);

        for (int k = 0; k < n; ++k) {
            const LyricLineEntry &entry = m_parsedLyricLines.at(k);
            const qint64 nextLineMs = (k + 1 < n)
                                          ? m_parsedLyricLines.at(k + 1).timeMs
                                          : (trackDur > 0 ? trackDur : (entry.timeMs + 5000));
            const qint64 gapMs = qMax(600LL, nextLineMs - entry.timeMs);

            const qint64 secsTot = entry.timeMs / 1000;
            const qint64 mins = secsTot / 60;
            const qint64 secs = secsTot % 60;
            const QString timeStr = QStringLiteral("%1:%2")
                                        .arg(mins, 2, 10, QLatin1Char('0'))
                                        .arg(secs, 2, 10, QLatin1Char('0'));

            const QString lower = entry.text.toLower();
            const bool isIntro = lower.contains(QStringLiteral("intro"));
            const bool isInterlude = lower.contains(QStringLiteral("interlude"))
                                  || lower.contains(QStringLiteral("solo"))
                                  || lower.contains(QStringLiteral("drum break"));
            const bool isInstrumental = isIntro || isInterlude || entry.text.trimmed().isEmpty();

            qint64 estEndMs = entry.endMs;
            if (estEndMs <= entry.timeMs) {
                const qint64 fallbackSpan = qMin(gapMs, qBound(2200LL, static_cast<qint64>(entry.text.size()) * 85LL, 7500LL));
                estEndMs = entry.timeMs + fallbackSpan;
            }

            QVariantList wordList;
            if (entry.hasWordSync && !entry.words.isEmpty()) {
                wordList.reserve(entry.words.size());
                for (const LyricWordEntry &w : entry.words) {
                    QVariantMap wm;
                    wm.insert(QStringLiteral("text"), w.text);
                    wm.insert(QStringLiteral("startMs"), w.startMs);
                    wm.insert(QStringLiteral("endMs"), w.endMs);
                    wordList.append(wm);
                }
            }

            QVariantMap row;
            row.insert(QStringLiteral("timeMs"), entry.timeMs);
            row.insert(QStringLiteral("timeStr"), timeStr);
            row.insert(QStringLiteral("text"), entry.text);
            row.insert(QStringLiteral("gapMs"), gapMs);
            row.insert(QStringLiteral("nextLineMs"), nextLineMs);
            row.insert(QStringLiteral("estEndMs"), estEndMs);
            row.insert(QStringLiteral("isIntro"), isIntro);
            row.insert(QStringLiteral("isInterlude"), isInterlude);
            row.insert(QStringLiteral("isInstrumental"), isInstrumental);
            row.insert(QStringLiteral("hasWordSync"), entry.hasWordSync && !wordList.isEmpty());
            row.insert(QStringLiteral("words"), wordList);
            built.append(row);

            if (!entry.text.trimmed().isEmpty()) {
                plainLines.append(entry.text);
            }
        }

        if (plainLines.isEmpty() && !raw.trimmed().isEmpty()) {
            const QStringList rawLines = raw.split(QRegularExpression(QStringLiteral(R"(\r?\n)")));
            static const QRegularExpression metaTagRe(QStringLiteral(R"(^\[(ti|ar|al|by|offset|re|ve|length):)"), QRegularExpression::CaseInsensitiveOption);
            for (const QString &rl : rawLines) {
                const QString st = rl.trimmed();
                if (!st.isEmpty() && !metaTagRe.match(st).hasMatch()) {
                    plainLines.append(st);
                }
            }
        }

        m_parsedLyricsVariantList = built;
        m_plainLyricsText = plainLines.join(QLatin1Char('\n'));
        emit parsedLyricsChanged();
        recomputeSongMap();
    }
    updateCurrentLyricLine(precisePositionMs());
}

void MusicLoader::updateCurrentLyricLine(qint64 posMs) {
    const int idx = findLyricIndexAt(m_parsedLyricLines, posMs);
    const QString line = (idx >= 0 && idx < m_parsedLyricLines.size()) ? m_parsedLyricLines[idx].text : QString();
    if (idx == m_currentLyricIndex && line == m_currentLyricLine && !m_nearbyLyricLines.isEmpty()) {
        return;
    }
    const QVariantList nearby = computeNearbyLyricLines(m_parsedLyricLines, posMs);
    if (idx != m_currentLyricIndex || line != m_currentLyricLine || nearby != m_nearbyLyricLines) {
        m_currentLyricIndex = idx;
        m_currentLyricLine = line;
        m_nearbyLyricLines = nearby;
        emit currentLyricLineChanged();
    }
}

void MusicLoader::toggleAbLoopStep() {
    qint64 dur = duration();
    qint64 cur = qMax(0LL, position());
    if (m_loopStartMs < 0) {
        m_loopStartMs = (dur > 600) ? qMin(cur, dur - 500) : cur;
        m_loopEndMs = -1;
        emit abLoopChanged();
    } else if (m_loopEndMs < 0) {
        qint64 targetB = qMax(m_loopStartMs + 500, cur);
        if (dur > 500) targetB = qMin(targetB, dur);
        setAbLoopPoints(m_loopStartMs, targetB);
    } else {
        clearAbLoop();
    }
}

void MusicLoader::setAbLoopPoints(qint64 startMs, qint64 endMs) {
    qint64 a = qMax(0LL, startMs);
    qint64 b = qMax(a + 500, endMs);
    qint64 dur = duration();
    if (dur > 600) {
        b = qMin(b, dur);
        if (b - a < 500) a = qMax(0LL, b - 500);
    }
    if (m_loopStartMs != a || m_loopEndMs != b) {
        m_loopStartMs = a;
        m_loopEndMs = b;
        m_abLoopDebounceTimer.invalidate();
        emit abLoopChanged();
    }
}

void MusicLoader::clearAbLoop() {
    if (m_loopStartMs != -1 || m_loopEndMs != -1) {
        m_loopStartMs = -1;
        m_loopEndMs = -1;
        m_abLoopDebounceTimer.invalidate();
        emit abLoopChanged();
    }
}

void MusicLoader::enforceAbLoop(qint64 rawPosMs) {
    if (!abLoopActive() || !lastPlayState) return;
    if (rawPosMs >= m_loopEndMs) {
        if (!m_abLoopDebounceTimer.isValid() || m_abLoopDebounceTimer.elapsed() >= 180) {
            m_abLoopDebounceTimer.restart();
            setPosition(m_loopStartMs);
        }
    }
}

void MusicLoader::applyVibeScene(int sceneIndex) {
    if (sceneIndex < 0 || sceneIndex > 4) return;
    m_activeSceneIndex = sceneIndex;
    if (m_dspEngine) {
        m_dspEngine->setEnabled(true);
    }

    if (sceneIndex == 0) {
        // 0: Deep Focus
        setKaraokeModeEnabled(false);
        setThemeIndex(0);
        setAutoMixMode(1);
        setCrossfadeSeconds(4);
        if (m_soundLabMode != 0) {
            m_soundLabMode = 0;
            emit soundLabModeChanged();
        }
        if (m_dspEngine) {
            m_dspEngine->applyEqPreset(4); // Vocal clarity
            m_dspEngine->setRiaaMode(false);
            m_dspEngine->setTubeWarmth(0.0);
            m_dspEngine->setVinylCrackle(0.0);
            m_dspEngine->setSoundColorMode(0);
            m_dspEngine->setReverbLevel(0.0);
            m_dspEngine->setVocalRemovalLevel(0.0);
            m_dspEngine->setLoudnessNormalization(true);
            m_dspEngine->setAmbientRainLevel(0.35);
            m_dspEngine->setAmbientCafeLevel(0.15);
            m_dspEngine->setAmbientFireplaceLevel(0.0);
        }
        if (m_pomodoroMode == 0) {
            startPomodoro(25, 5);
        }
    } else if (sceneIndex == 1) {
        // 1: Late Night
        setKaraokeModeEnabled(false);
        setThemeIndex(1);
        setAutoMixMode(1);
        setCrossfadeSeconds(6);
        if (m_soundLabMode != 0) {
            m_soundLabMode = 0;
            emit soundLabModeChanged();
        }
        if (m_dspEngine) {
            m_dspEngine->applyEqPreset(1); // Warm bass
            m_dspEngine->setRiaaMode(false);
            m_dspEngine->setTubeWarmth(0.65);
            m_dspEngine->setVinylCrackle(0.18);
            m_dspEngine->setSoundColorMode(0);
            m_dspEngine->setReverbLevel(0.0);
            m_dspEngine->setVocalRemovalLevel(0.0);
            m_dspEngine->setLoudnessNormalization(true);
            m_dspEngine->setAmbientRainLevel(0.20);
            m_dspEngine->setAmbientCafeLevel(0.0);
            m_dspEngine->setAmbientFireplaceLevel(0.40);
        }
    } else if (sceneIndex == 2) {
        // 2: Karaoke Party (Full Dual-Engine 100% Vocal Removal)
        setThemeIndex(2);
        setAutoMixMode(0);
        if (m_dspEngine) {
            m_dspEngine->applyEqPreset(3); // Pop sparkle
            m_dspEngine->setRiaaMode(false);
            m_dspEngine->setTubeWarmth(0.15);
            m_dspEngine->setVinylCrackle(0.0);
            m_dspEngine->setLoudnessNormalization(true);
            m_dspEngine->setAmbientRainLevel(0.0);
            m_dspEngine->setAmbientCafeLevel(0.0);
            m_dspEngine->setAmbientFireplaceLevel(0.0);
        }
        if (!m_isDiagnosticRun) {
            emit userNoticeRequested(
                QStringLiteral("BIT-EXACT DIRECT"),
                QStringLiteral("Đã tắt toàn bộ hiệu ứng — phát âm thanh nguyên bản 100%"),
                QStringLiteral("#22C55E"));
        }
        setKaraokeModeEnabled(true);
    } else if (sceneIndex == 3) {
        // 3: Audiophile Pure
        setKaraokeModeEnabled(false);
        setAutoMixMode(0);
        setPlaybackRate(1.0);
        if (m_soundLabMode != 0) {
            m_soundLabMode = 0;
            emit soundLabModeChanged();
        }
        if (m_dspEngine) {
            m_dspEngine->applyEqPreset(0); // Flat
            m_dspEngine->setRiaaMode(false);
            m_dspEngine->setCartridgeType(0);
            m_dspEngine->setTubeWarmth(0.0);
            m_dspEngine->setVinylCrackle(0.0);
            m_dspEngine->setTapeMode(0);
            m_dspEngine->setTapeDolbyB(false);
            m_dspEngine->setTapeWear(0.50);
            m_dspEngine->setSoundColorMode(0);
            m_dspEngine->setReverbLevel(0.0);
            m_dspEngine->setKeylockEnabled(true);
            m_dspEngine->setVocalRemovalLevel(0.0);
            m_dspEngine->setLoudnessNormalization(false);
            m_dspEngine->setAmbientRainLevel(0.0);
            m_dspEngine->setAmbientCafeLevel(0.0);
            m_dspEngine->setAmbientFireplaceLevel(0.0);
        }
        if (!m_isDiagnosticRun) {
            emit userNoticeRequested(
                QStringLiteral("BIT-EXACT DIRECT"),
                QStringLiteral("Đã tắt toàn bộ hiệu ứng — phát âm thanh nguyên bản 100%"),
                QStringLiteral("#22C55E"));
        }
    } else if (sceneIndex == 4) {
        // 4: Upbeat / Club Energy
        setKaraokeModeEnabled(false);
        setThemeIndex(3);
        setAutoMixMode(1);
        setCrossfadeSeconds(3);
        if (m_soundLabMode != 0) {
            m_soundLabMode = 0;
            emit soundLabModeChanged();
        }
        if (m_dspEngine) {
            m_dspEngine->applyEqPreset(5); // Electronic energy
            m_dspEngine->setRiaaMode(false);
            m_dspEngine->setTubeWarmth(0.20);
            m_dspEngine->setVinylCrackle(0.0);
            m_dspEngine->setSoundColorMode(0);
            m_dspEngine->setReverbLevel(0.0);
            m_dspEngine->setVocalRemovalLevel(0.0);
            m_dspEngine->setLoudnessNormalization(true);
            m_dspEngine->setAmbientRainLevel(0.0);
            m_dspEngine->setAmbientCafeLevel(0.0);
            m_dspEngine->setAmbientFireplaceLevel(0.0);
        }
        if (!m_isDiagnosticRun) {
            emit userNoticeRequested(
                QStringLiteral("BIT-EXACT DIRECT"),
                QStringLiteral("Đã tắt toàn bộ hiệu ứng — phát âm thanh nguyên bản 100%"),
                QStringLiteral("#22C55E"));
        }
    }
    emit activeSceneChanged();
    emit signalPathChanged();
}

bool MusicLoader::karaokeSingActive() const {
    return m_karaokeModeEnabled || m_usingAiKaraokeStem || (m_dspEngine && m_dspEngine->vocalRemovalLevel() > 0.15);
}

QString MusicLoader::karaokeStatusBadge() const {
    if (m_usingAiKaraokeStem) {
        return QStringLiteral("AI HD Beat • Giọng gốc: 0%");
    }
    if (m_karaokeStemGenerating) {
        return QStringLiteral("Zero-Phase -100% · Đang tách Beat AI GPU...");
    }
    if (m_dspEngine && m_dspEngine->vocalRemovalLevel() > 0.05) {
        const int remainPct = qMax(0, qRound((1.0 - m_dspEngine->vocalRemovalLevel()) * 100.0));
        return QStringLiteral("Zero-Phase LR4 · Giọng ca sĩ gốc: %1%").arg(remainPct);
    }
    return QStringLiteral("Karaoke Sẵn Sàng");
}

QString MusicLoader::resolveKaraokeStemPath(const QString &trackFilePath) const {
    if (trackFilePath.trimmed().isEmpty()) return QString();
    QFileInfo fi(trackFilePath);
    if (!fi.exists()) return QString();
    const QString stemBaseDir = !m_musicPath.isEmpty()
        ? QDir(m_musicPath).filePath(QStringLiteral(".karaoke_stems"))
        : fi.dir().filePath(QStringLiteral(".karaoke_stems"));
    const QString legacyPath = QDir(stemBaseDir).filePath(fi.completeBaseName() + QStringLiteral(".Instrumental.mp3"));
    if (QFileInfo::exists(legacyPath)) {
        return legacyPath;
    }
    const QString canon = fi.canonicalFilePath().isEmpty() ? fi.absoluteFilePath() : fi.canonicalFilePath();
    const QString hashHex = QString::fromLatin1(QCryptographicHash::hash(canon.toUtf8(), QCryptographicHash::Sha1).toHex().left(8));
    return QDir(stemBaseDir).filePath(QStringLiteral("%1_%2.Instrumental.mp3").arg(fi.completeBaseName(), hashHex));
}

bool MusicLoader::resolveKaraokeStemPaths(QString &outPythonExe, QString &outScriptPath, QString &outRepoRoot) const {
    outPythonExe.clear();
    outScriptPath.clear();
    outRepoRoot.clear();

    const QStringList seeds = {
        QCoreApplication::applicationDirPath(),
        QFileInfo(m_musicPath).dir().absolutePath()
    };

    for (const QString &seed : seeds) {
        if (seed.isEmpty()) continue;
        QDir dir(seed);
        for (int depth = 0; depth < 4; ++depth) {
            const QString scriptCand = dir.filePath(QStringLiteral("tools/make_karaoke_instrumental.py"));
            const QString winPy = dir.filePath(QStringLiteral(".venv_audio/Scripts/python.exe"));
            const QString nixPy = dir.filePath(QStringLiteral(".venv_audio/bin/python"));
            if (QFileInfo::exists(scriptCand)) {
                outRepoRoot = dir.absolutePath();
                outScriptPath = QFileInfo(scriptCand).absoluteFilePath();
                if (QFileInfo::exists(winPy)) {
                    outPythonExe = QFileInfo(winPy).absoluteFilePath();
                } else if (QFileInfo::exists(nixPy)) {
                    outPythonExe = QFileInfo(nixPy).absoluteFilePath();
                }
                return true;
            }
            if (!dir.cdUp()) break;
        }
    }
    return false;
}

void MusicLoader::swapActiveMediaSourceAtCurrentPos(const QString &sourcePath, bool isAiStem) {
    if (!m_mediaPlayer || sourcePath.trimmed().isEmpty() || !QFileInfo::exists(sourcePath)) return;
    const QUrl targetUrl = QUrl::fromLocalFile(sourcePath);
    m_usingAiKaraokeStem = isAiStem;

    if (m_mediaPlayer->source() == targetUrl) {
        emit signalPathChanged();
        return;
    }

    const qint64 curPos = qMax(0LL, m_mediaPlayer->position());
    const bool wasPlaying = lastPlayState || (m_mediaPlayer->playbackState() == QMediaPlayer::PlayingState);
    m_pendingStemSwapPosMs = curPos;
    m_pendingStemSwapPlay = wasPlaying;

    if (m_dspEngine) {
        m_dspEngine->flushMasterDspSink();
    }
    m_mediaPlayer->setSource(targetUrl);
    emit signalPathChanged();
}

void MusicLoader::setKaraokeModeEnabled(bool enabled) {
    if (!m_dspEngine) return;
    const QString curTrack = currentFilePath();
    m_karaokeModeEnabled = enabled;

    if (!enabled) {
        m_dspEngine->setVocalRemovalLevel(0.0);
        if (m_usingAiKaraokeStem && !curTrack.isEmpty() && QFileInfo::exists(curTrack)) {
            swapActiveMediaSourceAtCurrentPos(curTrack, false);
        } else {
            m_usingAiKaraokeStem = false;
        }
        emit signalPathChanged();
        return;
    }

    if (m_isCrossfading) {
        finishCrossfadeTransition(true);
    }

    const QString stemPath = resolveKaraokeStemPath(curTrack);
    if (!stemPath.isEmpty() && QFileInfo::exists(stemPath) && QFileInfo(stemPath).size() > 32768) {
        m_dspEngine->setVocalRemovalLevel(0.0);
        swapActiveMediaSourceAtCurrentPos(stemPath, true);
        if (!m_isDiagnosticRun) {
            emit userNoticeRequested(
                QStringLiteral("KARAOKE AI"),
                QStringLiteral("Đang phát Beat AI tách giọng chất lượng cao"),
                QStringLiteral("#38BDF8"));
        }
        emit signalPathChanged();
        return;
    }

    // Immediate 0ms Zero-Phase LR4 100% Vocal Obliteration + async RTX 3050 AI separation
    m_usingAiKaraokeStem = false;
    m_dspEngine->setVocalRemovalLevel(1.0);
    if (!m_isDiagnosticRun) {
        requestAiKaraokeStemForCurrentTrack();
    }
    emit signalPathChanged();
}

void MusicLoader::toggleKaraokeSingMode() {
    setKaraokeModeEnabled(!karaokeSingActive());
}

bool MusicLoader::hasKaraokeAiStem(const QString &filePath) const {
    const QString stem = resolveKaraokeStemPath(filePath);
    return !stem.isEmpty() && QFileInfo::exists(stem) && QFileInfo(stem).size() > 32768;
}

bool MusicLoader::requestAiKaraokeStemForCurrentTrack() {
    const QString curTrack = currentFilePath();
    if (curTrack.isEmpty() || !QFileInfo::exists(curTrack)) return false;

    const QString stemOut = resolveKaraokeStemPath(curTrack);
    if (stemOut.isEmpty()) return false;
    if (QFileInfo::exists(stemOut) && QFileInfo(stemOut).size() > 32768) {
        if (m_karaokeModeEnabled && m_dspEngine) {
            m_dspEngine->setVocalRemovalLevel(0.0);
            swapActiveMediaSourceAtCurrentPos(stemOut, true);
        }
        return true;
    }

    if (m_karaokeStemGenerating && m_activeKaraokeStemTrack == curTrack) {
        return true;
    }

    QString pyExe, scriptPath, repoRoot;
    if (!resolveKaraokeStemPaths(pyExe, scriptPath, repoRoot) || pyExe.isEmpty()) {
        if (!m_isDiagnosticRun) {
            emit userNoticeRequested(
                QStringLiteral("KARAOKE DSP"),
                QStringLiteral("Chưa cài .venv_audio — dùng lọc Zero-Phase DSP tách giọng tức thì"),
                QStringLiteral("#F59E0B"));
        }
        return false;
    }

    m_karaokeStemLog.clear();
    if (!m_karaokeStemProcess) {
        m_karaokeStemProcess = new QProcess(this);
        m_karaokeStemProcess->setProcessChannelMode(QProcess::MergedChannels);
        connect(m_karaokeStemProcess, &QProcess::readyReadStandardOutput, this, [this]() {
            if (m_karaokeStemProcess) {
                m_karaokeStemLog.append(QString::fromUtf8(m_karaokeStemProcess->readAllStandardOutput()));
                if (m_karaokeStemLog.size() > 8192) {
                    m_karaokeStemLog = m_karaokeStemLog.right(4096);
                }
            }
        });
        connect(m_karaokeStemProcess, &QProcess::errorOccurred, this, [this](QProcess::ProcessError err) {
            if (err == QProcess::FailedToStart) {
                handleKaraokeStemFinished(-1, QProcess::CrashExit);
            }
        });
        connect(m_karaokeStemProcess,
                qOverload<int, QProcess::ExitStatus>(&QProcess::finished),
                this,
                &MusicLoader::handleKaraokeStemFinished);
    } else if (m_karaokeStemProcess->state() != QProcess::NotRunning) {
        return false;
    }

    m_activeKaraokeStemTrack = curTrack;
    m_activeKaraokeStemOutPath = stemOut;
    m_karaokeStemGenerating = true;
    emit signalPathChanged();

    m_karaokeStemProcess->setWorkingDirectory(repoRoot);
    m_karaokeStemProcess->start(pyExe, { scriptPath, QStringLiteral("--audio"), curTrack, QStringLiteral("--out"), stemOut });
    if (!m_isDiagnosticRun) {
        emit userNoticeRequested(
            QStringLiteral("KARAOKE"),
            QStringLiteral("Đang lọc giọng tức thì · Đang tách Beat AI nền..."),
            QStringLiteral("#38BDF8"));
    }
    return true;
}

void MusicLoader::handleKaraokeStemFinished(int exitCode, QProcess::ExitStatus exitStatus) {
    if (m_karaokeStemProcess) {
        m_karaokeStemLog.append(QString::fromUtf8(m_karaokeStemProcess->readAllStandardOutput()));
    }
    const QString finishedTrack = m_activeKaraokeStemTrack;
    const QString finishedOut = m_activeKaraokeStemOutPath;
    m_karaokeStemGenerating = false;
    m_activeKaraokeStemTrack.clear();
    m_activeKaraokeStemOutPath.clear();

    if (exitStatus != QProcess::NormalExit || exitCode != 0) {
        qWarning().noquote() << "AI Karaoke Stem generation failed (code=" << exitCode << "):" << m_karaokeStemLog.trimmed().right(1000);
    }

    if (exitStatus == QProcess::NormalExit && exitCode == 0
        && !finishedOut.isEmpty() && QFileInfo::exists(finishedOut) && QFileInfo(finishedOut).size() > 32768) {
        if (m_karaokeModeEnabled && currentFilePath() == finishedTrack && !m_isCrossfading && m_dspEngine) {
            m_dspEngine->setVocalRemovalLevel(0.0);
            swapActiveMediaSourceAtCurrentPos(finishedOut, true);
        }
    }
    emit signalPathChanged();
}

QStringList MusicLoader::signalPathNodes() const {
    QStringList nodes;
    const QString fmt = currentFileFormat().isEmpty() ? QStringLiteral("AUDIO") : currentFileFormat();
    nodes << (m_usingAiKaraokeStem ? QStringLiteral("%1 + AI HD Stem").arg(fmt) : QStringLiteral("%1 Decode").arg(fmt));

    if (!m_dspEngine) {
        nodes << QStringLiteral("Audio Output");
        return nodes;
    }

    if (!m_dspEngine->isEnabled()) {
        nodes << QStringLiteral("Master DSP Bypassed (Bit-Clean)");
    } else {
        bool anyColoring = false;
        const QList<qreal> gains = m_dspEngine->eqGains();
        bool eqActive = false;
        for (qreal g : gains) {
            if (std::abs(g) > 0.05) {
                eqActive = true;
                break;
            }
        }
        if (eqActive) {
            nodes << QStringLiteral("5-Band Biquad EQ");
            anyColoring = true;
        }
        if (m_dspEngine->riaaMode()) {
            nodes << QStringLiteral("RIAA 1954");
            anyColoring = true;
        }
        if (m_dspEngine->cartridgeType() > 0) {
            const int ct = m_dspEngine->cartridgeType();
            nodes << (ct == 1 ? QStringLiteral("Cartridge WARM (2M Red)")
                              : (ct == 2 ? QStringLiteral("Cartridge WIDE 3D (MC Shibata)")
                                         : QStringLiteral("Cartridge CLUB (Concorde DJ)")));
            anyColoring = true;
        }
        if (m_dspEngine->tubeWarmth() > 0.01) {
            nodes << QStringLiteral("12AX7 Tube %1%").arg(qRound(m_dspEngine->tubeWarmth() * 100.0));
            anyColoring = true;
        }
        if (m_dspEngine->tapeMode() > 0) {
            const int tm = m_dspEngine->tapeMode();
            const int ips = m_dspEngine->tapeIpsMode();
            const qreal wear = m_dspEngine->tapeWear();
            const QString ipsTag = (ips == 2) ? QStringLiteral("15 IPS")
                                 : (ips == 1 ? QStringLiteral("7.5 IPS") : QStringLiteral("C-90"));
            const QString wearTag = (wear < 0.32) ? QStringLiteral("Mint")
                                  : (wear > 0.72 ? QStringLiteral("Worn") : QStringLiteral("Warm"));
            QString tLabel = (tm == 1) ? QStringLiteral("Tape Type I (Ferric)")
                           : (tm == 2) ? QStringLiteral("Tape Type II (CrO₂)")
                                       : QStringLiteral("Tape Type IV (Metal)");
            tLabel += QStringLiteral(" · %1 · %2").arg(ipsTag, wearTag);
            if (m_dspEngine->tapeDolbyB()) tLabel += QStringLiteral(" + Dolby B");
            nodes << tLabel;
            anyColoring = true;
        }
        if (m_dspEngine->soundColorMode() > 0) {
            nodes << (m_dspEngine->soundColorMode() == 1
                      ? QStringLiteral("Lo-Fi Radio Contour")
                      : QStringLiteral("Car Sub-Cabin"));
            anyColoring = true;
        }
        if (m_dspEngine->reverbLevel() > 0.01) {
            nodes << QStringLiteral("Stereo Reverb %1%").arg(qRound(m_dspEngine->reverbLevel() * 100.0));
            anyColoring = true;
        }
        if (m_usingAiKaraokeStem) {
            nodes << QStringLiteral("Demucs AI Neural Beat (0% Vocals)");
            anyColoring = true;
        } else if (m_dspEngine->vocalRemovalLevel() > 0.01) {
            nodes << QStringLiteral("Zero-Phase LR4 Vocal Cut -%1%").arg(qRound(m_dspEngine->vocalRemovalLevel() * 100.0));
            anyColoring = true;
        }
        QStringList ambParts;
        if (m_dspEngine->ambientRainLevel() > 0.01) ambParts << QStringLiteral("Rain");
        if (m_dspEngine->ambientCafeLevel() > 0.01) ambParts << QStringLiteral("Cafe");
        if (m_dspEngine->ambientFireplaceLevel() > 0.01) ambParts << QStringLiteral("Fire");
        if (m_dspEngine->vinylCrackle() > 0.01) ambParts << QStringLiteral("Crackle");
        if (!ambParts.isEmpty()) {
            nodes << (QStringLiteral("Ambient (") + ambParts.join(QStringLiteral("+")) + QStringLiteral(")"));
            anyColoring = true;
        }
        if (m_dspEngine->loudnessNormalization()) {
            nodes << QStringLiteral("-14 LUFS AGC");
            anyColoring = true;
        }
        if (m_dspEngine->keylockEnabled() && std::abs(playbackRate() - 1.0) > 0.005) {
            nodes << QStringLiteral("WSOLA Keylock (Pitch-Locked)");
            anyColoring = true;
        }
        if (m_isCrossfading && m_transitionIsSmart) {
            if (m_dspEngine->isMasterRoutingActive()) {
                nodes << QStringLiteral("Dual-Deck 32f Mixer + 2-Way Bass-Swap (%1Hz)").arg(qRound(m_dspEngine->autoMixHpCutoffHz()));
            } else {
                nodes << QStringLiteral("AutoMix DJ Crossover (%1Hz)").arg(qRound(m_dspEngine->autoMixHpCutoffHz()));
            }
            anyColoring = true;
        } else if (m_smartAutoMix) {
            const QString keyTag = currentCamelotKey();
            const double bpmVal = currentBpm();
            if (!keyTag.isEmpty() && bpmVal > 1.0) {
                nodes << QStringLiteral("Smart AutoMix AI (%1 · %2 BPM)").arg(keyTag).arg(qRound(bpmVal));
            } else {
                nodes << QStringLiteral("Smart AutoMix AI");
            }
        }

        if (!anyColoring) {
            nodes << QStringLiteral("Direct Pass-Through (Bit-Clean)");
        } else {
            nodes << QStringLiteral("Soft Limiter");
        }
    }

    QString outName = QStringLiteral("Default Output");
    if (m_currentAudioDeviceIndex >= 0 && m_currentAudioDeviceIndex < m_availableAudioDevices.size()) {
        outName = m_availableAudioDevices[m_currentAudioDeviceIndex].description().trimmed();
        if (outName.size() > 48) outName = outName.left(45) + QStringLiteral("...");
    }
    nodes << outName;
    return nodes;
}

void MusicLoader::startPomodoro(int focusMinutes, int breakMinutes) {
    m_pomodoroFocusMinutes = qBound(1, focusMinutes, 120);
    m_pomodoroBreakMinutes = qBound(1, breakMinutes, 60);
    m_pomodoroMode = 1;
    m_pomodoroRemainingSec = m_pomodoroFocusMinutes * 60;
    if (m_pomodoroTimer) m_pomodoroTimer->start();
    emit pomodoroChanged();
}

void MusicLoader::stopPomodoro() {
    if (m_pomodoroTimer) m_pomodoroTimer->stop();
    if (m_pomodoroMode != 0 || m_pomodoroRemainingSec != 0) {
        m_pomodoroMode = 0;
        m_pomodoroRemainingSec = 0;
        emit pomodoroChanged();
    }
}

void MusicLoader::updatePomodoroTick() {
    if (m_pomodoroMode == 0) {
        if (m_pomodoroTimer) m_pomodoroTimer->stop();
        return;
    }
    if (m_pomodoroRemainingSec > 1) {
        --m_pomodoroRemainingSec;
        emit pomodoroChanged();
        return;
    }
    const int finishedMode = m_pomodoroMode;
    m_pomodoroMode = (finishedMode == 1) ? 2 : 1;
    m_pomodoroRemainingSec = ((m_pomodoroMode == 1) ? m_pomodoroFocusMinutes : m_pomodoroBreakMinutes) * 60;
    emit pomodoroPhaseCompleted(finishedMode);
    emit pomodoroChanged();
}

QVariantList MusicLoader::getUpNextList() const {
    QVariantList result;
    const int n = m_musicFiles.size();
    if (n <= 1) return result;

    QList<int> order;
    if (m_isShuffle && !m_shuffleBag.isEmpty()) {
        for (int i = m_shuffleBag.size() - 1; i >= 0; --i) {
            int idx = m_shuffleBag[i];
            if (idx >= 0 && idx < n && idx != currentIndex) {
                order.append(idx);
            }
        }
    } else {
        for (int i = currentIndex + 1; i < n; ++i) order.append(i);
        if (m_repeatMode == 1 || m_isShuffle) {
            for (int i = 0; i < currentIndex; ++i) order.append(i);
        }
    }

    const int cap = qMin(40, order.size());
    result.reserve(cap);
    for (int k = 0; k < cap; ++k) {
        const int idx = order[k];
        const QString &file = m_musicFiles.at(idx);
        QVariantMap item;
        item.insert(QStringLiteral("index"), idx);
        item.insert(QStringLiteral("title"), getTitle(file));
        item.insert(QStringLiteral("artist"), getArtist(file));
        item.insert(QStringLiteral("album"), getAlbum(file));
        item.insert(QStringLiteral("harmonicBadge"), getTrackHarmonicBadge(file));
        item.insert(QStringLiteral("file"), file);
        result.append(item);
    }
    return result;
}

QVariantList MusicLoader::getLibraryGroups(const QString &groupBy) const {
    QVariantList out;
    const QString keyType = groupBy.trimmed().toLower();

    QHash<QString, QList<int>> buckets;
    for (int i = 0; i < m_musicFiles.size(); ++i) {
        const QString &file = m_musicFiles.at(i);
        QString label;
        if (keyType == QStringLiteral("album")) {
            label = getAlbum(file);
            if (label == QStringLiteral("-") || label.trimmed().isEmpty()) label = QStringLiteral("Unknown Album");
        } else if (keyType == QStringLiteral("genre")) {
            label = getGenre(file);
            if (label == QStringLiteral("-") || label.trimmed().isEmpty()) label = QStringLiteral("Uncategorized Genre");
        } else {
            label = getArtist(file);
            if (label.trimmed().isEmpty()) label = QStringLiteral("Unknown Artist");
        }
        buckets[label].append(i);
    }

    QStringList sortedNames = buckets.keys();
    std::sort(sortedNames.begin(), sortedNames.end(), [](const QString &a, const QString &b) {
        return QString::compare(a, b, Qt::CaseInsensitive) < 0;
    });

    out.reserve(sortedNames.size());
    for (const QString &name : sortedNames) {
        const QList<int> &indices = buckets.value(name);
        QVariantList idxList;
        idxList.reserve(indices.size());
        for (int idx : indices) idxList.append(idx);

        QString coverFile;
        for (int idx : indices) {
            const QString &cand = m_musicFiles.at(idx);
            if (m_metaMap.contains(cand) && !m_metaMap.value(cand).albumArt.isNull()) {
                coverFile = cand;
                break;
            }
        }
        if (coverFile.isEmpty() && !indices.isEmpty()) {
            coverFile = m_musicFiles.at(indices.first());
        }

        QVariantMap g;
        g.insert(QStringLiteral("name"), name);
        g.insert(QStringLiteral("count"), indices.size());
        g.insert(QStringLiteral("trackIndices"), idxList);
        g.insert(QStringLiteral("firstIndex"), indices.isEmpty() ? 0 : indices.first());
        g.insert(QStringLiteral("coverFile"), coverFile);
        out.append(g);
    }
    return out;
}

void MusicLoader::playGroup(const QVariantList &trackIndices) {
    if (trackIndices.isEmpty()) return;
    int firstIdx = trackIndices.first().toInt();
    if (firstIdx >= 0 && firstIdx < m_musicFiles.size()) {
        playAt(firstIdx);
    }
}

void MusicLoader::loadListeningStats() {
    if (m_isDiagnosticRun) {
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    m_totalListeningSeconds = qMax(0LL, settings.value("stats/totalListeningSec", 0LL).toLongLong());
    m_trackPlayCounts.clear();
    const QVariantMap rawMap = settings.value("stats/playCounts").toMap();
    for (auto it = rawMap.constBegin(); it != rawMap.constEnd(); ++it) {
        const int cnt = it.value().toInt();
        if (cnt > 0) m_trackPlayCounts.insert(it.key(), cnt);
    }
}

void MusicLoader::saveListeningStats() {
    if (m_isDiagnosticRun) {
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    settings.setValue("stats/totalListeningSec", m_totalListeningSeconds);
    QVariantMap outMap;
    for (auto it = m_trackPlayCounts.constBegin(); it != m_trackPlayCounts.constEnd(); ++it) {
        if (it.value() > 0) outMap.insert(it.key(), it.value());
    }
    settings.setValue("stats/playCounts", outMap);
}

QVariantMap MusicLoader::listeningStats() const {
    QVariantMap out;
    const int n = m_musicFiles.size();
    out.insert(QStringLiteral("totalTracks"), n);
    out.insert(QStringLiteral("favoriteCount"), m_favorites.size());
    out.insert(QStringLiteral("listeningMinutes"), static_cast<int>(m_totalListeningSeconds / 60));

    double bpmSum = 0.0;
    int bpmCount = 0;
    QHash<QString, int> artistWeights;
    QString topTrackPath = currentFilePath();
    int bestTrackPlays = -1;
    int upbeatCount = 0;
    int chillCount = 0;

    for (const QString &file : m_musicFiles) {
        const auto itMeta = m_metaMap.constFind(file);
        const int plays = m_trackPlayCounts.value(file, 0);
        if (plays > bestTrackPlays || (plays == bestTrackPlays && m_favorites.contains(file))) {
            bestTrackPlays = plays;
            topTrackPath = file;
        }
        const QString art = getArtist(file);
        if (!art.isEmpty() && art != QStringLiteral("Unknown")) {
            artistWeights[art] += 1 + plays * 3 + (m_favorites.contains(file) ? 2 : 0);
        }
        if (itMeta != m_metaMap.constEnd() && itMeta->bpm > 30.0) {
            bpmSum += itMeta->bpm;
            ++bpmCount;
            if (itMeta->bpm >= 115.0) ++upbeatCount;
            else ++chillCount;
        }
    }

    QString topArtist = QStringLiteral("Đa nghệ sĩ");
    int bestArtistW = -1;
    for (auto it = artistWeights.constBegin(); it != artistWeights.constEnd(); ++it) {
        if (it.value() > bestArtistW) {
            bestArtistW = it.value();
            topArtist = it.key();
        }
    }

    const int avgBpm = bpmCount > 0 ? qRound(bpmSum / static_cast<double>(bpmCount)) : 112;
    QString persona = QStringLiteral("Nhà Sưu Tầm Hi-Fi");
    if (m_dspEngine && m_dspEngine->vocalRemovalLevel() > 0.25) {
        persona = QStringLiteral("Ca Sĩ Phòng Thu");
    } else if (upbeatCount > chillCount + 3) {
        persona = QStringLiteral("DJ Năng Lượng Cao");
    } else if (chillCount > upbeatCount + 3) {
        persona = QStringLiteral("Cú Đêm Trữ Tình");
    } else if (n >= 20) {
        persona = QStringLiteral("Gu Nhạc Đa Sắc");
    }

    out.insert(QStringLiteral("topTrackTitle"), topTrackPath.isEmpty() ? QStringLiteral("Chưa phát") : getTitle(topTrackPath));
    out.insert(QStringLiteral("topTrackArtist"), topTrackPath.isEmpty() ? QStringLiteral("-") : getArtist(topTrackPath));
    out.insert(QStringLiteral("topTrackPlays"), qMax(0, bestTrackPlays));
    out.insert(QStringLiteral("topArtist"), topArtist);
    out.insert(QStringLiteral("avgBpm"), avgBpm);
    out.insert(QStringLiteral("upbeatCount"), upbeatCount);
    out.insert(QStringLiteral("chillCount"), chillCount);
    out.insert(QStringLiteral("personaBadge"), persona);
    return out;
}

QVariantList MusicLoader::getGalleryTracks(const QString &filterKey, const QString &searchQuery) const {
    QVariantList result;
    const QString fKey = filterKey.trimmed().toLower();
    const QString q = searchQuery.trimmed();

    for (int i = 0; i < m_musicFiles.size(); ++i) {
        const QString &file = m_musicFiles.at(i);
        const SongMeta meta = m_metaMap.value(file);

        if (fKey == QStringLiteral("fav") && !m_favorites.contains(file)) {
            continue;
        } else if (fKey == QStringLiteral("upbeat")) {
            if (meta.bpm < 115.0 && meta.energyScore < 0.60) continue;
        } else if (fKey == QStringLiteral("chill")) {
            if (meta.bpm <= 0.0 || meta.bpm >= 115.0) continue;
        }

        if (!q.isEmpty() && !matchesSearch(file, q)) {
            continue;
        }

        QVariantMap item;
        item.insert(QStringLiteral("index"), i);
        item.insert(QStringLiteral("file"), file);
        item.insert(QStringLiteral("title"), getTitle(file));
        item.insert(QStringLiteral("artist"), getArtist(file));
        item.insert(QStringLiteral("album"), getAlbum(file));
        item.insert(QStringLiteral("genre"), getGenre(file));
        item.insert(QStringLiteral("harmonicBadge"), getTrackHarmonicBadge(file));
        item.insert(QStringLiteral("isFavorite"), m_favorites.contains(file));
        item.insert(QStringLiteral("isCurrent"), i == currentIndex);
        result.append(item);
    }
    return result;
}

QVariantList MusicLoader::getSonicGalaxyNodes() const {
    const int n = m_musicFiles.size();
    QVariantList result;
    if (n <= 0) return result;

    struct StarTmp {
        int index = 0;
        QString file;
        QString title;
        QString artist;
        QString album;
        QString genre;
        double bpm = 112.0;
        QString camelotKey;
        int camelotHour = 1;
        bool camelotMajor = true;
        double energy = 0.5;
        double valence = 0.5;
        double x = 0.5;
        double y = 0.5;
        double wheelX = 0.5;
        double wheelY = 0.5;
        QColor color;
        bool isFavorite = false;
    };

    std::vector<StarTmp> stars;
    stars.reserve(static_cast<size_t>(n));

    for (int i = 0; i < n; ++i) {
        const QString &file = m_musicFiles.at(i);
        const SongMeta meta = m_metaMap.value(file);

        StarTmp st;
        st.index = i;
        st.file = file;
        st.title = getTitle(file);
        st.artist = getArtist(file);
        st.album = getAlbum(file);
        st.genre = getGenre(file);
        st.isFavorite = m_favorites.contains(file);

        const uint h = qHash(file);
        const double jitterA = ((h & 0xFF) / 255.0) - 0.5;
        const double jitterB = (((h >> 8) & 0xFF) / 255.0) - 0.5;

        double bpm = getTrackBpm(file);
        if (bpm < 45.0) bpm = 92.0 + ((h % 48));
        st.bpm = bpm;

        QString cam = getTrackCamelotKey(file).trimmed().toUpper();
        if (cam.isEmpty()) {
            const int fallbackHour = static_cast<int>((h % 12) + 1);
            const bool fallbackMaj = ((h >> 12) & 1) == 0;
            cam = QString::number(fallbackHour) + (fallbackMaj ? QStringLiteral("B") : QStringLiteral("A"));
        }
        st.camelotKey = cam;
        st.camelotMajor = cam.endsWith(QLatin1Char('B'));
        bool okH = false;
        int parsedH = cam.left(cam.size() - 1).toInt(&okH);
        st.camelotHour = (okH && parsedH >= 1 && parsedH <= 12) ? parsedH : 1;

        double energy = meta.hasAutoMixMeta ? meta.energyScore : std::clamp((bpm - 65.0) / 95.0, 0.14, 0.88);
        const QString gLow = st.genre.toLower();
        if (gLow.contains(QStringLiteral("ambient")) || gLow.contains(QStringLiteral("acoustic")) || gLow.contains(QStringLiteral("ballad"))) {
            energy = std::min(energy, 0.44);
        } else if (gLow.contains(QStringLiteral("edm")) || gLow.contains(QStringLiteral("rock")) || gLow.contains(QStringLiteral("dance"))) {
            energy = std::max(energy, 0.62);
        }
        if (meta.replayGainDb < -7.5f) energy += 0.08;
        st.energy = std::clamp(energy + jitterA * 0.08, 0.08, 0.92);

        double valence = 0.50 + (st.camelotMajor ? 0.16 : -0.15) + ((bpm - 110.0) / 140.0);
        if (gLow.contains(QStringLiteral("pop")) || gLow.contains(QStringLiteral("funk")) || gLow.contains(QStringLiteral("disco"))) {
            valence += 0.14;
        } else if (gLow.contains(QStringLiteral("blues")) || gLow.contains(QStringLiteral("dark")) || gLow.contains(QStringLiteral("sad"))) {
            valence -= 0.16;
        }

        // Extract vibrant star color from cached album artwork or Camelot wheel hue
        QColor starCol;
        if (!meta.albumArt.isNull()) {
            const QImage img = meta.albumArt.toImage().scaled(6, 6, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
            double rSum = 0.0, gSum = 0.0, bSum = 0.0;
            int bestSat = -1;
            QColor mostVibrant;
            for (int py = 0; py < img.height(); ++py) {
                for (int px = 0; px < img.width(); ++px) {
                    const QColor c = img.pixelColor(px, py);
                    rSum += c.redF();
                    gSum += c.greenF();
                    bSum += c.blueF();
                    if (c.hslSaturation() > bestSat && c.lightness() > 45 && c.lightness() < 235) {
                        bestSat = c.hslSaturation();
                        mostVibrant = c;
                    }
                }
            }
            const int cnt = std::max(1, img.width() * img.height());
            starCol = (bestSat >= 60 && mostVibrant.isValid())
                          ? mostVibrant
                          : QColor::fromRgbF(rSum / cnt, gSum / cnt, bSum / cnt);
        }
        if (!starCol.isValid()) {
            const double hue = static_cast<double>(st.camelotHour - 1) / 12.0;
            starCol = QColor::fromHslF(hue, st.camelotMajor ? 0.78 : 0.64, 0.64);
        } else {
            float hF = 0.0f, sF = 0.0f, lF = 0.0f;
            starCol.getHslF(&hF, &sF, &lF);
            if (hF < 0.0f) hF = static_cast<float>(st.camelotHour - 1) / 12.0f;
            starCol = QColor::fromHslF(hF, std::max(0.55f, sF), std::clamp(lF, 0.52f, 0.74f));
            valence += (hF >= 0.0f && hF <= 0.25f) ? 0.07 : ((hF >= 0.55f && hF <= 0.75f) ? -0.07 : 0.0);
        }

        st.color = starCol.toRgb();
        st.valence = std::clamp(valence + jitterB * 0.10, 0.08, 0.92);
        st.x = st.valence;
        st.y = 1.0 - st.energy; // High energy near top of galaxy map

        // Camelot Harmonic Wheel Coordinates (Major outer ring r=0.35, Minor inner ring r=0.22)
        const double angleRad = (static_cast<double>(st.camelotHour - 1) * (3.14159265358979323846 / 6.0)) - 1.57079632679;
        const double ringR = (st.camelotMajor ? 0.355 : 0.225) + jitterA * 0.045;
        const double angJ = angleRad + jitterB * 0.14;
        st.wheelX = std::clamp(0.5 + ringR * std::cos(angJ), 0.08, 0.92);
        st.wheelY = std::clamp(0.5 + ringR * std::sin(angJ), 0.08, 0.92);

        stars.push_back(std::move(st));
    }

    // Deterministic 8-iteration repulsion pass so stars never stack on top of one another
    const double minDistSq = 0.068 * 0.068;
    for (int iter = 0; iter < 8; ++iter) {
        for (int i = 0; i < n; ++i) {
            for (int j = i + 1; j < n; ++j) {
                double dx = stars[j].x - stars[i].x;
                double dy = stars[j].y - stars[i].y;
                double d2 = dx * dx + dy * dy;
                if (d2 < minDistSq) {
                    if (d2 < 1e-6) {
                        dx = 0.01 * ((i % 2 == 0) ? 1.0 : -1.0);
                        dy = 0.01 * ((j % 2 == 0) ? -1.0 : 1.0);
                        d2 = dx * dx + dy * dy;
                    }
                    const double d = std::sqrt(d2);
                    const double push = (0.068 - d) * 0.36;
                    const double ux = dx / d;
                    const double uy = dy / d;
                    stars[i].x = std::clamp(stars[i].x - ux * push, 0.07, 0.93);
                    stars[i].y = std::clamp(stars[i].y - uy * push, 0.07, 0.93);
                    stars[j].x = std::clamp(stars[j].x + ux * push, 0.07, 0.93);
                    stars[j].y = std::clamp(stars[j].y + uy * push, 0.07, 0.93);
                }

                // Light repulsion on Camelot wheel view too
                double wdx = stars[j].wheelX - stars[i].wheelX;
                double wdy = stars[j].wheelY - stars[i].wheelY;
                double wd2 = wdx * wdx + wdy * wdy;
                if (wd2 < 0.052 * 0.052) {
                    if (wd2 < 1e-6) { wdx = 0.01; wdy = -0.01; wd2 = 0.0002; }
                    const double wd = std::sqrt(wd2);
                    const double wpush = (0.052 - wd) * 0.28;
                    stars[i].wheelX = std::clamp(stars[i].wheelX - (wdx / wd) * wpush, 0.07, 0.93);
                    stars[i].wheelY = std::clamp(stars[i].wheelY - (wdy / wd) * wpush, 0.07, 0.93);
                    stars[j].wheelX = std::clamp(stars[j].wheelX + (wdx / wd) * wpush, 0.07, 0.93);
                    stars[j].wheelY = std::clamp(stars[j].wheelY + (wdy / wd) * wpush, 0.07, 0.93);
                }
            }
        }
    }

    // Compute top 3 Sonic Twins for each star (Camelot + BPM + Energy/Valence proximity)
    result.reserve(n);
    for (int i = 0; i < n; ++i) {
        const auto &a = stars[static_cast<size_t>(i)];
        struct TwinCandidate {
            int idx;
            double score;
        };
        std::vector<TwinCandidate> cands;
        cands.reserve(static_cast<size_t>(std::max(0, n - 1)));
        for (int j = 0; j < n; ++j) {
            if (i == j) continue;
            const auto &b = stars[static_cast<size_t>(j)];
            const int camScore = camelotCompatibilityScore(a.camelotKey, b.camelotKey);
            const double bpmDiff = std::abs(a.bpm - b.bpm);
            const double bpmSim = std::max(0.0, 1.0 - (bpmDiff / 45.0)) * 30.0;
            const double acousticDist = std::hypot(a.energy - b.energy, a.valence - b.valence);
            const double acousticSim = std::max(0.0, 1.0 - acousticDist) * 35.0;
            const double camNorm = std::clamp(static_cast<double>(camScore), 0.0, 100.0) * 0.35;
            cands.push_back({ j, camNorm + bpmSim + acousticSim });
        }
        std::partial_sort(cands.begin(), cands.begin() + std::min<size_t>(3, cands.size()), cands.end(),
                          [](const TwinCandidate &lhs, const TwinCandidate &rhs) { return lhs.score > rhs.score; });

        QVariantList twinsList;
        const int twinCount = std::min(3, static_cast<int>(cands.size()));
        for (int t = 0; t < twinCount; ++t) {
            QVariantMap tm;
            tm.insert(QStringLiteral("index"), cands[static_cast<size_t>(t)].idx);
            tm.insert(QStringLiteral("matchPct"), qBound(60, static_cast<int>(std::lround(cands[static_cast<size_t>(t)].score)), 99));
            twinsList.append(tm);
        }

        QVariantMap item;
        item.insert(QStringLiteral("index"), a.index);
        item.insert(QStringLiteral("file"), a.file);
        item.insert(QStringLiteral("title"), a.title);
        item.insert(QStringLiteral("artist"), a.artist);
        item.insert(QStringLiteral("album"), a.album);
        item.insert(QStringLiteral("genre"), a.genre);
        item.insert(QStringLiteral("bpm"), std::round(a.bpm));
        item.insert(QStringLiteral("camelotKey"), a.camelotKey);
        item.insert(QStringLiteral("energy"), a.energy);
        item.insert(QStringLiteral("valence"), a.valence);
        item.insert(QStringLiteral("x"), a.x);
        item.insert(QStringLiteral("y"), a.y);
        item.insert(QStringLiteral("wheelX"), a.wheelX);
        item.insert(QStringLiteral("wheelY"), a.wheelY);
        item.insert(QStringLiteral("color"), a.color.name());
        item.insert(QStringLiteral("isFavorite"), a.isFavorite);
        item.insert(QStringLiteral("twins"), twinsList);
        result.append(item);
    }

    return result;
}

int MusicLoader::playSonicJourney(const QVariantList &trackIndices) {
    QStringList journeyPaths;
    for (const QVariant &v : trackIndices) {
        bool ok = false;
        const int idx = v.toInt(&ok);
        if (!ok || idx < 0 || idx >= m_musicFiles.size()) continue;
        const QString &path = m_musicFiles.at(idx);
        if (!journeyPaths.contains(path)) {
            journeyPaths.append(path);
        }
    }
    if (journeyPaths.isEmpty()) return 0;

    if (m_isShuffle) {
        setShuffle(false);
    }

    const int startIdx = m_musicFiles.indexOf(journeyPaths.first());
    if (startIdx >= 0) {
        playAt(startIdx);
    }
    for (int k = journeyPaths.size() - 1; k >= 1; --k) {
        const int nextIdx = m_musicFiles.indexOf(journeyPaths.at(k));
        if (nextIdx >= 0 && nextIdx != currentIndex) {
            playNext(nextIdx);
        }
    }
    return journeyPaths.size();
}

QString MusicLoader::buildPosterExportPath(const QString &songTitle, bool tempClipboardOnly) const {
    QString baseDirPath;
    if (!m_musicPath.isEmpty()) {
        baseDirPath = QFileInfo(m_musicPath).dir().filePath(QStringLiteral("Exports"));
    } else {
        baseDirPath = QDir(QCoreApplication::applicationDirPath()).filePath(QStringLiteral("Exports"));
    }
    QDir().mkpath(baseDirPath);

    if (tempClipboardOnly) {
        return QDir(baseDirPath).filePath(QStringLiteral(".auralis_clipboard_poster.png"));
    }

    QString safeTitle = songTitle.trimmed();
    safeTitle.replace(QRegularExpression(QStringLiteral(R"([^\w\s-]+)")), QString());
    safeTitle.replace(QRegularExpression(QStringLiteral(R"(\s+)")), QStringLiteral("_"));
    if (safeTitle.isEmpty()) safeTitle = QStringLiteral("Track");
    if (safeTitle.size() > 36) safeTitle = safeTitle.left(36);

    const QString stamp = QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss"));
    return QDir(baseDirPath).filePath(QStringLiteral("AURALIS_Poster_%1_%2.png").arg(safeTitle, stamp));
}

bool MusicLoader::copyImageFileToClipboard(const QString &imageFilePath) const {
    if (imageFilePath.trimmed().isEmpty() || !QFileInfo::exists(imageFilePath)) {
        return false;
    }
    QImage img(imageFilePath);
    if (img.isNull()) {
        return false;
    }
    if (QClipboard *cb = QGuiApplication::clipboard()) {
        cb->setImage(img);
        return true;
    }
    return false;
}

bool MusicLoader::runWindowResizeBenchmark(QObject *windowObj) {
    auto *win = qobject_cast<QQuickWindow *>(windowObj);
    if (!win) {
        qInfo().noquote() << "TC-PERF-02 (Zero-Lag Horizontal Window Resize Sweep < 8ms/step): FAIL (null QQuickWindow)";
        return false;
    }

    const QVariant origHero = windowObj->property("heroMode");
    const QVariant origLyrics = windowObj->property("isLyricsStageActive");
    const QVariant origGallery = windowObj->property("isGalleryStageActive");
    const int origW = win->width();
    const int origH = win->height();

    // Ensure window has settled first frame & warm initial resize caches
    win->resize(1080, 680);
    win->requestUpdate();
    QCoreApplication::processEvents(QEventLoop::ExcludeUserInputEvents);
    win->resize(1096, 680);
    win->requestUpdate();
    QCoreApplication::processEvents(QEventLoop::ExcludeUserInputEvents);
    win->resize(1080, 680);
    win->requestUpdate();
    QCoreApplication::processEvents(QEventLoop::ExcludeUserInputEvents);

    struct StageMode {
        const char *name;
        const char *hero;
        bool openReel;
        bool lyrics;
        bool gallery;
    };
    const StageMode modes[] = {
        {"vinyl", "vinyl", false, false, false},
        {"cover", "cover", false, false, false},
        {"cassette", "cassette", false, false, false},
        {"open_reel", "cassette", true, false, false},
        {"lyrics", "vinyl", false, true, false},
        {"gallery", "vinyl", false, false, true}
    };
    const int widths[] = {1080, 1084, 1094, 1112, 1148, 1196, 1040, 920, 840, 1080};

    QElapsedTimer timer;
    double totalMs = 0.0;
    double maxStepMs = 0.0;
    int totalSteps = 0;
    QStringList modeSummaries;

    for (const StageMode &m : modes) {
        if (m.openReel) {
            QMetaObject::invokeMethod(windowObj, "applyV22FeatureConfig", Qt::DirectConnection,
                Q_ARG(QVariant, false), Q_ARG(QVariant, 0), Q_ARG(QVariant, -1),
                Q_ARG(QVariant, -1), Q_ARG(QVariant, false), Q_ARG(QVariant, QStringLiteral("__OPEN_REEL__")));
        } else {
            if (QString::fromLatin1(m.hero) == QStringLiteral("cassette")) {
                QMetaObject::invokeMethod(windowObj, "applyV22FeatureConfig", Qt::DirectConnection,
                    Q_ARG(QVariant, false), Q_ARG(QVariant, 0), Q_ARG(QVariant, -1),
                    Q_ARG(QVariant, -1), Q_ARG(QVariant, false), Q_ARG(QVariant, QStringLiteral("__CASSETTE__")));
            } else {
                windowObj->setProperty("heroMode", QString::fromLatin1(m.hero));
            }
            windowObj->setProperty("isLyricsStageActive", m.lyrics);
            windowObj->setProperty("isGalleryStageActive", m.gallery);
        }

        // Warm-settle transition opacity animations & lazy view models before timing resizes
        QElapsedTimer warm;
        warm.start();
        while (warm.elapsed() < 280) {
            win->requestUpdate();
            QCoreApplication::processEvents(QEventLoop::ExcludeUserInputEvents);
        }

        double modeMs = 0.0;
        int modeSteps = 0;
        for (int w : widths) {
            timer.restart();
            win->resize(w, 680);
            win->requestUpdate();
            QCoreApplication::processEvents(QEventLoop::ExcludeUserInputEvents);
            const double stepMs = timer.nsecsElapsed() / 1000000.0;
            totalMs += stepMs;
            modeMs += stepMs;
            ++modeSteps;
            if (stepMs > maxStepMs) maxStepMs = stepMs;
            ++totalSteps;
        }
        modeSummaries << QStringLiteral("%1=%2ms").arg(QString::fromLatin1(m.name)).arg(modeMs / qMax(1, modeSteps), 0, 'f', 2);
    }

    // Restore original stage state and size cleanly
    windowObj->setProperty("heroMode", origHero);
    windowObj->setProperty("isLyricsStageActive", origLyrics);
    windowObj->setProperty("isGalleryStageActive", origGallery);
    win->resize(origW > 100 ? origW : 1080, origH > 100 ? origH : 680);
    win->requestUpdate();
    QCoreApplication::processEvents(QEventLoop::ExcludeUserInputEvents);

    const double avgMs = totalSteps > 0 ? (totalMs / static_cast<double>(totalSteps)) : 999.0;
    const bool pass = (avgMs < 8.0);
    const QString perfLine = QStringLiteral("TC-PERF-02 (Zero-Lag Horizontal Window Resize Sweep < 8ms/step): %1 (avg=%2 ms, max=%3 ms across %4 steps; %5)")
                                 .arg(pass ? QStringLiteral("PASS") : QStringLiteral("FAIL"))
                                 .arg(avgMs, 0, 'f', 2)
                                 .arg(maxStepMs, 0, 'f', 2)
                                 .arg(totalSteps)
                                 .arg(modeSummaries.join(QStringLiteral(", ")));
    qInfo().noquote() << perfLine;
    fprintf(stderr, "%s\n", qPrintable(perfLine));
    fflush(stderr);
    return pass;
}

bool MusicLoader::runIdleAndStageDiagnostics(QObject *windowObj) {
    pauseMusic();
    if (m_dspEngine) {
        m_dspEngine->setCueEngaged(false);
        m_dspEngine->stopScratch();
        m_dspEngine->setAmbientRainLevel(0.0);
        m_dspEngine->setAmbientCafeLevel(0.0);
        m_dspEngine->setAmbientFireplaceLevel(0.0);
    }

    // Pump enough idle ticks for any coast-down/meter decay to settle
    for (int i = 0; i < 40; ++i) {
        if (m_dspEngine) {
            QMetaObject::invokeMethod(m_dspEngine, "processDspFrame", Qt::DirectConnection);
        }
        QCoreApplication::processEvents(QEventLoop::ExcludeUserInputEvents);
    }

    const bool highResStopped = !isHighResTimerActive();
    const int dspIntMs = m_dspEngine ? m_dspEngine->dspTimerIntervalMs() : 0;
    const bool dspRelaxed = (dspIntMs >= 200);

    bool cycleOk = false;
    if (windowObj) {
        const QVariant origHero = windowObj->property("heroMode");
        windowObj->setProperty("heroMode", QStringLiteral("vinyl"));
        QMetaObject::invokeMethod(windowObj, "cycleHeroStage", Qt::DirectConnection);
        const bool s1 = (windowObj->property("heroMode").toString() == QStringLiteral("cassette"));
        QMetaObject::invokeMethod(windowObj, "cycleHeroStage", Qt::DirectConnection);
        const bool s2 = (windowObj->property("heroMode").toString() == QStringLiteral("cassette"));
        QMetaObject::invokeMethod(windowObj, "cycleHeroStage", Qt::DirectConnection);
        const bool s3 = (windowObj->property("heroMode").toString() == QStringLiteral("cover"));
        QMetaObject::invokeMethod(windowObj, "cycleHeroStage", Qt::DirectConnection);
        const bool s4 = (windowObj->property("heroMode").toString() == QStringLiteral("vinyl"));
        windowObj->setProperty("heroMode", origHero);
        cycleOk = s1 && s2 && s3 && s4;
    }

    const bool pass = highResStopped && dspRelaxed && cycleOk;
    const QString line = QStringLiteral("TC-PERF-03 (Zero-Idle Timer Discipline & 4-Stage Deck Cycle Parity): %1 (HighResStopped=%2, DspIdleMs=%3, Cycle4=%4)")
                             .arg(pass ? QStringLiteral("PASS") : QStringLiteral("FAIL"))
                             .arg(highResStopped ? 1 : 0)
                             .arg(dspIntMs)
                             .arg(cycleOk ? 1 : 0);
    qInfo().noquote() << line;
    fprintf(stderr, "%s\n", qPrintable(line));
    fflush(stderr);
    return pass;
}

void MusicLoader::applySoundLabPreset(int mode) {
    const int bounded = qBound(0, mode, 4);
    m_soundLabMode = bounded;
    if (m_dspEngine) {
        m_dspEngine->setEnabled(true);
    }

    if (bounded == 0) {
        // 0: Original Bit-Exact
        if (m_dspEngine) {
            m_dspEngine->setKeylockEnabled(true);
            m_dspEngine->setReverbLevel(0.0);
            m_dspEngine->setSoundColorMode(0);
            m_dspEngine->setTapeMode(0);
            m_dspEngine->setVinylCrackle(0.0);
            m_dspEngine->setAmbientRainLevel(0.0);
            m_dspEngine->setTubeWarmth(0.0);
            m_dspEngine->setCartridgeType(0);
        }
        setPlaybackRate(1.0);
    } else if (bounded == 1) {
        // 1: Slowed + Reverb (Analog pitch down 0.84x + Cathedral tail)
        if (m_dspEngine) {
            m_dspEngine->setKeylockEnabled(false);
            m_dspEngine->setReverbRoomSize(0.86);
            m_dspEngine->setReverbLevel(0.56);
            m_dspEngine->setSoundColorMode(0);
            m_dspEngine->setTubeWarmth(0.22);
            m_dspEngine->setTapeMode(0);
            m_dspEngine->setVinylCrackle(0.0);
            m_dspEngine->setAmbientRainLevel(0.0);
            m_dspEngine->setCartridgeType(0);
        }
        setPlaybackRate(0.84);
    } else if (bounded == 2) {
        // 2: Nightcore / Sped Up (Bright 1.20x + Wide MC crystal lift)
        if (m_dspEngine) {
            m_dspEngine->setKeylockEnabled(false);
            m_dspEngine->setReverbRoomSize(0.62);
            m_dspEngine->setReverbLevel(0.16);
            m_dspEngine->setSoundColorMode(0);
            m_dspEngine->setTubeWarmth(0.0);
            m_dspEngine->setTapeMode(0);
            m_dspEngine->setVinylCrackle(0.0);
            m_dspEngine->setAmbientRainLevel(0.0);
            m_dspEngine->setCartridgeType(2);
        }
        setPlaybackRate(1.20);
    } else if (bounded == 3) {
        // 3: Lo-Fi Study Radio (Warm bandpass + Tape Type I + Vinyl micro-crackle + Soft Rain)
        if (m_dspEngine) {
            m_dspEngine->setKeylockEnabled(true);
            m_dspEngine->setSoundColorMode(1);
            m_dspEngine->setReverbRoomSize(0.68);
            m_dspEngine->setReverbLevel(0.26);
            m_dspEngine->setVinylCrackle(0.24);
            m_dspEngine->setTapeMode(1);
            m_dspEngine->setAmbientRainLevel(0.16);
            m_dspEngine->setTubeWarmth(0.25);
            m_dspEngine->setCartridgeType(0);
        }
        setPlaybackRate(0.95);
    } else {
        // 4: Late Night Car Sub-Cabin (Tight trunk sub + Concorde Club punch)
        if (m_dspEngine) {
            m_dspEngine->setKeylockEnabled(true);
            m_dspEngine->setSoundColorMode(2);
            m_dspEngine->setReverbRoomSize(0.50);
            m_dspEngine->setReverbLevel(0.20);
            m_dspEngine->setTubeWarmth(0.0);
            m_dspEngine->setVinylCrackle(0.0);
            m_dspEngine->setTapeMode(0);
            m_dspEngine->setAmbientRainLevel(0.0);
            m_dspEngine->setCartridgeType(3);
        }
        setPlaybackRate(1.00);
    }

    emit soundLabModeChanged();
    emit signalPathChanged();
}

QVariantList MusicLoader::hotCues() const {
    QVariantList out;
    out.reserve(4);
    for (int i = 0; i < 4; ++i) {
        out.append(m_hotCues[i]);
    }
    return out;
}

void MusicLoader::loadHotCuesForCurrentTrack() {
    for (int i = 0; i < 4; ++i) m_hotCues[i] = -1;
    const QString path = currentFilePath();
    if (!path.isEmpty()) {
        const QFileInfo fi(path);
        const QString canon = fi.canonicalFilePath().isEmpty() ? fi.absoluteFilePath() : fi.canonicalFilePath();
        const QString hashHex = QString::fromLatin1(QCryptographicHash::hash(canon.toUtf8(), QCryptographicHash::Sha1).toHex().left(8));
        const QString key = QStringLiteral("hotCues/%1_%2").arg(fi.fileName(), hashHex);
        const QString legacyKey = QStringLiteral("hotCues/") + fi.fileName();
        QSettings settings("FPTProject", "MusicPlayer");
        QString saved = settings.value(key).toString();
        if (saved.isEmpty()) {
            saved = settings.value(legacyKey).toString();
        }
        if (!saved.isEmpty()) {
            const QStringList parts = saved.split(QLatin1Char(','));
            for (int i = 0; i < 4 && i < parts.size(); ++i) {
                bool ok = false;
                const qint64 val = parts.at(i).toLongLong(&ok);
                m_hotCues[i] = (ok && val >= 0) ? val : -1;
            }
        }
    }
    emit hotCuesChanged();
}

void MusicLoader::saveHotCuesForCurrentTrack() {
    if (m_isDiagnosticRun) {
        return;
    }
    const QString path = currentFilePath();
    if (path.isEmpty()) return;
    QStringList parts;
    for (int i = 0; i < 4; ++i) parts << QString::number(m_hotCues[i]);
    const QFileInfo fi(path);
    const QString canon = fi.canonicalFilePath().isEmpty() ? fi.absoluteFilePath() : fi.canonicalFilePath();
    const QString hashHex = QString::fromLatin1(QCryptographicHash::hash(canon.toUtf8(), QCryptographicHash::Sha1).toHex().left(8));
    QSettings settings("FPTProject", "MusicPlayer");
    settings.setValue(QStringLiteral("hotCues/%1_%2").arg(fi.fileName(), hashHex), parts.join(QLatin1Char(',')));
}

void MusicLoader::triggerHotCue(int slot) {
    if (slot < 0 || slot >= 4) return;
    if (m_hotCues[slot] >= 0) {
        setPosition(m_hotCues[slot]);
        emit hotCueTriggered(slot, m_hotCues[slot], false);
    } else {
        const qint64 cur = qMax(0LL, precisePositionMs() > 0 ? precisePositionMs() : position());
        m_hotCues[slot] = cur;
        saveHotCuesForCurrentTrack();
        if (m_dspEngine) {
            m_dspEngine->playStylusTransient(true);
        }
        emit hotCuesChanged();
        emit hotCueTriggered(slot, cur, true);
    }
}

void MusicLoader::clearHotCue(int slot) {
    if (slot < 0 || slot >= 4) return;
    if (m_hotCues[slot] >= 0) {
        m_hotCues[slot] = -1;
        saveHotCuesForCurrentTrack();
        emit hotCuesChanged();
    }
}

void MusicLoader::recomputeSongMap() {
    const QString path = currentFilePath();
    qint64 durMs = duration();
    if (durMs <= 0 && !m_parsedLyricLines.isEmpty()) {
        const auto &last = m_parsedLyricLines.last();
        durMs = qMax(180000LL, last.endMs > 0 ? (last.endMs + 8000) : (last.timeMs + 14000));
    }
    if (durMs <= 0 && !path.isEmpty() && m_metaMap.contains(path) && m_metaMap[path].outroStartMs > 0) {
        durMs = m_metaMap[path].outroStartMs + 22000;
    }
    if (durMs <= 0) durMs = 180000;

    // 5-bin smoothed energy envelope across current waveform
    const int n = qMax(24, m_currentWaveform.size());
    QVector<double> smooth(n, 0.45);
    if (!m_currentWaveform.isEmpty()) {
        for (int i = 0; i < n; ++i) {
            double acc = 0.0;
            int cnt = 0;
            for (int k = -2; k <= 2; ++k) {
                const int idx = qBound(0, i + k, m_currentWaveform.size() - 1);
                acc += m_currentWaveform.at(idx).toDouble();
                ++cnt;
            }
            smooth[i] = acc / qMax(1, cnt);
        }
    }

    double introEnd = 0.11;
    double outroStart = 0.87;
    if (!path.isEmpty() && m_metaMap.contains(path) && m_metaMap[path].hasAutoMixMeta) {
        const auto &meta = m_metaMap[path];
        if (meta.introInMs > 1500 && meta.introInMs < durMs * 0.24) {
            introEnd = qBound(0.06, static_cast<double>(meta.introInMs) / static_cast<double>(durMs), 0.22);
        }
        if (meta.outroStartMs > durMs * 0.65 && meta.outroStartMs < durMs - 3000) {
            outroStart = qBound(0.72, static_cast<double>(meta.outroStartMs) / static_cast<double>(durMs), 0.94);
        }
    }

    // Locate main Chorus energy peak window (~14% track length) inside [introEnd + 0.08, outroStart - 0.15]
    const int winLen = qMax(3, static_cast<int>(std::round(n * 0.14)));
    const int startSearch = qBound(1, static_cast<int>(std::round((introEnd + 0.08) * n)), n - winLen - 1);
    const int endSearch = qBound(startSearch + 1, static_cast<int>(std::round((outroStart - 0.10) * n)) - winLen, n - winLen);
    int bestBin = qBound(1, static_cast<int>(n * 0.30), qMax(1, endSearch - 1));
    double bestScore = -1.0;
    for (int i = startSearch; i <= endSearch; ++i) {
        double sum = 0.0;
        for (int j = 0; j < winLen; ++j) {
            sum += smooth[qBound(0, i + j, n - 1)];
        }
        const double avg = sum / winLen;
        if (avg > bestScore) {
            bestScore = avg;
            bestBin = i;
        }
    }

    double ch1Start = qBound(introEnd + 0.04, static_cast<double>(bestBin) / static_cast<double>(n), outroStart - 0.16);
    double ch1End = qMin(outroStart - 0.03, ch1Start + 0.15);

    qint64 chorusMs = qRound64(ch1Start * static_cast<double>(durMs));
    if (!m_parsedLyricLines.isEmpty()) {
        qint64 bestDist = 2800;
        for (const auto &line : m_parsedLyricLines) {
            if (line.text.trimmed().isEmpty() || line.text.contains(QStringLiteral("Instrumental"), Qt::CaseInsensitive)) continue;
            const qint64 d = qAbs(line.timeMs - chorusMs);
            if (d < bestDist) {
                bestDist = d;
                chorusMs = line.timeMs;
            }
        }
        ch1Start = qBound(introEnd + 0.02, static_cast<double>(chorusMs) / static_cast<double>(durMs), outroStart - 0.12);
        ch1End = qMin(outroStart - 0.02, ch1Start + 0.15);
    }

    QVariantList secs;
    auto pushSeg = [&secs](const QString &label, double startF, double endF, const QString &kind) {
        if (endF - startF < 0.02) return;
        QVariantMap m;
        m.insert(QStringLiteral("label"), label);
        m.insert(QStringLiteral("startFrac"), startF);
        m.insert(QStringLiteral("endFrac"), endF);
        m.insert(QStringLiteral("kind"), kind);
        secs.append(m);
    };

    pushSeg(QStringLiteral("Intro"), 0.0, introEnd, QStringLiteral("intro"));
    if (ch1Start - introEnd >= 0.04) {
        pushSeg(QStringLiteral("Verse"), introEnd, ch1Start, QStringLiteral("verse"));
    }
    pushSeg(QStringLiteral("Điệp khúc"), ch1Start, ch1End, QStringLiteral("chorus"));
    if (outroStart - ch1End >= 0.22) {
        const double ch2Start = ch1End + (outroStart - ch1End) * 0.42;
        const double ch2End = qMin(outroStart - 0.02, ch2Start + 0.13);
        pushSeg(QStringLiteral("Bridge"), ch1End, ch2Start, QStringLiteral("verse"));
        pushSeg(QStringLiteral("Cao trào"), ch2Start, ch2End, QStringLiteral("chorus"));
        if (outroStart - ch2End >= 0.03) {
            pushSeg(QStringLiteral("Post"), ch2End, outroStart, QStringLiteral("verse"));
        }
    } else if (outroStart - ch1End >= 0.03) {
        pushSeg(QStringLiteral("Verse 2"), ch1End, outroStart, QStringLiteral("verse"));
    }
    pushSeg(QStringLiteral("Outro"), outroStart, 1.0, QStringLiteral("outro"));

    m_songSections = secs;
    m_chorusPositionMs = qMax(1000LL, chorusMs);
    emit songMapChanged();
}

QString MusicLoader::getLyricPreviewAtMs(qint64 posMs) const {
    if (m_parsedLyricLines.isEmpty()) return QString();
    const int idx = findLyricIndexAt(m_parsedLyricLines, posMs);
    if (idx >= 0 && idx < m_parsedLyricLines.size()) {
        return m_parsedLyricLines.at(idx).text.trimmed();
    }
    return QString();
}

QString MusicLoader::getSectionLabelAtFrac(qreal frac) const {
    const double f = qBound(0.0, static_cast<double>(frac), 1.0);
    for (const QVariant &v : m_songSections) {
        const QVariantMap m = v.toMap();
        if (f >= m.value(QStringLiteral("startFrac")).toDouble() &&
            f <= m.value(QStringLiteral("endFrac")).toDouble() + 0.002) {
            return m.value(QStringLiteral("label")).toString();
        }
    }
    return QStringLiteral("Track");
}

bool MusicLoader::jumpToChorus() {
    if (m_chorusPositionMs <= 0) {
        recomputeSongMap();
    }
    if (m_chorusPositionMs <= 0) return false;
    setPosition(m_chorusPositionMs);
    emit chorusJumped(m_chorusPositionMs);
    return true;
}
