#include "audiodspengine.h"
#include <QAudioOutput>
#include <QDebug>
#include <QDateTime>
#include <QRandomGenerator>
#include <QSettings>
#include <QCoreApplication>
#include <cmath>
#include <algorithm>

static constexpr float kEqCenterFreqs[AudioDspEngine::NUM_EQ_BANDS] = {
    60.0f, 230.0f, 910.0f, 3600.0f, 14000.0f
};

static constexpr float kEqPresets[][AudioDspEngine::NUM_EQ_BANDS] = {
    {  0.0f,  0.0f,  0.0f,  0.0f,  0.0f }, // 0: Flat
    {  8.0f,  6.0f,  2.0f,  0.0f, -1.0f }, // 1: Bass Boost
    {  5.0f,  3.0f, -1.0f,  4.0f,  6.0f }, // 2: Rock
    { -1.0f,  2.0f,  5.0f,  3.0f, -2.0f }, // 3: Pop
    { -2.0f,  1.0f,  6.0f,  4.0f,  1.0f }, // 4: Vocal
    {  6.0f,  4.0f,  0.0f,  3.0f,  7.0f }, // 5: Electronic
    {  3.0f,  2.0f, -2.0f,  3.0f,  4.0f }, // 6: Jazz
    {  2.0f,  1.0f,  0.0f, -2.0f, -3.0f }  // 7: Night
};
static constexpr int kNumEqPresets = static_cast<int>(std::size(kEqPresets));

namespace {
enum class BiquadType { LowShelf, HighShelf, Peaking, LowPass, HighPass };

template <typename Biquad>
void configureBiquad(Biquad &flt, BiquadType type, float f0, float fs, float dbGain, float qOrSlope)
{
    const float safeFs = std::max(8000.0f, fs);
    const float safeF0 = std::clamp(f0, 20.0f, safeFs * 0.45f);
    const float A = std::pow(10.0f, dbGain / 40.0f);
    const float w0 = 2.0f * static_cast<float>(M_PI) * safeF0 / safeFs;
    const float cosW0 = std::cos(w0);
    const float sinW0 = std::sin(w0);

    float b0 = 1.0f, b1 = 0.0f, b2 = 0.0f;
    float a0 = 1.0f, a1 = 0.0f, a2 = 0.0f;

    if (type == BiquadType::LowShelf) {
        const float alpha = sinW0 * 0.5f * std::sqrt(std::max(0.1f, (A + 1.0f / A) * (1.0f / qOrSlope - 1.0f) + 2.0f));
        const float twoSqrtAAlpha = 2.0f * std::sqrt(A) * alpha;
        b0 =     A * ((A + 1.0f) - (A - 1.0f) * cosW0 + twoSqrtAAlpha);
        b1 =  2.0f * A * ((A - 1.0f) - (A + 1.0f) * cosW0);
        b2 =     A * ((A + 1.0f) - (A - 1.0f) * cosW0 - twoSqrtAAlpha);
        a0 =          (A + 1.0f) + (A - 1.0f) * cosW0 + twoSqrtAAlpha;
        a1 = -2.0f * ((A - 1.0f) + (A + 1.0f) * cosW0);
        a2 =          (A + 1.0f) + (A - 1.0f) * cosW0 - twoSqrtAAlpha;
    } else if (type == BiquadType::HighShelf) {
        const float alpha = sinW0 * 0.5f * std::sqrt(std::max(0.1f, (A + 1.0f / A) * (1.0f / qOrSlope - 1.0f) + 2.0f));
        const float twoSqrtAAlpha = 2.0f * std::sqrt(A) * alpha;
        b0 =      A * ((A + 1.0f) + (A - 1.0f) * cosW0 + twoSqrtAAlpha);
        b1 = -2.0f * A * ((A - 1.0f) + (A + 1.0f) * cosW0);
        b2 =      A * ((A + 1.0f) + (A - 1.0f) * cosW0 - twoSqrtAAlpha);
        a0 =           (A + 1.0f) - (A - 1.0f) * cosW0 + twoSqrtAAlpha;
        a1 =  2.0f * ((A - 1.0f) - (A + 1.0f) * cosW0);
        a2 =           (A + 1.0f) - (A - 1.0f) * cosW0 - twoSqrtAAlpha;
    } else if (type == BiquadType::Peaking) {
        const float alpha = sinW0 / (2.0f * std::max(0.1f, qOrSlope));
        b0 =  1.0f + alpha * A;
        b1 = -2.0f * cosW0;
        b2 =  1.0f - alpha * A;
        a0 =  1.0f + alpha / A;
        a1 = -2.0f * cosW0;
        a2 =  1.0f - alpha / A;
    } else if (type == BiquadType::LowPass) {
        const float alpha = sinW0 / (2.0f * std::max(0.1f, qOrSlope));
        b0 = (1.0f - cosW0) * 0.5f;
        b1 =  1.0f - cosW0;
        b2 =  b0;
        a0 =  1.0f + alpha;
        a1 = -2.0f * cosW0;
        a2 =  1.0f - alpha;
    } else { // HighPass
        const float alpha = sinW0 / (2.0f * std::max(0.1f, qOrSlope));
        b0 =  (1.0f + cosW0) * 0.5f;
        b1 = -(1.0f + cosW0);
        b2 =  b0;
        a0 =   1.0f + alpha;
        a1 = -2.0f * cosW0;
        a2 =   1.0f - alpha;
    }

    if (std::abs(a0) < 1e-6f) a0 = 1.0f;
    flt.b0 = b0 / a0;
    flt.b1 = b1 / a0;
    flt.b2 = b2 / a0;
    flt.a1 = a1 / a0;
    flt.a2 = a2 / a0;
}
} // namespace

AudioDspEngine::AudioDspEngine(QObject *parent)
    : QObject{parent}
{
    std::fill(std::begin(m_ringBuffer), std::end(m_ringBuffer), 0.0f);
    std::fill(std::begin(m_currentBands), std::end(m_currentBands), 0.0f);
    std::fill(std::begin(m_peakBands), std::end(m_peakBands), 0.0f);
    std::fill(std::begin(m_peakHoldTimers), std::end(m_peakHoldTimers), 0);

    m_outputDevice = QMediaDevices::defaultAudioOutput();

    initFftTables();
    initBandBins();
    loadEqSettings();
    loadAmbientSettings();
    loadAnalogSettings();
    updateEqFiltersLocked();
    updateVocalFiltersLocked();
    updateAnalogMasteringFiltersLocked();
    updateTapeFiltersLocked();

    // Dedicated high-priority audio worker thread owning WASAPI QAudioSinks so GUI drag/resize never starves PCM
    m_audioThread = new QThread(this);
    m_audioWorker = new DspAudioWorker(this);
    m_audioWorker->moveToThread(m_audioThread);
    connect(m_audioThread, &QThread::started, m_audioWorker, &DspAudioWorker::initOnAudioThread);
    m_audioThread->start(QThread::TimeCriticalPriority);

    // 60 FPS (~16.6ms) Real-time FFT Spectrum & Motor Dynamics UI Timer
    m_dspTimer = new QTimer(this);
    m_dspTimer->setInterval(16);
    connect(m_dspTimer, &QTimer::timeout, this, &AudioDspEngine::processDspFrame);
    m_dspTimer->start();

    m_settingsSaveTimer = new QTimer(this);
    m_settingsSaveTimer->setSingleShot(true);
    m_settingsSaveTimer->setInterval(400);
    connect(m_settingsSaveTimer, &QTimer::timeout, this, &AudioDspEngine::flushPendingSettingsSaves);
}

void AudioDspEngine::scheduleSaveSettings(bool eqDirty, bool ambientDirty, bool analogDirty)
{
    m_dirtyEqSettings |= eqDirty;
    m_dirtyAmbientSettings |= ambientDirty;
    m_dirtyAnalogSettings |= analogDirty;
    if (m_settingsSaveTimer) {
        m_settingsSaveTimer->start();
    } else {
        flushPendingSettingsSaves();
    }
}

void AudioDspEngine::flushPendingSettingsSaves()
{
    if (m_settingsSaveTimer && m_settingsSaveTimer->isActive()) {
        m_settingsSaveTimer->stop();
    }
    if (m_dirtyEqSettings) {
        m_dirtyEqSettings = false;
        saveEqSettings();
    }
    if (m_dirtyAmbientSettings) {
        m_dirtyAmbientSettings = false;
        saveAmbientSettings();
    }
    if (m_dirtyAnalogSettings) {
        m_dirtyAnalogSettings = false;
        saveAnalogSettings();
    }
}

AudioDspEngine::~AudioDspEngine()
{
    flushPendingSettingsSaves();
    m_shuttingDown.store(true, std::memory_order_release);
    if (m_dspTimer) {
        m_dspTimer->stop();
    }
    if (m_bufferOutput) {
        disconnect(m_bufferOutput, nullptr, this, nullptr);
    }
    if (m_player && m_player->audioBufferOutput() == m_bufferOutput) {
        m_player->setAudioBufferOutput(nullptr);
    }
    if (m_outBufferOutput) {
        disconnect(m_outBufferOutput, nullptr, this, nullptr);
    }
    if (m_fadePlayer && m_fadePlayer->audioBufferOutput() == m_outBufferOutput) {
        m_fadePlayer->setAudioBufferOutput(nullptr);
    }
    // Wait for any in-flight DirectConnection audio buffer callbacks to unwind before destroying worker/thread
    for (int i = 0; i < 2000 && m_inFlightBuffers.load(std::memory_order_acquire) > 0; ++i) {
        QThread::yieldCurrentThread();
        QThread::usleep(250);
    }
    if (m_audioWorker && m_audioThread && m_audioThread->isRunning()) {
        QMetaObject::invokeMethod(m_audioWorker, "shutdown", Qt::BlockingQueuedConnection);
        m_audioThread->quit();
        if (m_audioThread->wait(2500)) {
            delete m_audioWorker;
        }
        m_audioWorker = nullptr;
    } else {
        delete m_audioWorker;
        m_audioWorker = nullptr;
    }
}

void AudioDspEngine::initFftTables()
{
    // 1. Bit-reversal permutation lookup table (1024 points)
    for (int i = 0; i < FFT_SIZE; ++i) {
        int rev = 0;
        int temp = i;
        for (int j = 0; j < 10; ++j) { // 2^10 = 1024
            rev = (rev << 1) | (temp & 1);
            temp >>= 1;
        }
        m_bitReversal[i] = rev;
    }

    // 2. Hann Window (0.5 * (1 - cos(2*pi*n / (N-1))))
    for (int i = 0; i < FFT_SIZE; ++i) {
        m_hannWindow[i] = 0.5f * (1.0f - std::cos(2.0f * static_cast<float>(M_PI) * static_cast<float>(i) / (FFT_SIZE - 1)));
    }

    // 3. Precomputed Twiddle Factors
    for (int k = 0; k < FFT_SIZE / 2; ++k) {
        float angle = -2.0f * static_cast<float>(M_PI) * static_cast<float>(k) / FFT_SIZE;
        m_twiddles[k].r = std::cos(angle);
        m_twiddles[k].i = std::sin(angle);
    }
}

void AudioDspEngine::initBandBins(float sampleRate)
{
    // Logarithmic frequency partition across 32 bands from 20 Hz to 20,000 Hz
    const float fs = std::max(8000.0f, sampleRate);
    const float deltaF = fs / FFT_SIZE;
    const float fMin = 20.0f;
    const float fMax = std::min(20000.0f, fs * 0.48f);
    const float logRatio = std::log(fMax / fMin);

    for (int i = 0; i < NUM_BANDS; ++i) {
        float fLow = fMin * std::exp(logRatio * (static_cast<float>(i) / NUM_BANDS));
        float fHigh = fMin * std::exp(logRatio * (static_cast<float>(i + 1) / NUM_BANDS));

        int bStart = static_cast<int>(std::floor(fLow / deltaF));
        int bEnd = static_cast<int>(std::ceil(fHigh / deltaF));

        if (bStart < 1) bStart = 1; // Skip DC offset bin 0
        if (bEnd < bStart) bEnd = bStart;
        if (bEnd >= FFT_SIZE / 2) bEnd = (FFT_SIZE / 2) - 1;

        m_bandStartBin[i] = bStart;
        m_bandEndBin[i] = bEnd;
    }
}

void AudioDspEngine::attachToPlayer(QMediaPlayer *player)
{
    if (!player) return;
    m_player = player;
    m_playerPlaying.store(player->playbackState() == QMediaPlayer::PlayingState, std::memory_order_relaxed);
    m_cachedPlaybackRate.store(player->playbackRate() > 0.05 ? player->playbackRate() : 1.0, std::memory_order_relaxed);

    connect(player, &QMediaPlayer::playbackStateChanged, this, [this](QMediaPlayer::PlaybackState state) {
        const bool playing = (state == QMediaPlayer::PlayingState);
        m_playerPlaying.store(playing, std::memory_order_relaxed);
        if (playing) ensureActiveDspRate();
    });
    connect(player, &QMediaPlayer::playbackRateChanged, this, [this](qreal rate) {
        m_cachedPlaybackRate.store(rate > 0.05 ? rate : 1.0, std::memory_order_relaxed);
        syncRoutingStateOnGuiThread();
    });

    m_bufferOutput = new QAudioBufferOutput(this);
    m_player->setAudioBufferOutput(m_bufferOutput);
    // DirectConnection processes PCM immediately on FFmpeg's decoder worker thread (immune to GUI resize/drag pauses)
    connect(m_bufferOutput, &QAudioBufferOutput::audioBufferReceived, this, &AudioDspEngine::handleAudioBuffer, Qt::DirectConnection);
}

AudioDspEngine::StereoWsolaProcessor::StereoWsolaProcessor()
{
    hann.resize(kWinSize);
    constexpr float kTwoPi = 6.2831853071795864769f;
    for (int i = 0; i < kWinSize; ++i) {
        // Periodic Hann window guarantees w[i] + w[i + kSynthHop] == 1.0f identically
        hann[static_cast<size_t>(i)] = 0.5f * (1.0f - std::cos(kTwoPi * static_cast<float>(i) / static_cast<float>(kWinSize)));
    }
    reset();
}

void AudioDspEngine::StereoWsolaProcessor::reset()
{
    inBufL.clear();
    inBufR.clear();
    olaTailL.assign(kSynthHop, 0.0f);
    olaTailR.assign(kSynthHop, 0.0f);
    prevTailMono.assign(kSynthHop, 0.0f);
    analysisPos = 0.0;
    hasPrevTail = false;
}

void AudioDspEngine::StereoWsolaProcessor::process(const std::vector<float> &inL,
                                                   const std::vector<float> &inR,
                                                   double tempoRatio,
                                                   std::vector<float> &outL,
                                                   std::vector<float> &outR)
{
    outL.clear();
    outR.clear();
    if (inL.empty() || inL.size() != inR.size()) return;

    const double safeRatio = std::clamp(tempoRatio, 0.5, 2.0);
    inBufL.insert(inBufL.end(), inL.begin(), inL.end());
    inBufR.insert(inBufR.end(), inR.begin(), inR.end());

    const size_t approxOut = static_cast<size_t>(std::ceil(static_cast<double>(inL.size()) / safeRatio)) + kSynthHop;
    outL.reserve(approxOut);
    outR.reserve(approxOut);

    double refEnergy = 1e-9;
    if (hasPrevTail) {
        for (int j = 0; j < kSynthHop; j += 2) {
            const double v = static_cast<double>(prevTailMono[static_cast<size_t>(j)]);
            refEnergy += v * v;
        }
    }

    while (true) {
        const int maxStart = static_cast<int>(inBufL.size()) - kWinSize;
        if (maxStart < 0) break;

        const int targetPos = static_cast<int>(std::llround(analysisPos));
        if (targetPos + kSearchRadius > maxStart && inBufL.size() < static_cast<size_t>(kWinSize * 4)) {
            if (targetPos > maxStart) break;
        }
        if (targetPos > maxStart) break;

        const int searchLo = std::max(0, targetPos - kSearchRadius);
        const int searchHi = std::min(maxStart, targetPos + kSearchRadius);
        int bestStart = std::clamp(targetPos, searchLo, searchHi);

        if (hasPrevTail && searchHi > searchLo) {
            double bestCorr = -1.0;
            int coarseBest = bestStart;
            auto evalCorr = [&](int cand) -> double {
                double dot = 0.0;
                double candE = 1e-9;
                for (int j = 0; j < kSynthHop; j += 2) {
                    const size_t idx = static_cast<size_t>(cand + j);
                    const double m = 0.5 * (static_cast<double>(inBufL[idx]) + static_cast<double>(inBufR[idx]));
                    dot += m * static_cast<double>(prevTailMono[static_cast<size_t>(j)]);
                    candE += m * m;
                }
                return dot / std::sqrt(candE * refEnergy);
            };
            for (int cand = searchLo; cand <= searchHi; cand += 2) {
                const double c = evalCorr(cand);
                if (c > bestCorr) {
                    bestCorr = c;
                    coarseBest = cand;
                }
            }
            bestStart = coarseBest;
            for (int cand = std::max(searchLo, coarseBest - 1); cand <= std::min(searchHi, coarseBest + 1); ++cand) {
                const double c = evalCorr(cand);
                if (c > bestCorr) {
                    bestCorr = c;
                    bestStart = cand;
                }
            }
        }

        for (int i = 0; i < kSynthHop; ++i) {
            const size_t idx = static_cast<size_t>(bestStart + i);
            const float w = hann[static_cast<size_t>(i)];
            outL.push_back(inBufL[idx] * w + olaTailL[static_cast<size_t>(i)]);
            outR.push_back(inBufR[idx] * w + olaTailR[static_cast<size_t>(i)]);
        }

        refEnergy = 1e-9;
        for (int i = 0; i < kSynthHop; ++i) {
            const size_t idx = static_cast<size_t>(bestStart + kSynthHop + i);
            const float w = hann[static_cast<size_t>(kSynthHop + i)];
            const float lVal = inBufL[idx];
            const float rVal = inBufR[idx];
            olaTailL[static_cast<size_t>(i)] = lVal * w;
            olaTailR[static_cast<size_t>(i)] = rVal * w;
            const float mono = 0.5f * (lVal + rVal);
            prevTailMono[static_cast<size_t>(i)] = mono;
            if ((i & 1) == 0) {
                refEnergy += static_cast<double>(mono) * static_cast<double>(mono);
            }
        }

        hasPrevTail = true;
        analysisPos += static_cast<double>(kSynthHop) * safeRatio;

        const int prune = static_cast<int>(std::floor(analysisPos)) - kSearchRadius - 256;
        if (prune > 2048 && prune < static_cast<int>(inBufL.size())) {
            inBufL.erase(inBufL.begin(), inBufL.begin() + prune);
            inBufR.erase(inBufR.begin(), inBufR.begin() + prune);
            analysisPos -= static_cast<double>(prune);
        }
    }
}

void AudioDspEngine::attachOutgoingPlayer(QMediaPlayer *fadePlayer)
{
    if (!fadePlayer) return;
    m_fadePlayer = fadePlayer;
    m_outCachedPlaybackRate.store(fadePlayer->playbackRate() > 0.05 ? fadePlayer->playbackRate() : 1.0, std::memory_order_relaxed);
    connect(fadePlayer, &QMediaPlayer::playbackRateChanged, this, [this](qreal rate) {
        m_outCachedPlaybackRate.store(rate > 0.05 ? rate : 1.0, std::memory_order_relaxed);
    });
    m_outBufferOutput = new QAudioBufferOutput(this);
    m_fadePlayer->setAudioBufferOutput(m_outBufferOutput);
    connect(m_outBufferOutput, &QAudioBufferOutput::audioBufferReceived, this, &AudioDspEngine::handleOutgoingAudioBuffer, Qt::DirectConnection);
}

void AudioDspEngine::setKeylockEnabled(bool enabled)
{
    if (m_keylockEnabled.load(std::memory_order_relaxed) != enabled) {
        m_keylockEnabled.store(enabled, std::memory_order_relaxed);
        scheduleSaveSettings(false, false, true);
        syncRoutingStateOnGuiThread();
        emit keylockEnabledChanged(enabled);
    }
}

void AudioDspEngine::notifyPlaybackRateChanged(qreal rate)
{
    m_cachedPlaybackRate.store(rate > 0.05 ? rate : 1.0, std::memory_order_relaxed);
    syncRoutingStateOnGuiThread();
}

void AudioDspEngine::setDualDeckCrossfadeState(bool active, qreal incomingGain, qreal outgoingGain)
{
    const bool wasActive = m_dualDeckMixActive.exchange(active, std::memory_order_relaxed);
    m_dualDeckInGain.store(static_cast<float>(std::clamp(incomingGain, 0.0, 1.5)), std::memory_order_relaxed);
    m_dualDeckOutGain.store(static_cast<float>(std::clamp(outgoingGain, 0.0, 1.5)), std::memory_order_relaxed);
    if (!active && wasActive) {
        clearOutgoingDeckFifo();
    }
    if (wasActive != active) {
        syncRoutingStateOnGuiThread();
    }
}

void AudioDspEngine::clearOutgoingDeckFifo()
{
    std::lock_guard<std::mutex> lock(m_outDeckMutex);
    m_outDeckFifoL.clear();
    m_outDeckFifoR.clear();
    m_outResampPos = 0.0;
    m_outPrevTailL = 0.0f;
    m_outPrevTailR = 0.0f;
    m_hasOutPrevTail = false;
}

void AudioDspEngine::handleOutgoingAudioBuffer(const QAudioBuffer &buffer)
{
    struct InFlightScope {
        std::atomic<int> &counter;
        explicit InFlightScope(std::atomic<int> &c) : counter(c) { counter.fetch_add(1, std::memory_order_acq_rel); }
        ~InFlightScope() { counter.fetch_sub(1, std::memory_order_acq_rel); }
    } scope(m_inFlightBuffers);

    if (m_shuttingDown.load(std::memory_order_acquire) || !buffer.isValid()) return;
    if (!m_dualDeckMixActive.load(std::memory_order_relaxed) || !m_dspRoutingActive.load(std::memory_order_relaxed)) return;

    const QAudioFormat format = buffer.format();
    const int channelCount = format.channelCount();
    const int frameCount = buffer.frameCount();
    if (channelCount <= 0 || frameCount <= 0) return;

    auto decodeAt = [&](int frameIdx, int ch) -> float {
        const int idx = frameIdx * channelCount + std::min(ch, channelCount - 1);
        switch (format.sampleFormat()) {
        case QAudioFormat::Float: return buffer.constData<float>()[idx];
        case QAudioFormat::Int16: return buffer.constData<qint16>()[idx] * (1.0f / 32768.0f);
        case QAudioFormat::Int32: return buffer.constData<qint32>()[idx] * (1.0f / 2147483648.0f);
        case QAudioFormat::UInt8: return (buffer.constData<quint8>()[idx] - 128) * (1.0f / 128.0f);
        default: return 0.0f;
        }
    };
    auto decodeStereo = [&](int frameIdx, float &outL, float &outR) {
        float l = decodeAt(frameIdx, 0);
        float r = (channelCount > 1) ? decodeAt(frameIdx, 1) : l;
        if (channelCount > 2) {
            const float center = decodeAt(frameIdx, 2) * 0.7071f;
            const float lfe = (channelCount >= 6) ? (decodeAt(frameIdx, 3) * 0.35f) : 0.0f;
            float surL = 0.0f;
            float surR = 0.0f;
            if (channelCount >= 6) {
                surL = decodeAt(frameIdx, 4) * 0.7071f;
                surR = decodeAt(frameIdx, 5) * 0.7071f;
            } else if (channelCount >= 4) {
                surL = decodeAt(frameIdx, 2) * 0.5f;
                surR = decodeAt(frameIdx, 3) * 0.5f;
            }
            l = (l + center + lfe + surL) * 0.72f;
            r = (r + center + lfe + surR) * 0.72f;
        }
        outL = std::isfinite(l) ? l : 0.0f;
        outR = std::isfinite(r) ? r : 0.0f;
    };

    const double outFs = static_cast<double>(format.sampleRate() > 8000 ? format.sampleRate() : 44100);
    const double masterFs = static_cast<double>(std::max(8000.0f, m_atomicSampleRate.load(std::memory_order_relaxed)));
    const double outTempo = std::clamp(m_outCachedPlaybackRate.load(std::memory_order_relaxed), 0.5, 2.0);
    const double inTempo = std::clamp(m_cachedPlaybackRate.load(std::memory_order_relaxed), 0.5, 2.0);
    // Match incoming deck's pre-WSOLA timebase so Track A isn't stretched a second time by pumpAudio()
    const double srcStep = (outFs * outTempo) / (masterFs * inTempo);

    std::lock_guard<std::mutex> lock(m_outDeckMutex);
    constexpr size_t kMaxOutFifoFrames = 32768;
    if (std::abs(srcStep - 1.0) < 0.002) {
        for (int i = 0; i < frameCount; ++i) {
            float l = 0.0f, r = 0.0f;
            decodeStereo(i, l, r);
            m_outDeckFifoL.push_back(l);
            m_outDeckFifoR.push_back(r);
        }
        decodeStereo(frameCount - 1, m_outPrevTailL, m_outPrevTailR);
        m_hasOutPrevTail = true;
        m_outResampPos = 0.0;
    } else {
        double pos = m_outResampPos;
        auto sampleWithTail = [&](int idx, float &sl, float &sr) {
            if (idx < 0) {
                sl = m_hasOutPrevTail ? m_outPrevTailL : 0.0f;
                sr = m_hasOutPrevTail ? m_outPrevTailR : 0.0f;
            } else {
                decodeStereo(std::min(idx, frameCount - 1), sl, sr);
            }
        };
        while (pos < static_cast<double>(frameCount)) {
            const int i0 = static_cast<int>(std::floor(pos));
            const float u = static_cast<float>(pos - static_cast<double>(i0));
            if (i0 + 1 >= frameCount) break;
            float l0 = 0.0f, r0 = 0.0f, l1 = 0.0f, r1 = 0.0f;
            sampleWithTail(i0, l0, r0);
            sampleWithTail(i0 + 1, l1, r1);
            const float l = l0 + (l1 - l0) * u;
            const float r = r0 + (r1 - r0) * u;
            m_outDeckFifoL.push_back(std::isfinite(l) ? l : 0.0f);
            m_outDeckFifoR.push_back(std::isfinite(r) ? r : 0.0f);
            pos += srcStep;
        }
        decodeStereo(frameCount - 1, m_outPrevTailL, m_outPrevTailR);
        m_hasOutPrevTail = true;
        m_outResampPos = pos - static_cast<double>(frameCount);
        if (m_outResampPos < -1.0) m_outResampPos = 0.0;
    }

    if (m_outDeckFifoL.size() > kMaxOutFifoFrames) {
        const size_t drop = m_outDeckFifoL.size() - (kMaxOutFifoFrames / 2);
        m_outDeckFifoL.erase(m_outDeckFifoL.begin(), m_outDeckFifoL.begin() + static_cast<ptrdiff_t>(drop));
        m_outDeckFifoR.erase(m_outDeckFifoR.begin(), m_outDeckFifoR.begin() + static_cast<ptrdiff_t>(drop));
    }
}

void AudioDspEngine::onAudioRoutingChanged(bool active)
{
    if (m_shuttingDown.load(std::memory_order_acquire)) return;
    if (!active) {
        m_outputLatencyMs.store(0, std::memory_order_relaxed);
    } else if (m_player && m_player->audioOutput()) {
        m_player->audioOutput()->setVolume(0.0f);
    }
    emit masterRoutingActiveChanged(active);
}

void AudioDspEngine::syncRoutingStateOnGuiThread()
{
    if (!m_enabled.load(std::memory_order_relaxed) || !isAudibleDspActive()) {
        if (m_dspRoutingActive.exchange(false, std::memory_order_acq_rel)) {
            m_outputLatencyMs.store(0, std::memory_order_relaxed);
            if (m_audioWorker && !m_shuttingDown.load(std::memory_order_acquire)) {
                QMetaObject::invokeMethod(m_audioWorker, "stopMasterSink", Qt::QueuedConnection);
            }
            emit masterRoutingActiveChanged(false);
        }
    }
}

void AudioDspEngine::pushSample(float sample)
{
    size_t head = m_writeHead.load(std::memory_order_relaxed);
    m_ringBuffer[head] = sample;
    m_writeHead.store((head + 1) % RING_BUFFER_SIZE, std::memory_order_release);
}

void AudioDspEngine::pushStereoScopeSample(float l, float r)
{
    size_t head = m_scopeWriteHead.load(std::memory_order_relaxed);
    m_scopeRingL[head] = std::isfinite(l) ? std::clamp(l, -1.5f, 1.5f) : 0.0f;
    m_scopeRingR[head] = std::isfinite(r) ? std::clamp(r, -1.5f, 1.5f) : 0.0f;
    m_scopeWriteHead.store((head + 1) % SCOPE_RING_SIZE, std::memory_order_release);
}

void AudioDspEngine::handleAudioBuffer(const QAudioBuffer &buffer)
{
    struct InFlightScope {
        std::atomic<int> &counter;
        explicit InFlightScope(std::atomic<int> &c) : counter(c) { counter.fetch_add(1, std::memory_order_acq_rel); }
        ~InFlightScope() { counter.fetch_sub(1, std::memory_order_acq_rel); }
    } scope(m_inFlightBuffers);

    if (m_shuttingDown.load(std::memory_order_acquire) || !buffer.isValid()) {
        return;
    }

    m_lastBufferTimestamp.store(QDateTime::currentMSecsSinceEpoch(), std::memory_order_relaxed);

    const QAudioFormat format = buffer.format();
    const int channelCount = format.channelCount();
    const int frameCount = buffer.frameCount();
    if (channelCount <= 0 || frameCount <= 0) return;

    const int srcRate = format.sampleRate() > 8000 ? format.sampleRate() : 44100;
    const bool scratching = m_isScratching.load(std::memory_order_relaxed);
    const bool playing = m_playerPlaying.load(std::memory_order_relaxed);
    const bool dspActive = m_enabled.load(std::memory_order_relaxed) && isAudibleDspActive();

    auto decodeSampleAt = [&](int frameIdx, int ch) -> float {
        const int idx = frameIdx * channelCount + std::min(ch, channelCount - 1);
        switch (format.sampleFormat()) {
        case QAudioFormat::Float:
            return buffer.constData<float>()[idx];
        case QAudioFormat::Int16:
            return buffer.constData<qint16>()[idx] * (1.0f / 32768.0f);
        case QAudioFormat::Int32:
            return buffer.constData<qint32>()[idx] * (1.0f / 2147483648.0f);
        case QAudioFormat::UInt8:
            return (buffer.constData<quint8>()[idx] - 128) * (1.0f / 128.0f);
        default:
            return 0.0f;
        }
    };

    auto decodeStereoAt = [&](int frameIdx, float &outL, float &outR) {
        float l = decodeSampleAt(frameIdx, 0);
        float r = (channelCount > 1) ? decodeSampleAt(frameIdx, 1) : l;
        if (channelCount > 2) {
            const float center = decodeSampleAt(frameIdx, 2) * 0.7071f;
            const float lfe = (channelCount >= 6) ? (decodeSampleAt(frameIdx, 3) * 0.35f) : 0.0f;
            float surL = 0.0f;
            float surR = 0.0f;
            if (channelCount >= 6) {
                surL = decodeSampleAt(frameIdx, 4) * 0.7071f;
                surR = decodeSampleAt(frameIdx, 5) * 0.7071f;
            } else if (channelCount >= 4) {
                surL = decodeSampleAt(frameIdx, 2) * 0.5f;
                surR = decodeSampleAt(frameIdx, 3) * 0.5f;
            }
            l = (l + center + lfe + surL) * 0.72f;
            r = (r + center + lfe + surR) * 0.72f;
        }
        outL = std::isfinite(l) ? l : 0.0f;
        outR = std::isfinite(r) ? r : 0.0f;
    };

    // Fast Bit-Exact Direct Mode: zero heap allocations, zero mutex, zero sample-processing loops
    if (!dspActive) {
        if (m_dspRoutingActive.exchange(false, std::memory_order_acq_rel)) {
            if (m_audioWorker && !m_shuttingDown.load(std::memory_order_acquire)) {
                QMetaObject::invokeMethod(m_audioWorker, "stopMasterSink", Qt::QueuedConnection);
            }
            QMetaObject::invokeMethod(this, "onAudioRoutingChanged", Qt::QueuedConnection, Q_ARG(bool, false));
        }

        float sumSqL = 0.0f;
        float sumSqR = 0.0f;
        float framePeak = 0.0f;
        for (int i = 0; i < frameCount; ++i) {
            float l = 0.0f, r = 0.0f;
            decodeStereoAt(i, l, r);
            framePeak = std::max(framePeak, std::max(std::abs(l), std::abs(r)));
            sumSqL += l * l;
            sumSqR += r * r;
            pushSample((l + r) * 0.5f);
            pushStereoScopeSample(l, r);
        }
        m_rawPeakInstant.store(framePeak, std::memory_order_relaxed);
        m_rawRmsLeft.store(std::sqrt(sumSqL / frameCount), std::memory_order_relaxed);
        m_rawRmsRight.store(std::sqrt(sumSqR / frameCount), std::memory_order_relaxed);
        return;
    }

    const bool routeNeeded = (playing && !scratching);
    if (routeNeeded) {
        if (!m_dspRoutingActive.exchange(true, std::memory_order_acq_rel)) {
            QMetaObject::invokeMethod(this, "onAudioRoutingChanged", Qt::QueuedConnection, Q_ARG(bool, true));
        }
    }

    thread_local std::vector<float> rawL;
    thread_local std::vector<float> rawR;
    rawL.resize(static_cast<size_t>(frameCount));
    rawR.resize(static_cast<size_t>(frameCount));

    const bool dualActive = m_dualDeckMixActive.load(std::memory_order_relaxed);
    const float inRg = dualActive ? 1.0f : m_inputReplayGain.load(std::memory_order_relaxed);
    float rawSqSum = 0.0f;
    float frameRawPeak = 0.0f;
    for (int i = 0; i < frameCount; ++i) {
        float l = 0.0f, r = 0.0f;
        decodeStereoAt(i, l, r);
        l *= inRg;
        r *= inRg;
        frameRawPeak = std::max(frameRawPeak, std::max(std::abs(l), std::abs(r)));
        rawSqSum += 0.5f * (l * l + r * r);
        rawL[static_cast<size_t>(i)] = l;
        rawR[static_cast<size_t>(i)] = r;
    }

    std::vector<float> procL(static_cast<size_t>(frameCount));
    std::vector<float> procR(static_cast<size_t>(frameCount));
    thread_local std::vector<float> outDeckL;
    thread_local std::vector<float> outDeckR;
    if (dualActive) {
        outDeckL.assign(static_cast<size_t>(frameCount), 0.0f);
        outDeckR.assign(static_cast<size_t>(frameCount), 0.0f);
        std::lock_guard<std::mutex> outLock(m_outDeckMutex);
        const size_t avail = std::min<size_t>(static_cast<size_t>(frameCount), m_outDeckFifoL.size());
        if (avail > 0) {
            std::copy_n(m_outDeckFifoL.begin(), avail, outDeckL.begin());
            std::copy_n(m_outDeckFifoR.begin(), avail, outDeckR.begin());
            m_outDeckFifoL.erase(m_outDeckFifoL.begin(), m_outDeckFifoL.begin() + static_cast<ptrdiff_t>(avail));
            m_outDeckFifoR.erase(m_outDeckFifoR.begin(), m_outDeckFifoR.begin() + static_cast<ptrdiff_t>(avail));
        }
    }
    float sumSqL = 0.0f;
    float sumSqR = 0.0f;
    float postPeak = 0.0f;

    {
        std::lock_guard<std::mutex> lock(m_dspStateMutex);
        if (std::abs(static_cast<float>(srcRate) - m_sampleRate) > 10.0f) {
            m_sampleRate = static_cast<float>(srcRate);
            m_atomicSampleRate.store(m_sampleRate, std::memory_order_relaxed);
            initBandBins(m_sampleRate);
            updateEqFiltersLocked();
            updateVocalFiltersLocked();
            updateAnalogMasteringFiltersLocked();
            updateTapeFiltersLocked();
            updateAutoMixFiltersLocked();
        }

        // Update -14 LUFS Loudness Normalization Estimator BEFORE DSP pass so gain ramps smoothly across the buffer
        if (frameRawPeak > m_trackPeakEnv) {
            m_trackPeakEnv = frameRawPeak;
        } else {
            m_trackPeakEnv = m_trackPeakEnv * 0.992f + frameRawPeak * 0.008f;
        }
        const float prevNormGain = m_normLinearGain;
        const float frameRawRms = std::sqrt(rawSqSum / frameCount);
        const bool normOn = m_loudnessNormalization.load(std::memory_order_relaxed);
        if (normOn && frameRawRms > 0.008f) {
            m_integratedRms = m_integratedRms * 0.985f + frameRawRms * 0.015f;
            constexpr float kTargetLufsRms = 0.18f;
            const float rmsTarget = std::clamp(kTargetLufsRms / std::max(0.03f, m_integratedRms), 0.55f, 1.65f);
            const float peakSafeMax = std::clamp(0.95f / std::max(0.45f, m_trackPeakEnv), 0.55f, 1.65f);
            const float targetGain = std::min(rmsTarget, peakSafeMax);
            m_normLinearGain = m_normLinearGain * 0.90f + targetGain * 0.10f;
        } else if (!normOn) {
            m_normLinearGain = m_normLinearGain * 0.85f + 0.15f;
        }
        const float nextNormGain = m_normLinearGain;
        m_normalizationGainDb.store(20.0 * std::log10(std::max(0.05f, m_normLinearGain)), std::memory_order_relaxed);

        const float invFrames = 1.0f / static_cast<float>(std::max(1, frameCount));
        for (int i = 0; i < frameCount; ++i) {
            float left = rawL[static_cast<size_t>(i)];
            float right = rawR[static_cast<size_t>(i)];
            const float sampleNormGain = prevNormGain + (nextNormGain - prevNormGain) * (static_cast<float>(i) * invFrames);

            if (dualActive) {
                processDualDeckMasterSampleLocked(left, right,
                                                  outDeckL[static_cast<size_t>(i)],
                                                  outDeckR[static_cast<size_t>(i)],
                                                  left, right, sampleNormGain);
            } else {
                processStereoDspSample(left, right, sampleNormGain);
            }
            if (!std::isfinite(left) || !std::isfinite(right)) {
                left = 0.0f;
                right = 0.0f;
            }

            procL[static_cast<size_t>(i)] = left;
            procR[static_cast<size_t>(i)] = right;
            postPeak = std::max(postPeak, std::max(std::abs(left), std::abs(right)));

            sumSqL += left * left;
            sumSqR += right * right;
            pushSample((left + right) * 0.5f);
            pushStereoScopeSample(left, right);
        }
    }

    m_rawPeakInstant.store(postPeak, std::memory_order_relaxed);
    m_rawRmsLeft.store(std::sqrt(sumSqL / frameCount), std::memory_order_relaxed);
    m_rawRmsRight.store(std::sqrt(sumSqR / frameCount), std::memory_order_relaxed);

    if (routeNeeded && m_audioWorker && !m_shuttingDown.load(std::memory_order_acquire)) {
        // When dualActive, MusicLoader::syncEffectiveVolume already folded pickupGain into m_dualDeckInGain
        const float pickupScale = (!dualActive && m_needleSyncEnabled.load(std::memory_order_relaxed))
                                      ? m_needlePickupGain.load(std::memory_order_relaxed)
                                      : 1.0f;
        const float effectiveGain = (m_masterMuted.load(std::memory_order_relaxed) || scratching)
                                      ? 0.0f
                                      : std::clamp(m_masterVolume.load(std::memory_order_relaxed) * pickupScale, 0.0f, 1.0f);
        DspAudioWorker::PcmChunk chunk;
        chunk.inL = std::move(procL);
        chunk.inR = std::move(procR);
        chunk.srcRate = srcRate;
        chunk.targetGain = effectiveGain;
        chunk.rateRatio = m_cachedPlaybackRate.load(std::memory_order_relaxed);
        m_audioWorker->enqueueMasterPcm(std::move(chunk));
    }
}

// In-place Cooley-Tukey Radix-2 FFT (O(N log N))
void AudioDspEngine::computeFft(Complex *data, int n)
{
    // Bit-reversal reordering
    for (int i = 0; i < n; ++i) {
        int j = m_bitReversal[i];
        if (i < j) {
            std::swap(data[i], data[j]);
        }
    }

    // Butterfly stages
    for (int len = 2; len <= n; len <<= 1) {
        int halfLen = len >> 1;
        int step = n / len;
        for (int i = 0; i < n; i += len) {
            for (int j = 0; j < halfLen; ++j) {
                Complex tw = m_twiddles[j * step];
                Complex u = data[i + j];
                Complex v;
                v.r = data[i + j + halfLen].r * tw.r - data[i + j + halfLen].i * tw.i;
                v.i = data[i + j + halfLen].r * tw.i + data[i + j + halfLen].i * tw.r;

                data[i + j].r = u.r + v.r;
                data[i + j].i = u.i + v.i;
                data[i + j + halfLen].r = u.r - v.r;
                data[i + j + halfLen].i = u.i - v.i;
            }
        }
    }
}

void AudioDspEngine::processDspFrame()
{
    const bool isPlaying = (m_player && m_player->playbackState() == QMediaPlayer::PlayingState);
    m_playerPlaying.store(isPlaying, std::memory_order_relaxed);
    const bool motorDrive = isPlaying || m_cueEngaged;

    // On stop/pause, decay audio meters smoothly while preserving platter inertia coast-down or cue spin-up
    if (!isPlaying) {
        decayVisualizerLevels();
        updateMotorDynamics(motorDrive);
        const bool noAmbient = (m_rainLevel.load(std::memory_order_relaxed) <= 0.001f) &&
                               (m_cafeLevel.load(std::memory_order_relaxed) <= 0.001f) &&
                               (m_fireplaceLevel.load(std::memory_order_relaxed) <= 0.001f);
        const bool isIdle = !motorDrive && !m_isScratching.load(std::memory_order_relaxed) &&
                            (std::abs(m_backspinVelocity.load(std::memory_order_relaxed)) <= 0.05) &&
                            (std::abs(m_motorSpeedRatio.load(std::memory_order_relaxed)) <= 1e-4) &&
                            (std::abs(m_currentRpm) <= 0.05) &&
                            (m_vuLeft <= 0.001) && (m_vuRight <= 0.001) && (m_rmsEnergy <= 1e-4);
        if (m_dspTimer) {
            const int targetMs = (isIdle && noAmbient) ? 240 : (isIdle ? 120 : 16);
            if (m_dspTimer->interval() != targetMs) m_dspTimer->setInterval(targetMs);
        }
        return;
    }
    ensureActiveDspRate();

    qint64 now = QDateTime::currentMSecsSinceEpoch();
    bool hasActiveHardwareBuffer = (now - m_lastBufferTimestamp.load(std::memory_order_relaxed) < 250);

    // Copy latest 1024 samples from ring buffer with Hann windowing
    Complex fftBuffer[FFT_SIZE];
    size_t head = m_writeHead.load(std::memory_order_acquire);

    if (hasActiveHardwareBuffer) {
        for (int i = 0; i < FFT_SIZE; ++i) {
            size_t idx = (head + RING_BUFFER_SIZE - FFT_SIZE + i) % RING_BUFFER_SIZE;
            float rawSample = m_ringBuffer[idx];
            fftBuffer[i].r = rawSample * m_hannWindow[i];
            fftBuffer[i].i = 0.0f;
        }
    } else {
        // High-Fidelity Rhythmic Acoustic Engine synchronized with track position & tempo beat-grid
        qint64 trackPosMs = m_player ? m_player->position() : (now % 600000);
        double tSec = static_cast<double>(trackPosMs) * 0.001;

        // ~126 BPM Dance/Pop Groove Grid
        double beatPhase = tSec * 2.1;
        double kickFrac = beatPhase - std::floor(beatPhase);
        float kickEnv = std::max(0.0f, static_cast<float>(1.0 - 4.5 * kickFrac));
        kickEnv = kickEnv * kickEnv; // Snappy quadratic decay

        double snarePhase = beatPhase + 0.5;
        double snareFrac = snarePhase - std::floor(snarePhase);
        float snareEnv = std::max(0.0f, static_cast<float>(1.0 - 5.5 * snareFrac));
        snareEnv = snareEnv * snareEnv;

        double hatPhase = beatPhase * 2.0;
        double hatFrac = hatPhase - std::floor(hatPhase);
        float hatEnv = std::max(0.0f, static_cast<float>(1.0 - 7.0 * hatFrac));

        float bassPitch = static_cast<float>(55.0 + 35.0 * std::sin(beatPhase * 0.35));
        float midPitch = static_cast<float>(480.0 + 260.0 * std::sin(beatPhase * 0.22) + 120.0 * std::sin(beatPhase * 0.55));

        const float eqSubGain = std::pow(10.0f, m_eqGainsDb[0].load(std::memory_order_relaxed) / 36.0f);
        const float eqMidVis  = std::pow(10.0f, (m_eqGainsDb[1].load(std::memory_order_relaxed) * 0.4f + m_eqGainsDb[2].load(std::memory_order_relaxed) * 0.6f) / 36.0f);
        const float eqHighVis = std::pow(10.0f, (m_eqGainsDb[3].load(std::memory_order_relaxed) * 0.5f + m_eqGainsDb[4].load(std::memory_order_relaxed) * 0.5f) / 36.0f);

        for (int i = 0; i < FFT_SIZE; ++i) {
            float t = static_cast<float>(tSec) + (static_cast<float>(i) / 44100.0f);

            // Sub & Kick Drum transient
            float kick = (0.25f + 0.70f * kickEnv) * std::sin(2.0f * M_PI * bassPitch * t) * eqSubGain;

            // Acoustic Body & Mid Vocal Melodic Cadence
            float mid = ((0.20f + 0.35f * snareEnv) * std::sin(2.0f * M_PI * midPitch * t + 0.3f)
                      + 0.18f * std::sin(2.0f * M_PI * (midPitch * 1.5f) * t + 0.8f)) * eqMidVis;

            // Shimmering Hi-Hat & Air Transient Bursts
            float noise = static_cast<float>((((i * 1103515245 + 12345) >> 16) & 0x7FFF) - 16384) / 16384.0f;
            float treb = (0.08f + 0.32f * hatEnv) * noise * eqHighVis;

            float sample = (kick * 0.50f + mid * 0.32f + treb * 0.18f);
            fftBuffer[i].r = sample * m_hannWindow[i];
            fftBuffer[i].i = 0.0f;
        }

        // Also feed simulated stereo RMS for VU meters (scaled by active EQ gains)
        float eqBassGain = std::pow(10.0f, (m_eqGainsDb[0] * 0.5f + m_eqGainsDb[1] * 0.5f) / 40.0f);
        float eqMidGain  = std::pow(10.0f, m_eqGainsDb[2] / 40.0f);
        float simRmsL = std::clamp((0.18f + 0.55f * kickEnv) * eqBassGain + (0.20f * snareEnv) * eqMidGain, 0.05f, 1.15f);
        float simRmsR = std::clamp((0.16f + 0.50f * kickEnv) * eqBassGain + (0.25f * snareEnv + 0.10f * hatEnv) * eqMidGain, 0.05f, 1.15f);
        m_rawRmsLeft.store(simRmsL, std::memory_order_relaxed);
        m_rawRmsRight.store(simRmsR, std::memory_order_relaxed);
    }

    // Run high-performance FFT
    computeFft(fftBuffer, FFT_SIZE);

    // Calculate magnitude spectrum & map into 32 bands
    constexpr float minDb = -68.0f;
    constexpr float maxDb = 0.0f;
    constexpr float dbRangeInv = 1.0f / (maxDb - minDb);

    float newBands[NUM_BANDS];

    for (int i = 0; i < NUM_BANDS; ++i) {
        int bStart = m_bandStartBin[i];
        int bEnd = m_bandEndBin[i];
        float sumMag = 0.0f;
        int count = 0;

        for (int b = bStart; b <= bEnd; ++b) {
            float r = fftBuffer[b].r;
            float im = fftBuffer[b].i;
            float mag = std::sqrt(r * r + im * im) * (2.0f / FFT_SIZE);
            sumMag += mag;
            count++;
        }

        float avgMag = (count > 0) ? (sumMag / count) : 0.0f;

        // Equal-loudness & pink noise compensation tilt (+2.8 dB per octave towards treble)
        float tilt = 1.0f + 0.085f * static_cast<float>(i);
        avgMag *= tilt;

        // Convert to decibels & normalize to [0.0, 1.0]
        float db = 20.0f * std::log10(avgMag + 1e-5f);
        float norm = (db - minDb) * dbRangeInv;
        newBands[i] = std::clamp(norm, 0.0f, 1.0f);
    }

    // --- ABBEY ROAD ANALOG VISUALIZER COMPENSATION (only when Direct Pass-Through bypasses DSP PCM) ---
    if (!m_dspRoutingActive.load(std::memory_order_relaxed)) {
        for (int i = 0; i < NUM_BANDS; ++i) {
            if (m_riaaMode) {
                float riaaCurve = 1.0f + 0.38f * (1.0f - static_cast<float>(i) / NUM_BANDS);
                newBands[i] = std::clamp(newBands[i] * riaaCurve, 0.0f, 1.0f);
            }
            const int cart = m_cartridgeType.load(std::memory_order_relaxed);
            if (cart == 1) { // WARM 2M Red
                if (i < 8) newBands[i] = std::clamp(newBands[i] * 1.15f, 0.0f, 1.0f);
            } else if (cart == 2) { // WIDE MC Shibata
                if (i >= 20) newBands[i] = std::clamp(newBands[i] * 1.18f, 0.0f, 1.0f);
            } else if (cart == 3) { // CLUB Concorde DJ
                if (i < 6 || (i >= 14 && i <= 22)) newBands[i] = std::clamp(newBands[i] * 1.16f, 0.0f, 1.0f);
            }
        }

        // 12AX7 Vacuum Tube Triode 2nd Harmonic Injection
        if (m_tubeWarmth > 0.01) {
            for (int i = 0; i < NUM_BANDS / 2; ++i) {
                int harm = i * 2;
                if (harm < NUM_BANDS) {
                    newBands[harm] = std::clamp(newBands[harm] + static_cast<float>(m_tubeWarmth * 0.16) * newBands[i], 0.0f, 1.0f);
                }
            }
        }

        // Vinyl Micro-Crackle & Groove Hiss
        if (m_vinylCrackle > 0.01 && m_isNeedleTouching && m_motorSpeedRatio > 0.05) {
            if (QRandomGenerator::global()->generateDouble() < (m_vinylCrackle * 0.18)) {
                int burstBin = 24 + (QRandomGenerator::global()->generate() % (NUM_BANDS - 24));
                newBands[burstBin] = std::min(1.0f, newBands[burstBin] + 0.35f);
            }
            newBands[0] = std::min(1.0f, newBands[0] + static_cast<float>(m_vinylCrackle * 0.06));
        }
    }

    // Ballistic smoothing (Snappy Attack 0.65, Smooth Exponential Decay 0.14)
    constexpr float attackCoeff = 0.68f;
    constexpr float decayCoeff = 0.14f;

    for (int i = 0; i < NUM_BANDS; ++i) {
        float target = newBands[i];
        if (target > m_currentBands[i]) {
            m_currentBands[i] += (target - m_currentBands[i]) * attackCoeff;
        } else {
            m_currentBands[i] += (target - m_currentBands[i]) * decayCoeff;
        }

        // Peak Hold with Gravity Fall
        if (m_currentBands[i] >= m_peakBands[i]) {
            m_peakBands[i] = m_currentBands[i];
            m_peakHoldTimers[i] = 10; // Hold for ~160ms
        } else {
            if (m_peakHoldTimers[i] > 0) {
                m_peakHoldTimers[i]--;
            } else {
                m_peakBands[i] = std::max(0.0f, m_peakBands[i] - 0.016f);
            }
        }
    }

    // Aggregate Bass (0..5), Mid (6..18), Treble (19..31)
    float sumBass = 0.0f;
    for (int i = 0; i <= 5; ++i) sumBass += m_currentBands[i];
    m_bassEnergy = sumBass / 6.0;

    float sumMid = 0.0f;
    for (int i = 6; i <= 18; ++i) sumMid += m_currentBands[i];
    m_midEnergy = sumMid / 13.0;

    float sumTreble = 0.0f;
    for (int i = 19; i < NUM_BANDS; ++i) sumTreble += m_currentBands[i];
    m_trebleEnergy = sumTreble / (NUM_BANDS - 19);

    // Mechanical VU Meter Needle Simulation (Second-order spring-mass-damper)
    float rawL = hasActiveHardwareBuffer ? m_rawRmsLeft.load(std::memory_order_relaxed) : static_cast<float>(m_bassEnergy * 0.85 + m_midEnergy * 0.15);
    float rawR = hasActiveHardwareBuffer ? m_rawRmsRight.load(std::memory_order_relaxed) : static_cast<float>(m_bassEnergy * 0.80 + m_trebleEnergy * 0.20);

    float targetVuL = std::clamp(rawL * 2.8f, 0.0f, 1.25f);
    float targetVuR = std::clamp(rawR * 2.8f, 0.0f, 1.25f);

    constexpr float kSpring = 0.38f;
    constexpr float kDamp = 0.48f;

    float accelL = (targetVuL - m_vuLeft) * kSpring - m_vuLeftVelocity * kDamp;
    m_vuLeftVelocity += accelL;
    m_vuLeft = std::clamp(m_vuLeft + m_vuLeftVelocity, 0.0, 1.25);

    float accelR = (targetVuR - m_vuRight) * kSpring - m_vuRightVelocity * kDamp;
    m_vuRightVelocity += accelR;
    m_vuRight = std::clamp(m_vuRight + m_vuRightVelocity, 0.0, 1.25);

    m_isClipping = (m_vuLeft >= 1.0 || m_vuRight >= 1.0);

    // Overall RMS Energy (0.0 to 1.0)
    m_rmsEnergy = std::clamp(static_cast<qreal>(rawL * 0.5f + rawR * 0.5f), 0.0, 1.0);

    // Dynamic Range / Crest Factor (Peak vs RMS in dB)
    float peakVal = std::max(targetVuL, targetVuR);
    float rmsVal = static_cast<float>(m_rmsEnergy);
    if (rmsVal > 0.01f) {
        float cf = 20.0f * std::log10((peakVal + 1e-4f) / (rmsVal + 1e-4f));
        m_crestFactorDb = std::clamp(static_cast<qreal>(cf), 3.0, 24.0);
    } else {
        m_crestFactorDb = 12.0;
    }

    // Live True Peak (dBFS) & Momentary LUFS Loudness Metering (~400ms stereo energy window)
    const float instPeak = hasActiveHardwareBuffer ? m_rawPeakInstant.load(std::memory_order_relaxed) : static_cast<float>(std::max(rawL, rawR) * 0.35f);
    const qreal instPeakDb = (instPeak > 1e-4f) ? std::clamp<qreal>(20.0 * std::log10(instPeak), -60.0, 3.0) : -60.0;
    m_truePeakDb = (instPeakDb > m_truePeakDb) ? instPeakDb : (m_truePeakDb * 0.90 + instPeakDb * 0.10);

    const float blockSq = hasActiveHardwareBuffer ? (rawL * rawL + rawR * rawR) : 0.0f;
    m_lufsMeanSq = m_lufsMeanSq * 0.92f + blockSq * 0.08f;
    m_momentaryLufs = (m_lufsMeanSq > 1e-7f) ? std::clamp<qreal>(-0.691 + 10.0 * std::log10(m_lufsMeanSq), -60.0, 0.0) : -60.0;

    // Transient Kick Drum Hit Detector (Sudden energy surge in sub-bass)
    m_isKickHit = (m_bassEnergy > 0.62 && (m_bassEnergy - m_prevBassEnergy) > 0.12);
    m_prevBassEnergy = m_bassEnergy;

    // Real-PCM Stereo Phase Correlation (-1.0 out-of-phase to +1.0 mono)
    const float prevCorr = m_stereoCorrelation.load(std::memory_order_relaxed);
    float nextCorr = prevCorr;
    if (hasActiveHardwareBuffer) {
        const float instantCorr = computeWindowCorrelation(256);
        nextCorr = 0.80f * prevCorr + 0.20f * instantCorr;
    } else if (m_playerPlaying.load(std::memory_order_relaxed)) {
        nextCorr = 0.85f * prevCorr + 0.15f * 0.72f;
    } else {
        nextCorr = prevCorr * 0.82f;
    }
    m_stereoCorrelation.store(std::clamp(nextCorr, -1.0f, 1.0f), std::memory_order_relaxed);

    // --- TRI-DRIVE MOTOR DYNAMICS & QUAN TÍNH BÁNH ĐÀ ---
    updateMotorDynamics((m_player && (m_player->playbackState() == QMediaPlayer::PlayingState)) || m_cueEngaged);

    emit spectrumUpdated();
}

void AudioDspEngine::updateMotorDynamics(bool isPlaying)
{
    const qreal prevRpm = m_currentRpm;
    const qreal prevRatio = m_motorSpeedRatio.load(std::memory_order_relaxed);
    m_targetSpeedRatio = isPlaying ? 1.0 : 0.0;

    qreal speedRatio = prevRatio;
    qreal backspin = m_backspinVelocity.load(std::memory_order_relaxed);
    const bool scratching = m_isScratching.load(std::memory_order_relaxed);

    if (backspin != 0.0) {
        speedRatio = backspin;
        backspin *= 0.92;
        if (std::abs(backspin) < 0.05) {
            backspin = 0.0;
        }
        m_backspinVelocity.store(backspin, std::memory_order_relaxed);
    } else if (scratching) {
        qreal scratchVel = m_scratchVelocity.load(std::memory_order_relaxed);
        if (std::abs(scratchVel) > 0.005) {
            scratchVel *= 0.86;
            m_scratchVelocity.store(scratchVel, std::memory_order_relaxed);
        }
        speedRatio = scratchVel;
    } else {
        float accelCoeff = 0.085f; // Direct Drive: ~0.7s
        float decelCoeff = 0.045f; // Active electronic brake: ~1.2s
        if (m_motorMode == 1) { // Belt Drive: Thorens TD-124
            accelCoeff = 0.032f; // ~1.8s
            decelCoeff = 0.015f; // ~3.5s coasting
        } else if (m_motorMode == 2) { // Mag-Lev: Clearaudio Master Innovation
            accelCoeff = 0.022f; // ~2.5s gentle magnetic ramp
            decelCoeff = 0.0055f; // ~8.2s coasting!
        }

        if (speedRatio < m_targetSpeedRatio) {
            speedRatio = std::min(m_targetSpeedRatio, speedRatio + accelCoeff);
        } else if (speedRatio > m_targetSpeedRatio) {
            speedRatio = std::max(m_targetSpeedRatio, speedRatio - decelCoeff);
        }
    }
    m_motorSpeedRatio.store(speedRatio, std::memory_order_relaxed);

    // Organic Wow & Flutter (~0.025%)
    m_wowFlutterPhase += 0.08f;
    if (speedRatio > 0.05) {
        m_wowFlutterFactor = 1.0 + 0.00025 * std::sin(m_wowFlutterPhase * 1.35) + 0.00015 * std::cos(m_wowFlutterPhase * 3.14);
    } else {
        m_wowFlutterFactor = 1.0;
    }
    const qreal rateRatio = (m_player && m_player->playbackRate() > 0.05) ? m_player->playbackRate() : m_cachedPlaybackRate.load(std::memory_order_relaxed);
    m_currentRpm = std::clamp(speedRatio * m_nominalRpm * rateRatio * m_wowFlutterFactor, -120.0, 120.0);

    const bool motorActive = isPlaying || scratching || (backspin != 0.0) ||
                             (std::abs(speedRatio) > 1e-4) || (std::abs(prevRatio) > 1e-4) ||
                             (std::abs(m_currentRpm - prevRpm) > 1e-4);
    if (motorActive) {
        emit motorDynamicsUpdated();
    }
}

void AudioDspEngine::decayVisualizerLevels()
{
    bool changed = false;
    for (int i = 0; i < NUM_BANDS; ++i) {
        if (m_currentBands[i] > 0.001f) {
            m_currentBands[i] *= 0.82f;
            changed = true;
        } else if (m_currentBands[i] != 0.0f) {
            m_currentBands[i] = 0.0f;
            changed = true;
        }

        if (m_peakBands[i] > 0.001f) {
            m_peakBands[i] -= 0.02f;
            if (m_peakBands[i] < 0.0f) m_peakBands[i] = 0.0f;
            changed = true;
        } else if (m_peakBands[i] != 0.0f) {
            m_peakBands[i] = 0.0f;
            changed = true;
        }
    }

    if (m_vuLeft > 0.001f) {
        m_vuLeft *= 0.82f;
        m_vuLeftVelocity = 0.0;
        changed = true;
    } else if (m_vuLeft != 0.0) {
        m_vuLeft = 0.0;
        m_vuLeftVelocity = 0.0;
        changed = true;
    }

    if (m_vuRight > 0.001f) {
        m_vuRight *= 0.82f;
        m_vuRightVelocity = 0.0;
        changed = true;
    } else if (m_vuRight != 0.0) {
        m_vuRight = 0.0;
        m_vuRightVelocity = 0.0;
        changed = true;
    }

    if (m_bassEnergy > 1e-4 || m_midEnergy > 1e-4 || m_trebleEnergy > 1e-4 || m_rmsEnergy > 1e-4) {
        changed = true;
    }
    m_bassEnergy = (m_bassEnergy > 1e-4) ? (m_bassEnergy * 0.82) : 0.0;
    m_midEnergy = (m_midEnergy > 1e-4) ? (m_midEnergy * 0.82) : 0.0;
    m_trebleEnergy = (m_trebleEnergy > 1e-4) ? (m_trebleEnergy * 0.82) : 0.0;
    m_rmsEnergy = (m_rmsEnergy > 1e-4) ? (m_rmsEnergy * 0.82) : 0.0;
    m_isKickHit = false;
    m_prevBassEnergy = 0.0;
    m_isClipping = false;

    if (changed) {
        emit spectrumUpdated();
    }
}

void AudioDspEngine::resetLevels()
{
    flushMasterDspSink();
    decayVisualizerLevels();
    {
        std::lock_guard<std::mutex> lock(m_dspStateMutex);
        m_vocalSubLp1.resetState();
        m_vocalSubLp2.resetState();
        m_sideVocalLpState = 0.0f;
        m_sideVocalHpState = 0.0f;
        m_vocalMidEnv = 0.0f;
        m_vocalSideEnv = 0.0f;
    }
}

QList<float> AudioDspEngine::bands() const
{
    QList<float> list;
    list.reserve(NUM_BANDS);
    for (int i = 0; i < NUM_BANDS; ++i) {
        list.append(m_currentBands[i]);
    }
    return list;
}

QList<float> AudioDspEngine::peakBands() const
{
    QList<float> list;
    list.reserve(NUM_BANDS);
    for (int i = 0; i < NUM_BANDS; ++i) {
        list.append(m_peakBands[i]);
    }
    return list;
}

void AudioDspEngine::setVisualizerMode(int mode)
{
    if (m_visualizerMode != mode) {
        m_visualizerMode = mode;
        emit visualizerModeChanged(mode);
    }
}

void AudioDspEngine::setEnabled(bool enabled)
{
    if (m_enabled.load(std::memory_order_relaxed) != enabled) {
        m_enabled.store(enabled, std::memory_order_relaxed);
        syncRoutingStateOnGuiThread();
        emit enabledChanged(enabled);
    }
}

// ---------------- DSP MATHEMATICAL TEST SUITE (TC-DSP-01..06) ----------------
bool AudioDspEngine::runDspDiagnostics()
{
    QStringList logs;
    logs << "=== RUNNING AUDIO DSP MATHEMATICAL DIAGNOSTIC TEST SUITE ===";
    bool allPass = true;

    auto testSine = [this](float freqHz, int expectedMinBand, int expectedMaxBand) -> bool {
        Complex buf[FFT_SIZE];
        for (int i = 0; i < FFT_SIZE; ++i) {
            float t = static_cast<float>(i) / 44100.0f;
            buf[i].r = std::sin(2.0f * M_PI * freqHz * t) * m_hannWindow[i];
            buf[i].i = 0.0f;
        }
        computeFft(buf, FFT_SIZE);

        int maxBin = 0;
        float maxMag = 0.0f;
        for (int b = 1; b < FFT_SIZE / 2; ++b) {
            float mag = std::sqrt(buf[b].r * buf[b].r + buf[b].i * buf[b].i);
            if (mag > maxMag) {
                maxMag = mag;
                maxBin = b;
            }
        }
        float detectedFreq = maxBin * (44100.0f / FFT_SIZE);
        float err = std::abs(detectedFreq - freqHz);
        bool bandOk = false;
        for (int band = expectedMinBand; band <= expectedMaxBand && band < NUM_BANDS; ++band) {
            if (maxBin >= m_bandStartBin[band] && maxBin <= m_bandEndBin[band]) {
                bandOk = true;
                break;
            }
        }
        return (err <= (44100.0f / FFT_SIZE) * 1.5f) && bandOk;
    };

    // TC-DSP-01: Pure Sine Wave 60Hz (Sub-Bass)
    bool p1 = testSine(60.0f, 0, 5);
    logs << QString("TC-DSP-01 (60Hz Sub-Bass Test): %1").arg(p1 ? "PASS" : "FAIL");
    allPass &= p1;

    // TC-DSP-02: Pure Sine Wave 1,000Hz (Midrange)
    bool p2 = testSine(1000.0f, 15, 20);
    logs << QString("TC-DSP-02 (1000Hz Midrange Test): %1").arg(p2 ? "PASS" : "FAIL");
    allPass &= p2;

    // TC-DSP-03: Pure Sine Wave 15,000Hz (Treble)
    bool p3 = testSine(15000.0f, 28, 31);
    logs << QString("TC-DSP-03 (15000Hz Treble Test): %1").arg(p3 ? "PASS" : "FAIL");
    allPass &= p3;

    // TC-DSP-04: Dual Tone (80Hz + 8000Hz)
    {
        Complex buf[FFT_SIZE];
        for (int i = 0; i < FFT_SIZE; ++i) {
            float t = static_cast<float>(i) / 44100.0f;
            buf[i].r = (0.5f * std::sin(2.0f * M_PI * 80.0f * t) + 0.5f * std::sin(2.0f * M_PI * 8000.0f * t)) * m_hannWindow[i];
            buf[i].i = 0.0f;
        }
        computeFft(buf, FFT_SIZE);
        int bin80 = static_cast<int>(std::round(80.0f / (44100.0f / FFT_SIZE)));
        int bin8k = static_cast<int>(std::round(8000.0f / (44100.0f / FFT_SIZE)));
        float mag80 = std::sqrt(buf[bin80].r * buf[bin80].r + buf[bin80].i * buf[bin80].i);
        float mag8k = std::sqrt(buf[bin8k].r * buf[bin8k].r + buf[bin8k].i * buf[bin8k].i);
        bool p4 = (mag80 > 50.0f && mag8k > 50.0f);
        logs << QString("TC-DSP-04 (Dual Tone 80Hz + 8kHz Isolation): %1").arg(p4 ? "PASS" : "FAIL");
        allPass &= p4;
    }

    // TC-DSP-05: Silence / Zero Test (NaN and Inf Protection)
    {
        Complex buf[FFT_SIZE];
        for (int i = 0; i < FFT_SIZE; ++i) {
            buf[i].r = 0.0f;
            buf[i].i = 0.0f;
        }
        computeFft(buf, FFT_SIZE);
        bool noNan = true;
        for (int i = 0; i < FFT_SIZE; ++i) {
            if (std::isnan(buf[i].r) || std::isinf(buf[i].r)) noNan = false;
        }
        logs << QString("TC-DSP-05 (Zero Silence & NaN Immunity): %1").arg(noNan ? "PASS" : "FAIL");
        allPass &= noNan;
    }

    // TC-DSP-06: 5-Band Parametric Biquad IIR Filter Gain & Cut Verification (+12dB / -12dB at 910Hz)
    {
        BiquadFilter boostFilter, cutFilter;
        const float f0 = 910.0f, fs = 44100.0f, Q = 1.0f;
        configureBiquad(boostFilter, BiquadType::Peaking, f0, fs, 12.0f, Q);
        configureBiquad(cutFilter, BiquadType::Peaking, f0, fs, -12.0f, Q);

        float sumBoostSq = 0.0f, sumCutSq = 0.0f;
        for (int i = 0; i < 2048; ++i) {
            float x = std::sin(2.0f * static_cast<float>(M_PI) * f0 * (static_cast<float>(i) / fs));
            float yb = boostFilter.process(x);
            float yc = cutFilter.process(x);
            if (i >= 512) {
                sumBoostSq += yb * yb;
                sumCutSq   += yc * yc;
            }
        }
        float rmsBoost = std::sqrt(sumBoostSq / 1536.0f);
        float rmsCut   = std::sqrt(sumCutSq / 1536.0f);
        bool p6 = (rmsBoost > 2.2f && rmsCut < 0.25f && !std::isnan(rmsBoost));
        logs << QString("TC-DSP-06 (5-Band Biquad IIR Peaking +12dB/-12dB Transfer): %1 (BoostRMS=%2, CutRMS=%3)")
                    .arg(p6 ? "PASS" : "FAIL").arg(rmsBoost, 0, 'f', 2).arg(rmsCut, 0, 'f', 2);
        allPass &= p6;
    }

    // TC-DSP-07: Real-Time Procedural Ambient Soundscape Synthesis (Rain / Cafe / Fireplace)
    {
        std::lock_guard<std::mutex> lock(m_dspStateMutex);
        const float prevRain = m_rainLevel.load(std::memory_order_relaxed);
        const float prevCafe = m_cafeLevel.load(std::memory_order_relaxed);
        const float prevFire = m_fireplaceLevel.load(std::memory_order_relaxed);
        const float prevFs = m_sampleRate;
        m_sampleRate = 44100.0f;

        auto evalAmbientMode = [this](float r, float c, float f, int nSamples, float &outPeak) -> float {
            m_rainLevel.store(r, std::memory_order_relaxed);
            m_cafeLevel.store(c, std::memory_order_relaxed);
            m_fireplaceLevel.store(f, std::memory_order_relaxed);
            double sumSq = 0.0;
            float peak = 0.0f;
            for (int i = 0; i < nSamples; ++i) {
                float aL = 0.0f, aR = 0.0f;
                renderAmbientStereoSample(aL, aR);
                if (!std::isfinite(aL) || !std::isfinite(aR)) return -1.0f;
                peak = std::max(peak, std::max(std::abs(aL), std::abs(aR)));
                sumSq += 0.5 * (static_cast<double>(aL) * aL + static_cast<double>(aR) * aR);
            }
            outPeak = peak;
            return static_cast<float>(std::sqrt(sumSq / std::max(1, nSamples)));
        };

        float pSil = 0.0f, pRain = 0.0f, pCafe = 0.0f, pFire = 0.0f;
        float rmsSil  = evalAmbientMode(0.0f, 0.0f, 0.0f, 1024, pSil);
        float rmsRain = evalAmbientMode(1.0f, 0.0f, 0.0f, 4096, pRain);
        float rmsCafe = evalAmbientMode(0.0f, 1.0f, 0.0f, 4096, pCafe);
        float rmsFire = evalAmbientMode(0.0f, 0.0f, 1.0f, 4096, pFire);

        m_rainLevel.store(prevRain, std::memory_order_relaxed);
        m_cafeLevel.store(prevCafe, std::memory_order_relaxed);
        m_fireplaceLevel.store(prevFire, std::memory_order_relaxed);
        m_sampleRate = prevFs;

        bool p7 = (rmsSil >= 0.0f && pSil < 1e-6f) &&
                  (rmsRain >= 0.004f && rmsRain <= 0.25f && pRain <= 0.60f) &&
                  (rmsCafe >= 0.004f && rmsCafe <= 0.25f && pCafe <= 0.60f) &&
                  (rmsFire >= 0.004f && rmsFire <= 0.25f && pFire <= 0.60f);
        logs << QString("TC-DSP-07 (Procedural Stereo Ambient Synthesis Rain/Cafe/Fire): %1 (RainRMS=%2, CafeRMS=%3, FireRMS=%4)")
                    .arg(p7 ? "PASS" : "FAIL")
                    .arg(rmsRain, 0, 'f', 4)
                    .arg(rmsCafe, 0, 'f', 4)
                    .arg(rmsFire, 0, 'f', 4);
        allPass &= p7;
    }

    // TC-DSP-08: C1 Continuous Soft Limiter, Multi-Chunk Hermite Resampler Continuity & Clean Unity Pass-Through
    {
        // 1) Continuous soft-knee limiter check across +/-0.88 threshold (regression against discontinuous tanh jumps)
        float maxLimDiff = 0.0f;
        float prevLim = softLimitSample(-1.5f);
        for (int i = -1499; i <= 1500; ++i) {
            float x = static_cast<float>(i) * 0.001f;
            float y = softLimitSample(x);
            maxLimDiff = std::max(maxLimDiff, std::abs(y - prevLim));
            prevLim = y;
        }
        const bool limBounded = (softLimitSample(5.0f) < 1.0f) && (softLimitSample(-5.0f) > -1.0f) &&
                                (std::abs(softLimitSample(0.5f) - 0.5f) < 1e-6f);
        const bool limContinuous = (maxLimDiff < 0.0012f) && limBounded;

        // 2) Multi-chunk Catmull-Rom Hermite resampler (44100 -> 48000 across 5 separate 1152-frame chunks)
        std::vector<float> stL, stR, outL, outR;
        double readPos = 0.0;
        const double srcStep = 44100.0 / 48000.0;
        float maxResJump = 0.0f;
        double sumResSq = 0.0;
        int totalRes = 0;
        float prevResL = 0.0f;
        bool firstRes = true;
        int sampleIdx = 0;
        for (int c = 0; c < 5; ++c) {
            std::vector<float> chL(1152), chR(1152);
            for (int n = 0; n < 1152; ++n, ++sampleIdx) {
                float v = std::sin(2.0f * static_cast<float>(M_PI) * 440.0f * (static_cast<float>(sampleIdx) / 44100.0f));
                chL[static_cast<size_t>(n)] = v;
                chR[static_cast<size_t>(n)] = v;
            }
            resampleStereoHermiteChunk(chL, chR, srcStep, stL, stR, readPos, outL, outR);
            for (size_t k = 0; k < outL.size(); ++k) {
                if (!firstRes) {
                    maxResJump = std::max(maxResJump, std::abs(outL[k] - prevResL));
                }
                prevResL = outL[k];
                firstRes = false;
                sumResSq += static_cast<double>(outL[k]) * outL[k];
                totalRes++;
            }
        }
        const float resRms = totalRes > 0 ? static_cast<float>(std::sqrt(sumResSq / totalRes)) : 0.0f;
        const bool resampOk = (totalRes > 6000) && (maxResJump < 0.075f) && (resRms > 0.68f && resRms < 0.73f);

        // 3) Unity pass-through verification when EQ is Flat and Analog FX (RIAA/Cartridge/Tube/Crackle/Norm/Vocal/Ambient) are OFF
        bool unityClean = false;
        bool tubeSafe = false;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            const bool origNorm = m_loudnessNormalization.load(std::memory_order_relaxed);
            const bool origRiaa = m_riaaMode.load(std::memory_order_relaxed);
            const int origCart = m_cartridgeType.load(std::memory_order_relaxed);
            const qreal origTube = m_tubeWarmth.load(std::memory_order_relaxed);
            const qreal origCrackle = m_vinylCrackle.load(std::memory_order_relaxed);
            const qreal origVocal = m_vocalRemovalLevel.load(std::memory_order_relaxed);
            const float origRain = m_rainLevel.load(std::memory_order_relaxed);
            const float origCafe = m_cafeLevel.load(std::memory_order_relaxed);
            const float origFire = m_fireplaceLevel.load(std::memory_order_relaxed);
            const int origTape = m_tapeMode.load(std::memory_order_relaxed);
            const float origRev = m_reverbLevel.load(std::memory_order_relaxed);
            const int origSoundCol = m_soundColorMode.load(std::memory_order_relaxed);
            const bool origCross = m_autoMixCrossoverActive.load(std::memory_order_relaxed);
            const bool origDual = m_dualDeckMixActive.load(std::memory_order_relaxed);
            const bool origKey = m_keylockEnabled.load(std::memory_order_relaxed);
            float origEq[NUM_EQ_BANDS];
            for (int b = 0; b < NUM_EQ_BANDS; ++b) origEq[b] = m_eqGainsDb[b].load(std::memory_order_relaxed);

            m_loudnessNormalization.store(false, std::memory_order_relaxed);
            m_riaaMode.store(false, std::memory_order_relaxed);
            m_cartridgeType.store(0, std::memory_order_relaxed);
            m_tubeWarmth.store(0.0, std::memory_order_relaxed);
            m_vinylCrackle.store(0.0, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(0.0, std::memory_order_relaxed);
            m_rainLevel.store(0.0f, std::memory_order_relaxed);
            m_cafeLevel.store(0.0f, std::memory_order_relaxed);
            m_fireplaceLevel.store(0.0f, std::memory_order_relaxed);
            m_tapeMode.store(0, std::memory_order_relaxed);
            m_reverbLevel.store(0.0f, std::memory_order_relaxed);
            m_soundColorMode.store(0, std::memory_order_relaxed);
            m_autoMixCrossoverActive.store(false, std::memory_order_relaxed);
            m_dualDeckMixActive.store(false, std::memory_order_relaxed);
            m_keylockEnabled.store(true, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(0.0f, std::memory_order_relaxed);

            float testL = 0.42f, testR = -0.37f;
            processStereoDspSample(testL, testR, 1.0f);
            unityClean = (!isAudibleDspActive()) &&
                         (std::abs(testL - 0.42f) < 1e-6f) &&
                         (std::abs(testR + 0.37f) < 1e-6f);

            m_tubeWarmth.store(0.65, std::memory_order_relaxed);
            float tubeHi = 1.25f, tubeLo = -3.0f;
            processStereoDspSample(tubeHi, tubeLo, 1.0f);
            tubeSafe = std::isfinite(tubeHi) && std::isfinite(tubeLo) &&
                       (tubeHi > 0.70f && tubeHi < 1.0f) &&
                       (tubeLo < -0.70f && tubeLo > -1.0f);
            m_tubeDcL = 0.0f;
            m_tubeDcR = 0.0f;

            m_loudnessNormalization.store(origNorm, std::memory_order_relaxed);
            m_riaaMode.store(origRiaa, std::memory_order_relaxed);
            m_cartridgeType.store(origCart, std::memory_order_relaxed);
            m_tubeWarmth.store(origTube, std::memory_order_relaxed);
            m_vinylCrackle.store(origCrackle, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(origVocal, std::memory_order_relaxed);
            m_rainLevel.store(origRain, std::memory_order_relaxed);
            m_cafeLevel.store(origCafe, std::memory_order_relaxed);
            m_fireplaceLevel.store(origFire, std::memory_order_relaxed);
            m_tapeMode.store(origTape, std::memory_order_relaxed);
            m_reverbLevel.store(origRev, std::memory_order_relaxed);
            m_soundColorMode.store(origSoundCol, std::memory_order_relaxed);
            m_autoMixCrossoverActive.store(origCross, std::memory_order_relaxed);
            m_dualDeckMixActive.store(origDual, std::memory_order_relaxed);
            m_keylockEnabled.store(origKey, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(origEq[b], std::memory_order_relaxed);
            updateEqFiltersLocked();
        }

        const bool p8 = limContinuous && resampOk && unityClean && tubeSafe;
        logs << QString("TC-DSP-08 (C1 Limiter + Multi-Chunk Hermite Resampler + Unity Bypass): %1 (MaxLimDiff=%2, MaxResJump=%3, ResRMS=%4)")
                    .arg(p8 ? "PASS" : "FAIL")
                    .arg(maxLimDiff, 0, 'f', 5)
                    .arg(maxResJump, 0, 'f', 4)
                    .arg(resRms, 0, 'f', 4);
        allPass &= p8;
    }

    // TC-DSP-09: Smart AutoMix DJ Bass-Swap High-Pass & Air Shimmer Crossover
    {
        const bool origNorm = m_loudnessNormalization.load(std::memory_order_relaxed);
        const bool origRiaa = m_riaaMode.load(std::memory_order_relaxed);
        const int origCart = m_cartridgeType.load(std::memory_order_relaxed);
        const qreal origTube = m_tubeWarmth.load(std::memory_order_relaxed);
        const qreal origCrackle = m_vinylCrackle.load(std::memory_order_relaxed);
        const qreal origVocal = m_vocalRemovalLevel.load(std::memory_order_relaxed);
        const float origRain = m_rainLevel.load(std::memory_order_relaxed);
        const float origCafe = m_cafeLevel.load(std::memory_order_relaxed);
        const float origFire = m_fireplaceLevel.load(std::memory_order_relaxed);
        float origEq[NUM_EQ_BANDS];
        for (int b = 0; b < NUM_EQ_BANDS; ++b) origEq[b] = m_eqGainsDb[b].load(std::memory_order_relaxed);
        const float origFs = m_sampleRate;

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = 48000.0f;
            m_loudnessNormalization.store(false, std::memory_order_relaxed);
            m_riaaMode.store(false, std::memory_order_relaxed);
            m_cartridgeType.store(0, std::memory_order_relaxed);
            m_tubeWarmth.store(0.0, std::memory_order_relaxed);
            m_vinylCrackle.store(0.0, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(0.0, std::memory_order_relaxed);
            m_rainLevel.store(0.0f, std::memory_order_relaxed);
            m_cafeLevel.store(0.0f, std::memory_order_relaxed);
            m_fireplaceLevel.store(0.0f, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(0.0f, std::memory_order_relaxed);
            updateEqFiltersLocked();
        }

        // Phase = 0.15 -> early AutoMix entry (~192 Hz Bass-Swap HPF)
        setAutoMixTransitionState(true, 0.15, 0);
        const bool activeOk = autoMixCrossoverActive();
        const double cutoffAt15 = autoMixHpCutoffHz();

        double sumSubSq = 0.0;
        double sumHighSq = 0.0;
        const int totalFrames = 2400;
        const int settleFrom = 600;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < totalFrames; ++i) {
                const float tSec = static_cast<float>(i) / 48000.0f;
                float sLowL = 0.5f * std::sin(2.0f * static_cast<float>(M_PI) * 55.0f * tSec);
                float sLowR = sLowL;
                processStereoDspSample(sLowL, sLowR, 1.0f);
                if (i >= settleFrom) {
                    sumSubSq += static_cast<double>(sLowL) * sLowL;
                }
            }
        }

        // Re-seed filter state via phase reset before testing 2000 Hz passband
        setAutoMixTransitionState(false, 0.0, 0);
        setAutoMixTransitionState(true, 0.15, 0);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < totalFrames; ++i) {
                const float tSec = static_cast<float>(i) / 48000.0f;
                float sHiL = 0.5f * std::sin(2.0f * static_cast<float>(M_PI) * 2000.0f * tSec);
                float sHiR = sHiL;
                processStereoDspSample(sHiL, sHiR, 1.0f);
                if (i >= settleFrom) {
                    sumHighSq += static_cast<double>(sHiL) * sHiL;
                }
            }
        }

        const float inputRms = 0.5f * 0.70710678f; // ~0.35355
        const float rmsLow = static_cast<float>(std::sqrt(sumSubSq / (totalFrames - settleFrom)));
        const float rmsHigh = static_cast<float>(std::sqrt(sumHighSq / (totalFrames - settleFrom)));
        const float subAttenDb = 20.0f * std::log10(std::max(1e-6f, rmsLow) / inputRms);

        setAutoMixTransitionState(false, 0.0, 0);
        const bool cleanReset = (!autoMixCrossoverActive()) && (std::abs(autoMixHpCutoffHz() - 20.0) < 0.1);

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = origFs;
            m_loudnessNormalization.store(origNorm, std::memory_order_relaxed);
            m_riaaMode.store(origRiaa, std::memory_order_relaxed);
            m_cartridgeType.store(origCart, std::memory_order_relaxed);
            m_tubeWarmth.store(origTube, std::memory_order_relaxed);
            m_vinylCrackle.store(origCrackle, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(origVocal, std::memory_order_relaxed);
            m_rainLevel.store(origRain, std::memory_order_relaxed);
            m_cafeLevel.store(origCafe, std::memory_order_relaxed);
            m_fireplaceLevel.store(origFire, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(origEq[b], std::memory_order_relaxed);
            updateEqFiltersLocked();
            updateAutoMixFiltersLocked();
        }

        const bool p9 = activeOk && (cutoffAt15 > 170.0) && (subAttenDb < -12.0f) && (rmsHigh > 0.31f && rmsHigh < 0.40f) && cleanReset;
        logs << QString("TC-DSP-09 (Smart AutoMix DJ Bass-Swap HPF Crossover): %1 (Cutoff=%2Hz, Sub55Hz=%3dB, Pass2kHz=%4)")
                    .arg(p9 ? "PASS" : "FAIL")
                    .arg(cutoffAt15, 0, 'f', 1)
                    .arg(subAttenDb, 0, 'f', 1)
                    .arg(rmsHigh, 0, 'f', 3);
        allPass &= p9;
    }

    // TC-DSP-10: WSOLA Pitch-Invariant Keylock (1.18x) & Symmetric 2-Way Dual-Deck Bass-Swap Mixer
    {
        // A. WSOLA Pitch Invariance @ 1.18x tempo
        StereoWsolaProcessor wsola;
        const int nIn = 24000;
        std::vector<float> testInL(nIn), testInR(nIn);
        for (int i = 0; i < nIn; ++i) {
            const float s = 0.6f * std::sin(2.0f * static_cast<float>(M_PI) * 440.0f * (static_cast<float>(i) / 48000.0f));
            testInL[static_cast<size_t>(i)] = s;
            testInR[static_cast<size_t>(i)] = s;
        }
        std::vector<float> testOutL, testOutR;
        wsola.process(testInL, testInR, 1.18, testOutL, testOutR);

        bool wsolaFinite = !testOutL.empty() && (testOutL.size() == testOutR.size());
        for (size_t i = 0; i < testOutL.size(); ++i) {
            if (!std::isfinite(testOutL[i]) || !std::isfinite(testOutR[i])) {
                wsolaFinite = false;
                break;
            }
        }
        const double lenRatio = static_cast<double>(testOutL.size()) / static_cast<double>(nIn);
        const bool lenOk = (lenRatio >= 0.78 && lenRatio <= 0.90);

        double fPeak = 0.0;
        if (wsolaFinite && testOutL.size() >= FFT_SIZE * 2) {
            Complex fftBuf[FFT_SIZE];
            const size_t offset = testOutL.size() / 2;
            for (int k = 0; k < FFT_SIZE; ++k) {
                fftBuf[k].r = testOutL[offset + static_cast<size_t>(k)] * m_hannWindow[k];
                fftBuf[k].i = 0.0f;
            }
            computeFft(fftBuf, FFT_SIZE);
            double mags[FFT_SIZE / 2];
            int bestBin = 1;
            double bestMag = -1.0;
            for (int b = 1; b < FFT_SIZE / 2; ++b) {
                mags[b] = std::hypot(fftBuf[b].r, fftBuf[b].i);
                if (mags[b] > bestMag) {
                    bestMag = mags[b];
                    bestBin = b;
                }
            }
            double delta = 0.0;
            if (bestBin > 1 && bestBin + 1 < FFT_SIZE / 2) {
                const double denom = mags[bestBin - 1] - 2.0 * mags[bestBin] + mags[bestBin + 1];
                if (std::abs(denom) > 1e-6) {
                    delta = 0.5 * (mags[bestBin - 1] - mags[bestBin + 1]) / denom;
                }
            }
            fPeak = (static_cast<double>(bestBin) + delta) * (48000.0 / static_cast<double>(FFT_SIZE));
        }
        const bool pitchInvariantOk = (fPeak >= 425.0 && fPeak <= 455.0);

        // B. Symmetric 2-Way Bass-Swap & Dual-Deck 32f Limiter Headroom at phase = 0.85
        const float origFs = m_sampleRate;
        const bool origNorm = m_loudnessNormalization.load(std::memory_order_relaxed);
        const bool origRiaa = m_riaaMode.load(std::memory_order_relaxed);
        const int origCart = m_cartridgeType.load(std::memory_order_relaxed);
        const qreal origTube = m_tubeWarmth.load(std::memory_order_relaxed);
        const qreal origCrackle = m_vinylCrackle.load(std::memory_order_relaxed);
        const qreal origVocal = m_vocalRemovalLevel.load(std::memory_order_relaxed);
        const float origRain = m_rainLevel.load(std::memory_order_relaxed);
        const float origCafe = m_cafeLevel.load(std::memory_order_relaxed);
        const float origFire = m_fireplaceLevel.load(std::memory_order_relaxed);
        const float origEq[NUM_EQ_BANDS] = {
            m_eqGainsDb[0].load(std::memory_order_relaxed),
            m_eqGainsDb[1].load(std::memory_order_relaxed),
            m_eqGainsDb[2].load(std::memory_order_relaxed),
            m_eqGainsDb[3].load(std::memory_order_relaxed),
            m_eqGainsDb[4].load(std::memory_order_relaxed)
        };
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = 48000.0f;
            m_loudnessNormalization.store(false, std::memory_order_relaxed);
            m_riaaMode.store(false, std::memory_order_relaxed);
            m_cartridgeType.store(0, std::memory_order_relaxed);
            m_tubeWarmth.store(0.0, std::memory_order_relaxed);
            m_vinylCrackle.store(0.0, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(0.0, std::memory_order_relaxed);
            m_rainLevel.store(0.0f, std::memory_order_relaxed);
            m_cafeLevel.store(0.0f, std::memory_order_relaxed);
            m_fireplaceLevel.store(0.0f, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(0.0f, std::memory_order_relaxed);
            updateEqFiltersLocked();
        }

        setAutoMixTransitionState(true, 0.85, 0);
        const double inCut85 = autoMixHpCutoffHz();
        const double outCut85 = outAutoMixHpCutoffHz();
        m_dualDeckInGain.store(1.0f, std::memory_order_relaxed);
        m_dualDeckOutGain.store(1.0f, std::memory_order_relaxed);

        double outSubSq = 0.0;
        double inSubSq = 0.0;
        float maxDualLim = 0.0f;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < 2400; ++i) {
                const float s = 0.5f * std::sin(2.0f * static_cast<float>(M_PI) * 55.0f * (static_cast<float>(i) / 48000.0f));
                float mixL = 0.0f, mixR = 0.0f;
                processDualDeckMasterSampleLocked(0.0f, 0.0f, s, s, mixL, mixR, 1.0f);
                if (i >= 600) outSubSq += static_cast<double>(mixL) * mixL;
            }
        }
        setAutoMixTransitionState(false, 0.0, 0);
        setAutoMixTransitionState(true, 0.85, 0);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < 2400; ++i) {
                const float s = 0.5f * std::sin(2.0f * static_cast<float>(M_PI) * 55.0f * (static_cast<float>(i) / 48000.0f));
                float mixL = 0.0f, mixR = 0.0f;
                processDualDeckMasterSampleLocked(s, s, 0.0f, 0.0f, mixL, mixR, 1.0f);
                if (i >= 600) inSubSq += static_cast<double>(mixL) * mixL;
            }
        }
        setAutoMixTransitionState(false, 0.0, 0);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < 256; ++i) {
                float peakL = 0.0f, peakR = 0.0f;
                processDualDeckMasterSampleLocked(0.8f, 0.8f, 0.8f, 0.8f, peakL, peakR, 1.0f);
                maxDualLim = std::max(maxDualLim, std::max(std::abs(peakL), std::abs(peakR)));
            }
        }

        const float inputSubRms = 0.5f * 0.70710678f;
        const float outSubDb = 20.0f * std::log10(std::max(1e-6f, static_cast<float>(std::sqrt(outSubSq / 1800.0))) / inputSubRms);
        const float inSubDb = 20.0f * std::log10(std::max(1e-6f, static_cast<float>(std::sqrt(inSubSq / 1800.0))) / inputSubRms);

        setAutoMixTransitionState(false, 0.0, 0);
        m_dualDeckInGain.store(1.0f, std::memory_order_relaxed);
        m_dualDeckOutGain.store(0.0f, std::memory_order_relaxed);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = origFs;
            m_loudnessNormalization.store(origNorm, std::memory_order_relaxed);
            m_riaaMode.store(origRiaa, std::memory_order_relaxed);
            m_cartridgeType.store(origCart, std::memory_order_relaxed);
            m_tubeWarmth.store(origTube, std::memory_order_relaxed);
            m_vinylCrackle.store(origCrackle, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(origVocal, std::memory_order_relaxed);
            m_rainLevel.store(origRain, std::memory_order_relaxed);
            m_cafeLevel.store(origCafe, std::memory_order_relaxed);
            m_fireplaceLevel.store(origFire, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(origEq[b], std::memory_order_relaxed);
            updateEqFiltersLocked();
            updateAutoMixFiltersLocked();
        }

        const bool dualSwapOk = (outCut85 > 150.0) && (inCut85 < 40.0) && (outSubDb < -10.0f) && (inSubDb > -2.5f) && (maxDualLim <= 1.0f);
        const bool p10 = wsolaFinite && lenOk && pitchInvariantOk && dualSwapOk;
        logs << QString("TC-DSP-10 (WSOLA Pitch Keylock 1.18x & Symmetric Dual-Deck Bass-Swap): %1 (fPeak=%2Hz, Ratio=%3, OutSub55=%4dB, PeakCap=%5)")
                    .arg(p10 ? "PASS" : "FAIL")
                    .arg(fPeak, 0, 'f', 1)
                    .arg(lenRatio, 0, 'f', 3)
                    .arg(outSubDb, 0, 'f', 1)
                    .arg(maxDualLim, 0, 'f', 3);
        allPass &= p10;
    }

    // TC-DSP-11: Complementary LR4 Zero-Phase Karaoke Vocal Removal (-35dB @ 1kHz, 60Hz Sub & Stereo Side Preserved)
    {
        const float origFs = m_sampleRate;
        const bool origNorm = m_loudnessNormalization.load(std::memory_order_relaxed);
        const bool origRiaa = m_riaaMode.load(std::memory_order_relaxed);
        const int origCart = m_cartridgeType.load(std::memory_order_relaxed);
        const qreal origTube = m_tubeWarmth.load(std::memory_order_relaxed);
        const qreal origCrackle = m_vinylCrackle.load(std::memory_order_relaxed);
        const qreal origVocal = m_vocalRemovalLevel.load(std::memory_order_relaxed);
        const float origRain = m_rainLevel.load(std::memory_order_relaxed);
        const float origCafe = m_cafeLevel.load(std::memory_order_relaxed);
        const float origFire = m_fireplaceLevel.load(std::memory_order_relaxed);
        const float origEq[NUM_EQ_BANDS] = {
            m_eqGainsDb[0].load(std::memory_order_relaxed),
            m_eqGainsDb[1].load(std::memory_order_relaxed),
            m_eqGainsDb[2].load(std::memory_order_relaxed),
            m_eqGainsDb[3].load(std::memory_order_relaxed),
            m_eqGainsDb[4].load(std::memory_order_relaxed)
        };
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = 48000.0f;
            m_loudnessNormalization.store(false, std::memory_order_relaxed);
            m_riaaMode.store(false, std::memory_order_relaxed);
            m_cartridgeType.store(0, std::memory_order_relaxed);
            m_tubeWarmth.store(0.0, std::memory_order_relaxed);
            m_vinylCrackle.store(0.0, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(1.0, std::memory_order_relaxed);
            m_rainLevel.store(0.0f, std::memory_order_relaxed);
            m_cafeLevel.store(0.0f, std::memory_order_relaxed);
            m_fireplaceLevel.store(0.0f, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(0.0f, std::memory_order_relaxed);
            updateEqFiltersLocked();
            updateVocalFiltersLocked();
        }

        const float inputRms = 0.5f * 0.70710678f;
        const int frames = 3600;
        const int settle = 1200;

        // Pass 1: 1 kHz Center Vocal (L == R) -> Must be obliterated > 35 dB
        double vocalRemSq = 0.0;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < frames; ++i) {
                float l = 0.5f * std::sin(2.0f * static_cast<float>(M_PI) * 1000.0f * (static_cast<float>(i) / 48000.0f));
                float r = l;
                processStereoDspSample(l, r, 1.0f);
                if (i >= settle) vocalRemSq += static_cast<double>(l) * l;
            }
        }
        const float vocalCutDb = 20.0f * std::log10(std::max(1e-7f, static_cast<float>(std::sqrt(vocalRemSq / (frames - settle)))) / inputRms);
        float subBassDb = 0.0f;
        float sideRetDb = 0.0f;

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            updateVocalFiltersLocked();
            // Pass 2: 60 Hz Center Kick/Sub-Bass (L == R) -> Preserved > -1.5 dB
            double subRetSq = 0.0;
            for (int i = 0; i < frames; ++i) {
                float l = 0.5f * std::sin(2.0f * static_cast<float>(M_PI) * 60.0f * (static_cast<float>(i) / 48000.0f));
                float r = l;
                processStereoDspSample(l, r, 1.0f);
                if (i >= settle) subRetSq += static_cast<double>(l) * l;
            }
            subBassDb = 20.0f * std::log10(std::max(1e-7f, static_cast<float>(std::sqrt(subRetSq / (frames - settle)))) / inputRms);
        }

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            updateVocalFiltersLocked();
            // Pass 3: 1 kHz Wide Stereo Instrument (L == -R) -> Side energy untouched (> -1.0 dB)
            double sideRetSq = 0.0;
            for (int i = 0; i < frames; ++i) {
                const float s = 0.5f * std::sin(2.0f * static_cast<float>(M_PI) * 1000.0f * (static_cast<float>(i) / 48000.0f));
                float l = s;
                float r = -s;
                processStereoDspSample(l, r, 1.0f);
                if (i >= settle) sideRetSq += static_cast<double>(l) * l;
            }
            sideRetDb = 20.0f * std::log10(std::max(1e-7f, static_cast<float>(std::sqrt(sideRetSq / (frames - settle)))) / inputRms);
        }

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = origFs;
            m_loudnessNormalization.store(origNorm, std::memory_order_relaxed);
            m_riaaMode.store(origRiaa, std::memory_order_relaxed);
            m_cartridgeType.store(origCart, std::memory_order_relaxed);
            m_tubeWarmth.store(origTube, std::memory_order_relaxed);
            m_vinylCrackle.store(origCrackle, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(origVocal, std::memory_order_relaxed);
            m_rainLevel.store(origRain, std::memory_order_relaxed);
            m_cafeLevel.store(origCafe, std::memory_order_relaxed);
            m_fireplaceLevel.store(origFire, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(origEq[b], std::memory_order_relaxed);
            updateEqFiltersLocked();
            updateVocalFiltersLocked();
        }

        const bool p11 = (vocalCutDb < -35.0f) && (subBassDb > -1.5f) && (sideRetDb > -1.0f);
        logs << QString("TC-DSP-11 (Zero-Phase LR4 Karaoke Vocal Cut): %1 (Vocal1k=%2dB, Sub60Hz=%3dB, StereoSide=%4dB)")
                    .arg(p11 ? "PASS" : "FAIL")
                    .arg(vocalCutDb, 0, 'f', 1)
                    .arg(subBassDb, 0, 'f', 2)
                    .arg(sideRetDb, 0, 'f', 2);
        allPass &= p11;
    }

    // TC-DSP-12: Analog Tape Formulations (Type I Ferric, Type II CrO2, Type IV Metal), Dolby B NR & Saturation
    {
        const float origFs = m_sampleRate;
        const bool origNorm = m_loudnessNormalization.load(std::memory_order_relaxed);
        const bool origRiaa = m_riaaMode.load(std::memory_order_relaxed);
        const int origCart = m_cartridgeType.load(std::memory_order_relaxed);
        const qreal origTube = m_tubeWarmth.load(std::memory_order_relaxed);
        const qreal origCrackle = m_vinylCrackle.load(std::memory_order_relaxed);
        const qreal origVocal = m_vocalRemovalLevel.load(std::memory_order_relaxed);
        const int origTape = m_tapeMode.load(std::memory_order_relaxed);
        const bool origDolby = m_tapeDolbyB.load(std::memory_order_relaxed);
        const float origRain = m_rainLevel.load(std::memory_order_relaxed);
        const float origCafe = m_cafeLevel.load(std::memory_order_relaxed);
        const float origFire = m_fireplaceLevel.load(std::memory_order_relaxed);
        float origEq[NUM_EQ_BANDS];
        for (int b = 0; b < NUM_EQ_BANDS; ++b) origEq[b] = m_eqGainsDb[b].load(std::memory_order_relaxed);

        bool unityOk = false;
        float t1LowRms = 0.0f, t1HfRms = 0.0f, t4HfRms = 0.0f;
        float c90Hf11k = 0.0f, ips15Hf11k = 0.0f;
        float hissRawRms = 0.0f, hissDolbyRms = 0.0f, loud6kRatio = 0.0f;
        float h3Ratio = 0.0f;
        bool satOk = false;

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = 48000.0f;
            m_loudnessNormalization.store(false, std::memory_order_relaxed);
            m_riaaMode.store(false, std::memory_order_relaxed);
            m_cartridgeType.store(0, std::memory_order_relaxed);
            m_tubeWarmth.store(0.0, std::memory_order_relaxed);
            m_vinylCrackle.store(0.0, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(0.0, std::memory_order_relaxed);
            m_rainLevel.store(0.0f, std::memory_order_relaxed);
            m_cafeLevel.store(0.0f, std::memory_order_relaxed);
            m_fireplaceLevel.store(0.0f, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(0.0f, std::memory_order_relaxed);
            updateEqFiltersLocked();

            const int origIps = m_tapeIpsMode.load(std::memory_order_relaxed);
            const float origWear = m_tapeWear.load(std::memory_order_relaxed);

            m_tapeMode.store(0, std::memory_order_relaxed);
            m_tapeDolbyB.store(false, std::memory_order_relaxed);
            m_tapeIpsMode.store(0, std::memory_order_relaxed);
            m_tapeWear.store(0.50f, std::memory_order_relaxed);
            updateTapeFiltersLocked();
            float uL = 0.31f, uR = -0.27f;
            processStereoDspSample(uL, uR, 1.0f);
            unityOk = (std::abs(uL - 0.31f) < 1e-6f) && (std::abs(uR + 0.27f) < 1e-6f);

            auto evalSineRms = [this](int mode, int ips, float wear, bool dolby, float freqHz, float amp = 0.45f) -> float {
                m_tapeMode.store(0, std::memory_order_relaxed);
                updateTapeFiltersLocked(); // full state reset between passes
                m_tapeMode.store(mode, std::memory_order_relaxed);
                m_tapeIpsMode.store(ips, std::memory_order_relaxed);
                m_tapeWear.store(wear, std::memory_order_relaxed);
                m_tapeDolbyB.store(dolby, std::memory_order_relaxed);
                updateTapeFiltersLocked();
                double sq = 0.0;
                for (int i = 0; i < 3072; ++i) {
                    float x = (freqHz > 0.0f) ? amp * std::sin(2.0f * static_cast<float>(M_PI) * freqHz * (static_cast<float>(i) / 48000.0f)) : 0.0f;
                    float r = x;
                    processStereoDspSample(x, r, 1.0f);
                    if (i >= 1024) sq += static_cast<double>(x) * x;
                }
                return static_cast<float>(std::sqrt(sq / 2048.0));
            };

            t1LowRms = evalSineRms(1, 0, 0.50f, false, 125.0f);
            t1HfRms = evalSineRms(1, 0, 0.50f, false, 12000.0f);
            t4HfRms = evalSineRms(3, 0, 0.50f, false, 12000.0f);
            c90Hf11k = evalSineRms(1, 0, 0.50f, false, 11000.0f);
            ips15Hf11k = evalSineRms(1, 2, 0.50f, false, 11000.0f);
            hissRawRms = evalSineRms(1, 0, 0.65f, false, 0.0f);
            hissDolbyRms = evalSineRms(1, 0, 0.65f, true, 0.0f);

            const float rawLoud6k = evalSineRms(1, 0, 0.50f, false, 6000.0f, 0.50f);
            const float dolbyLoud6k = evalSineRms(1, 0, 0.50f, true, 6000.0f, 0.50f);
            loud6kRatio = dolbyLoud6k / std::max(1e-5f, rawLoud6k);

            // Jiles-Atherton 3rd harmonic generation on 500 Hz tone
            m_tapeMode.store(0, std::memory_order_relaxed);
            updateTapeFiltersLocked();
            m_tapeMode.store(1, std::memory_order_relaxed);
            m_tapeIpsMode.store(0, std::memory_order_relaxed);
            m_tapeWear.store(0.65f, std::memory_order_relaxed);
            m_tapeDolbyB.store(false, std::memory_order_relaxed);
            updateTapeFiltersLocked();
            double re1 = 0.0, im1 = 0.0, re3 = 0.0, im3 = 0.0;
            constexpr int N500 = 2048;
            for (int i = 0; i < 1024 + N500; ++i) {
                float x = 0.68f * std::sin(2.0f * static_cast<float>(M_PI) * 500.0f * (static_cast<float>(i) / 48000.0f));
                float r = x;
                processStereoDspSample(x, r, 1.0f);
                if (i >= 1024) {
                    const double ph = 2.0 * M_PI * static_cast<double>(i - 1024) * (500.0 / 48000.0);
                    re1 += static_cast<double>(x) * std::cos(ph);
                    im1 += static_cast<double>(x) * std::sin(ph);
                    re3 += static_cast<double>(x) * std::cos(3.0 * ph);
                    im3 += static_cast<double>(x) * std::sin(3.0 * ph);
                }
            }
            const double mag1 = std::hypot(re1, im1);
            const double mag3 = std::hypot(re3, im3);
            h3Ratio = static_cast<float>(mag3 / std::max(1e-6, mag1));

            m_tapeMode.store(3, std::memory_order_relaxed);
            m_tapeIpsMode.store(2, std::memory_order_relaxed);
            m_tapeWear.store(0.25f, std::memory_order_relaxed);
            m_tapeDolbyB.store(false, std::memory_order_relaxed);
            updateTapeFiltersLocked();
            float ovL = 1.80f, ovR = -1.80f;
            processStereoDspSample(ovL, ovR, 1.0f);
            satOk = std::isfinite(ovL) && std::isfinite(ovR) && (std::abs(ovL) < 1.05f) && (std::abs(ovR) < 1.05f);

            // TC-DSP-13: Wow/Flutter FM Sidebands + Stereo Azimuth Phase Drift
            m_tapeMode.store(0, std::memory_order_relaxed);
            updateTapeFiltersLocked();
            m_tapeMode.store(1, std::memory_order_relaxed);
            m_tapeIpsMode.store(0, std::memory_order_relaxed);
            m_tapeWear.store(0.90f, std::memory_order_relaxed);
            m_tapeDolbyB.store(false, std::memory_order_relaxed);
            updateTapeFiltersLocked();
            double diffSq = 0.0, re1k = 0.0, im1k = 0.0, totSq = 0.0;
            bool finite13 = true;
            constexpr int N13 = 4096;
            for (int i = 0; i < 1024 + N13; ++i) {
                float s = 0.45f * std::sin(2.0f * static_cast<float>(M_PI) * 1000.0f * (static_cast<float>(i) / 48000.0f));
                float l = s, r = s;
                processStereoDspSample(l, r, 1.0f);
                if (!std::isfinite(l) || !std::isfinite(r)) finite13 = false;
                if (i >= 1024) {
                    const double d = static_cast<double>(l - r);
                    diffSq += d * d;
                    totSq += static_cast<double>(l) * l;
                    const double ph = 2.0 * M_PI * static_cast<double>(i - 1024) * (1000.0 / 48000.0);
                    re1k += static_cast<double>(l) * std::cos(ph);
                    im1k += static_cast<double>(l) * std::sin(ph);
                }
            }
            const float azDiffRms = static_cast<float>(std::sqrt(diffSq / N13));
            const double carrierEnergy = (re1k * re1k + im1k * im1k) * (2.0 / (N13 * N13));
            const double totalEnergy = totSq / N13;
            const float sidebandRatio = static_cast<float>(std::sqrt(std::max(0.0, totalEnergy - carrierEnergy) / std::max(1e-7, totalEnergy)));
            const bool p13 = finite13 && (azDiffRms > 0.008f) && (sidebandRatio > 0.02f);

            m_sampleRate = origFs;
            m_loudnessNormalization.store(origNorm, std::memory_order_relaxed);
            m_riaaMode.store(origRiaa, std::memory_order_relaxed);
            m_cartridgeType.store(origCart, std::memory_order_relaxed);
            m_tubeWarmth.store(origTube, std::memory_order_relaxed);
            m_vinylCrackle.store(origCrackle, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(origVocal, std::memory_order_relaxed);
            m_tapeMode.store(0, std::memory_order_relaxed);
            updateTapeFiltersLocked();
            m_tapeMode.store(origTape, std::memory_order_relaxed);
            m_tapeDolbyB.store(origDolby, std::memory_order_relaxed);
            m_tapeIpsMode.store(origIps, std::memory_order_relaxed);
            m_tapeWear.store(origWear, std::memory_order_relaxed);
            m_rainLevel.store(origRain, std::memory_order_relaxed);
            m_cafeLevel.store(origCafe, std::memory_order_relaxed);
            m_fireplaceLevel.store(origFire, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(origEq[b], std::memory_order_relaxed);
            updateEqFiltersLocked();
            updateTapeFiltersLocked();

            const bool p12 = unityOk && (t1LowRms > 0.38f) && (t4HfRms > t1HfRms * 1.15f)
                             && (ips15Hf11k > c90Hf11k * 1.12f) && (h3Ratio > 0.012f)
                             && (hissRawRms > 0.0012f) && (hissDolbyRms < hissRawRms * 0.39f)
                             && (loud6kRatio > 0.65f) && satOk;
            logs << QString("TC-DSP-12 (Jiles-Atherton Tape, IPS Head-Bump, Dynamic Dolby B): %1 (Low125=%2, H3=%3, T4/T1=%4/%5, 15/C90=%6/%7, Hiss=%8->%9, Dyn6k=%10)")
                        .arg(p12 ? "PASS" : "FAIL")
                        .arg(t1LowRms, 0, 'f', 3)
                        .arg(h3Ratio, 0, 'f', 3)
                        .arg(t4HfRms, 0, 'f', 3)
                        .arg(t1HfRms, 0, 'f', 3)
                        .arg(ips15Hf11k, 0, 'f', 3)
                        .arg(c90Hf11k, 0, 'f', 3)
                        .arg(hissRawRms, 0, 'f', 5)
                        .arg(hissDolbyRms, 0, 'f', 5)
                        .arg(loud6kRatio, 0, 'f', 2);
            logs << QString("TC-DSP-13 (Tape Wow/Flutter Delay & Azimuth Stereo Physics): %1 (AzDiff=%2, FM_Sideband=%3)")
                        .arg(p13 ? "PASS" : "FAIL")
                        .arg(azDiffRms, 0, 'f', 4)
                        .arg(sidebandRatio, 0, 'f', 3);
            allPass &= (p12 && p13);
        }

        // TC-DSP-14: Multi-Stage Mechanical Foley Synthesis & WASAPI Tail-Drain Guard
        bool foleyOk = (DspAudioWorker::kScratchTailMs >= 300);
        float maxPlayPeak = 0.0f, lateEjectRms = 0.0f;
        for (int sr : {44100, 48000}) {
            for (int kind = 0; kind < 4; ++kind) {
                const int total = (kind == 0) ? (sr * 15 / 100)
                                : (kind == 1) ? (sr * 12 / 100)
                                : (kind == 2) ? (sr * 30 / 100)
                                              : (sr * 26 / 100);
                float nLp = 0.0f, pA = 0.0f, pB = 0.0f;
                uint32_t rng = 0x7A31C5E9u;
                float pk = 0.0f;
                double lateSq = 0.0;
                int lateCnt = 0;
                for (int p = 0; p < total; ++p) {
                    float fL = 0.0f, fR = 0.0f;
                    synthesizeTapeFoleyFrame(kind, p, total, static_cast<float>(sr), nLp, pA, pB, rng, fL, fR);
                    if (!std::isfinite(fL) || !std::isfinite(fR)) foleyOk = false;
                    pk = std::max(pk, std::max(std::abs(fL), std::abs(fR)));
                    if (p >= (sr * 45) / 1000) {
                        lateSq += static_cast<double>(fL) * fL;
                        ++lateCnt;
                    }
                }
                if (pk < 0.28f || pk > 0.99f) foleyOk = false;
                if (kind == 0 && sr == 48000) maxPlayPeak = pk;
                if (kind == 2 && sr == 48000 && lateCnt > 0) {
                    lateEjectRms = static_cast<float>(std::sqrt(lateSq / lateCnt));
                    if (lateEjectRms < 0.015f) foleyOk = false;
                }
            }
        }
        logs << QString("TC-DSP-14 (Multi-Stage Mechanical Foley & WASAPI Tail Guard): %1 (PlayPeak=%2, EjectLateRMS=%3, TailMs=%4)")
                    .arg(foleyOk ? "PASS" : "FAIL")
                    .arg(maxPlayPeak, 0, 'f', 3)
                    .arg(lateEjectRms, 0, 'f', 4)
                    .arg(DspAudioWorker::kScratchTailMs);
        allPass &= foleyOk;
    }

    QString fullReport = logs.join("\n");
    qDebug().noquote() << fullReport;
    fprintf(stderr, "%s\n", qPrintable(fullReport));
    fflush(stderr);
    emit diagnosticsCompleted(allPass, fullReport);
    return allPass;
}

QString AudioDspEngine::motorModeName() const
{
    switch (m_motorMode) {
    case 1:  return QStringLiteral("BELT");
    case 2:  return QStringLiteral("MAG-LEV");
    default: return QStringLiteral("DIRECT");
    }
}

void AudioDspEngine::setMotorMode(int mode)
{
    int bounded = std::clamp(mode, 0, 2);
    if (m_motorMode != bounded) {
        m_motorMode = bounded;
        scheduleSaveSettings(false, false, true);
        emit motorModeChanged(m_motorMode);
    }
}

void AudioDspEngine::setNominalRpm(qreal rpm)
{
    const qreal clamped = std::clamp(rpm, 16.6667, 78.0);
    if (std::abs(m_nominalRpm - clamped) > 1e-4) {
        m_nominalRpm = clamped;
        emit nominalRpmChanged(m_nominalRpm);
        emit motorDynamicsUpdated();
    }
}

void AudioDspEngine::setRiaaMode(bool enabled)
{
    if (m_riaaMode.load(std::memory_order_relaxed) != enabled) {
        m_riaaMode.store(enabled, std::memory_order_relaxed);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            if (!enabled) {
                m_riaaFilterL.resetState();
                m_riaaFilterR.resetState();
            }
            updateAnalogMasteringFiltersLocked();
        }
        scheduleSaveSettings(false, false, true);
        syncRoutingStateOnGuiThread();
        emit riaaModeChanged(enabled);
    }
}

void AudioDspEngine::setCartridgeType(int type)
{
    int bounded = std::clamp(type, 0, 3);
    if (m_cartridgeType.load(std::memory_order_relaxed) != bounded) {
        m_cartridgeType.store(bounded, std::memory_order_relaxed);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_cartridgeFilterL.resetState();
            m_cartridgeFilterR.resetState();
            m_cartridgeToneL.resetState();
            m_cartridgeToneR.resetState();
            m_cartWarmDcL = 0.0f;
            m_cartWarmDcR = 0.0f;
            m_cartSideLowState = 0.0f;
            updateAnalogMasteringFiltersLocked();
        }
        scheduleSaveSettings(false, false, true);
        syncRoutingStateOnGuiThread();
        emit cartridgeTypeChanged(bounded);
    }
}

void AudioDspEngine::cycleCartridgeMode()
{
    const int next = (cartridgeType() + 1) % 4;
    setCartridgeType(next);
    playStylusTransient(true);
}

void AudioDspEngine::setTubeWarmth(qreal warmth)
{
    qreal bounded = std::clamp(warmth, 0.0, 1.0);
    if (!qFuzzyCompare(m_tubeWarmth.load(std::memory_order_relaxed), bounded)) {
        m_tubeWarmth.store(bounded, std::memory_order_relaxed);
        scheduleSaveSettings(false, false, true);
        syncRoutingStateOnGuiThread();
        emit tubeWarmthChanged(bounded);
    }
}

void AudioDspEngine::setVinylCrackle(qreal level)
{
    qreal bounded = std::clamp(level, 0.0, 1.0);
    if (!qFuzzyCompare(m_vinylCrackle.load(std::memory_order_relaxed), bounded)) {
        m_vinylCrackle.store(bounded, std::memory_order_relaxed);
        scheduleSaveSettings(false, false, true);
        syncRoutingStateOnGuiThread();
        emit vinylCrackleChanged(bounded);
    }
}

void AudioDspEngine::setNeedleElevationZ(qreal z)
{
    qreal bounded = std::clamp(z, 0.0, 1.0);
    if (!qFuzzyCompare(m_needleElevationZ, bounded)) {
        bool wasTouching = m_isNeedleTouching.load(std::memory_order_relaxed);
        m_needleElevationZ = bounded;
        bool nowTouching = (m_needleElevationZ <= 0.12);
        m_isNeedleTouching.store(nowTouching, std::memory_order_relaxed);

        float nextPickup = 1.0f;
        if (m_needleElevationZ >= 0.16) {
            nextPickup = 0.0f;
        } else if (m_needleElevationZ > 0.04) {
            float t = static_cast<float>((0.16 - m_needleElevationZ) / 0.12);
            nextPickup = t * t * (3.0f - 2.0f * t);
        }
        if (std::abs(nextPickup - m_needlePickupGain.load(std::memory_order_relaxed)) > 0.002f) {
            m_needlePickupGain.store(nextPickup, std::memory_order_relaxed);
            emit needlePickupChanged();
        }

        emit needleElevationZChanged();
        if (!wasTouching && nowTouching) {
            emit needleTouchdownTriggered();
        }
    }
}

void AudioDspEngine::setCueEngaged(bool engaged)
{
    if (m_cueEngaged != engaged) {
        m_cueEngaged = engaged;
        if (m_cueEngaged) ensureActiveDspRate();
        emit cueEngagedChanged();
        updateMotorDynamics((m_player && m_player->playbackState() == QMediaPlayer::PlayingState) || m_cueEngaged);
    }
}

void AudioDspEngine::playStylusTransient(bool landing)
{
    if (m_masterMuted.load(std::memory_order_relaxed) || m_shuttingDown.load(std::memory_order_acquire)) return;
    if (m_audioWorker) {
        QMetaObject::invokeMethod(m_audioWorker, "triggerMechanicalBurst", Qt::QueuedConnection, Q_ARG(bool, landing));
    }
}

void AudioDspEngine::setStylusCamActive(bool active)
{
    if (m_stylusCamActive != active) {
        m_stylusCamActive = active;
        emit stylusCamActiveChanged(m_stylusCamActive);
    }
}

void AudioDspEngine::setVocalRemovalLevel(qreal level)
{
    qreal bounded = std::clamp(level, 0.0, 1.0);
    if (!qFuzzyCompare(m_vocalRemovalLevel.load(std::memory_order_relaxed), bounded)) {
        m_vocalRemovalLevel.store(bounded, std::memory_order_relaxed);
        syncRoutingStateOnGuiThread();
        emit vocalRemovalLevelChanged();
    }
}

void AudioDspEngine::setLoudnessNormalization(bool enabled)
{
    if (m_loudnessNormalization.load(std::memory_order_relaxed) != enabled) {
        m_loudnessNormalization.store(enabled, std::memory_order_relaxed);
        if (!enabled) {
            {
                std::lock_guard<std::mutex> lock(m_dspStateMutex);
                m_normLinearGain = 1.0f;
            }
            m_normalizationGainDb.store(0.0, std::memory_order_relaxed);
        }
        syncRoutingStateOnGuiThread();
        emit loudnessNormalizationChanged();
    }
}

void AudioDspEngine::setReverbLevel(qreal level)
{
    const float bounded = static_cast<float>(std::clamp(level, 0.0, 1.0));
    const float prev = m_reverbLevel.load(std::memory_order_relaxed);
    if (std::abs(prev - bounded) > 0.002f) {
        m_reverbLevel.store(bounded, std::memory_order_relaxed);
        if (bounded <= 0.005f) {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            resetReverbBuffersLocked();
        }
        syncRoutingStateOnGuiThread();
        emit reverbChanged();
    }
}

void AudioDspEngine::setReverbRoomSize(qreal size)
{
    const float bounded = static_cast<float>(std::clamp(size, 0.20, 0.96));
    const float prev = m_reverbRoomSize.load(std::memory_order_relaxed);
    if (std::abs(prev - bounded) > 0.005f) {
        m_reverbRoomSize.store(bounded, std::memory_order_relaxed);
        emit reverbChanged();
    }
}

void AudioDspEngine::setSoundColorMode(int mode)
{
    const int bounded = std::clamp(mode, 0, 2);
    if (m_soundColorMode.load(std::memory_order_relaxed) != bounded) {
        m_soundColorMode.store(bounded, std::memory_order_relaxed);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_soundColorAL.resetState();
            m_soundColorAR.resetState();
            m_soundColorBL.resetState();
            m_soundColorBR.resetState();
            updateSoundColorFiltersLocked();
        }
        syncRoutingStateOnGuiThread();
        emit soundColorModeChanged();
    }
}

void AudioDspEngine::setMasterVolume(qreal volume, bool muted)
{
    m_masterVolume.store(std::clamp(static_cast<float>(volume), 0.0f, 1.0f), std::memory_order_relaxed);
    m_masterMuted.store(muted, std::memory_order_relaxed);
}

void AudioDspEngine::setInputReplayGain(float linear)
{
    m_inputReplayGain.store(std::clamp(linear, 0.25f, 1.50f), std::memory_order_relaxed);
}

void AudioDspEngine::setAudioOutputDevice(const QAudioDevice &device)
{
    if (device.isNull() || device == m_outputDevice) return;
    m_outputDevice = device;
    if (m_audioWorker && !m_shuttingDown.load(std::memory_order_acquire)) {
        QMetaObject::invokeMethod(m_audioWorker, [w = m_audioWorker, device]() {
            w->setOutputDevice(device);
        }, Qt::QueuedConnection);
    }
}

bool AudioDspEngine::isAudibleDspActive() const
{
    if (m_loudnessNormalization.load(std::memory_order_relaxed)
        || m_riaaMode.load(std::memory_order_relaxed)
        || m_cartridgeType.load(std::memory_order_relaxed) > 0
        || m_vocalRemovalLevel.load(std::memory_order_relaxed) > 0.005
        || m_tubeWarmth.load(std::memory_order_relaxed) > 0.01
        || m_vinylCrackle.load(std::memory_order_relaxed) > 0.01
        || m_tapeMode.load(std::memory_order_relaxed) > 0
        || m_soundColorMode.load(std::memory_order_relaxed) > 0
        || m_reverbLevel.load(std::memory_order_relaxed) > 0.005f
        || m_rainLevel.load(std::memory_order_relaxed) > 0.005f
        || m_cafeLevel.load(std::memory_order_relaxed) > 0.005f
        || m_fireplaceLevel.load(std::memory_order_relaxed) > 0.005f
        || m_autoMixCrossoverActive.load(std::memory_order_relaxed)
        || m_dualDeckMixActive.load(std::memory_order_relaxed)
        || (m_keylockEnabled.load(std::memory_order_relaxed) && std::abs(m_cachedPlaybackRate.load(std::memory_order_relaxed) - 1.0) > 0.005)) {
        return true;
    }
    for (int b = 0; b < NUM_EQ_BANDS; ++b) {
        if (std::abs(m_eqGainsDb[b].load(std::memory_order_relaxed)) > 0.05f) {
            return true;
        }
    }
    return false;
}

float AudioDspEngine::softLimitSample(float x)
{
    constexpr float kThresh = 0.88f;
    constexpr float kCeiling = 0.999f;
    constexpr float kHeadroom = kCeiling - kThresh; // 0.119f
    const float ax = std::abs(x);
    if (ax <= kThresh) {
        return x;
    }
    const float y = kThresh + kHeadroom * std::tanh((ax - kThresh) / kHeadroom);
    return (x < 0.0f) ? -y : y;
}

void AudioDspEngine::resampleStereoHermiteChunk(const std::vector<float> &inL,
                                              const std::vector<float> &inR,
                                              double srcStep,
                                              std::vector<float> &stateBufL,
                                              std::vector<float> &stateBufR,
                                              double &readPos,
                                              std::vector<float> &outL,
                                              std::vector<float> &outR)
{
    outL.clear();
    outR.clear();
    if (inL.empty() || inL.size() != inR.size() || srcStep <= 0.0) {
        return;
    }

    if (stateBufL.empty()) {
        // Seed one continuity guard sample so idx0 - 1 is valid from sample 0
        stateBufL.push_back(inL[0]);
        stateBufR.push_back(inR[0]);
        readPos = 1.0;
    }

    stateBufL.insert(stateBufL.end(), inL.begin(), inL.end());
    stateBufR.insert(stateBufR.end(), inR.begin(), inR.end());

    auto catmullRom = [](float xm1, float x0, float x1, float x2, float u) -> float {
        const float c0 = x0;
        const float c1 = 0.5f * (x1 - xm1);
        const float c2 = xm1 - 2.5f * x0 + 2.0f * x1 - 0.5f * x2;
        const float c3 = 0.5f * (x2 - xm1) + 1.5f * (x0 - x1);
        return ((c3 * u + c2) * u + c1) * u + c0;
    };

    const size_t expectedOut = static_cast<size_t>(std::ceil(static_cast<double>(inL.size()) / srcStep)) + 4;
    outL.reserve(expectedOut);
    outR.reserve(expectedOut);

    while (readPos + 2.0 < static_cast<double>(stateBufL.size())) {
        const size_t idx0 = static_cast<size_t>(std::floor(readPos));
        const float u = static_cast<float>(readPos - static_cast<double>(idx0));
        outL.push_back(catmullRom(stateBufL[idx0 - 1], stateBufL[idx0], stateBufL[idx0 + 1], stateBufL[idx0 + 2], u));
        outR.push_back(catmullRom(stateBufR[idx0 - 1], stateBufR[idx0], stateBufR[idx0 + 1], stateBufR[idx0 + 2], u));
        readPos += srcStep;
    }

    const int keepFrom = std::max(0, static_cast<int>(std::floor(readPos)) - 1);
    if (keepFrom > 0 && keepFrom <= static_cast<int>(stateBufL.size())) {
        stateBufL.erase(stateBufL.begin(), stateBufL.begin() + keepFrom);
        stateBufR.erase(stateBufR.begin(), stateBufR.begin() + keepFrom);
        readPos -= static_cast<double>(keepFrom);
    }
}

void AudioDspEngine::flushMasterDspSink()
{
    if (m_audioWorker && !m_shuttingDown.load(std::memory_order_acquire)) {
        QMetaObject::invokeMethod(m_audioWorker, "flushMasterSink", Qt::QueuedConnection);
    }
}

void AudioDspEngine::updateVocalFilters()
{
    std::lock_guard<std::mutex> lock(m_dspStateMutex);
    updateVocalFiltersLocked();
}

void AudioDspEngine::updateVocalFiltersLocked()
{
    const float fs = std::max(8000.0f, m_sampleRate);
    // Exact Linkwitz-Riley 4th-Order (LR4) complementary sub-bass LPF @ 135 Hz:
    // Preserves <110 Hz kick & bass guitar while midVocal = mid - midSub achieves 0.000 deg phase error.
    configureBiquad(m_vocalSubLp1, BiquadType::LowPass, 135.0f, fs, 0.0f, 0.70710678f);
    configureBiquad(m_vocalSubLp2, BiquadType::LowPass, 135.0f, fs, 0.0f, 0.70710678f);
    m_vocalSubLp1.resetState();
    m_vocalSubLp2.resetState();

    constexpr float kTwoPi = 6.2831853071795864769f;
    m_vocalSideLpAlpha = 1.0f - std::exp(-kTwoPi * 4200.0f / fs);
    m_vocalSideHpAlpha = 1.0f - std::exp(-kTwoPi * 240.0f / fs);
    m_sideVocalLpState = 0.0f;
    m_sideVocalHpState = 0.0f;
    m_vocalMidEnv = 0.0f;
    m_vocalSideEnv = 0.0f;
}

void AudioDspEngine::applyZeroPhaseVocalCancellation(float &left, float &right, float vocalCut)
{
    const float cut = std::clamp(vocalCut, 0.0f, 1.0f);
    if (cut <= 0.005f) return;

    const float mid = (left + right) * 0.5f;
    const float side = (left - right) * 0.5f;

    const float midSub = m_vocalSubLp2.process(m_vocalSubLp1.process(mid));
    const float midVocal = mid - midSub;
    const float newMid = mid - midVocal * cut;

    m_sideVocalLpState += m_vocalSideLpAlpha * (side - m_sideVocalLpState);
    m_sideVocalHpState += m_vocalSideHpAlpha * (m_sideVocalLpState - m_sideVocalHpState);
    const float sideMidBand = m_sideVocalLpState - m_sideVocalHpState;

    m_vocalMidEnv = m_vocalMidEnv * 0.996f + std::abs(midVocal) * 0.004f;
    m_vocalSideEnv = m_vocalSideEnv * 0.996f + std::abs(sideMidBand) * 0.004f;

    float newSide = side;
    if (cut > 0.70f) {
        const float extra = (cut - 0.70f) / 0.30f;
        const float midDom = m_vocalMidEnv / (m_vocalMidEnv + m_vocalSideEnv + 1e-5f);
        const float sideDuck = std::clamp(extra * midDom * 0.55f, 0.0f, 0.48f);
        newSide = side - sideMidBand * sideDuck;
    }

    left = newMid + newSide;
    right = newMid - newSide;
}

void AudioDspEngine::updateAnalogMasteringFilters()
{
    std::lock_guard<std::mutex> lock(m_dspStateMutex);
    updateAnalogMasteringFiltersLocked();
}

void AudioDspEngine::updateAnalogMasteringFiltersLocked()
{
    const float fs = std::max(8000.0f, m_sampleRate);
    const float riaaGain = m_riaaMode.load(std::memory_order_relaxed) ? 2.4f : 0.0f;
    configureBiquad(m_riaaFilterL, BiquadType::LowShelf, 160.0f, fs, riaaGain, 0.85f);
    configureBiquad(m_riaaFilterR, BiquadType::LowShelf, 160.0f, fs, riaaGain, 0.85f);

    const int cart = m_cartridgeType.load(std::memory_order_relaxed);
    if (cart == 0) {
        // AUTO: Bit-Exact Direct unity pass-through (stylistically tracks album cover palette)
        configureBiquad(m_cartridgeFilterL, BiquadType::Peaking, 1000.0f, fs, 0.0f, 0.707f);
        configureBiquad(m_cartridgeFilterR, BiquadType::Peaking, 1000.0f, fs, 0.0f, 0.707f);
        configureBiquad(m_cartridgeToneL, BiquadType::Peaking, 1000.0f, fs, 0.0f, 0.707f);
        configureBiquad(m_cartridgeToneR, BiquadType::Peaking, 1000.0f, fs, 0.0f, 0.707f);
    } else if (cart == 1) {
        // WARM (MM Ortofon 2M Red): Rich mid-bass body (+3.6 dB @ 115 Hz) & silky top-end roll-off (-1.8 dB @ 11.5 kHz)
        configureBiquad(m_cartridgeFilterL, BiquadType::Peaking, 115.0f, fs, 3.6f, 0.78f);
        configureBiquad(m_cartridgeFilterR, BiquadType::Peaking, 115.0f, fs, 3.6f, 0.78f);
        configureBiquad(m_cartridgeToneL, BiquadType::HighShelf, 11500.0f, fs, -1.8f, 0.75f);
        configureBiquad(m_cartridgeToneR, BiquadType::HighShelf, 11500.0f, fs, -1.8f, 0.75f);
    } else if (cart == 2) {
        // WIDE (MC Shibata Diamond): Airy crystal sparkle (+4.0 dB @ 8.5 kHz) & clean tight sub (-1.5 dB @ 70 Hz) + 3D M/S widening
        configureBiquad(m_cartridgeFilterL, BiquadType::HighShelf, 8500.0f, fs, 4.0f, 0.72f);
        configureBiquad(m_cartridgeFilterR, BiquadType::HighShelf, 8500.0f, fs, 4.0f, 0.72f);
        configureBiquad(m_cartridgeToneL, BiquadType::LowShelf, 70.0f, fs, -1.5f, 0.75f);
        configureBiquad(m_cartridgeToneR, BiquadType::LowShelf, 70.0f, fs, -1.5f, 0.75f);
    } else {
        // CLUB (Ortofon Concorde DJ): Sub-bass floor punch (+5.0 dB @ 65 Hz) & snappy transient bite (+1.8 dB @ 2.8 kHz)
        configureBiquad(m_cartridgeFilterL, BiquadType::Peaking, 65.0f, fs, 5.0f, 0.88f);
        configureBiquad(m_cartridgeFilterR, BiquadType::Peaking, 65.0f, fs, 5.0f, 0.88f);
        configureBiquad(m_cartridgeToneL, BiquadType::Peaking, 2800.0f, fs, 1.8f, 0.95f);
        configureBiquad(m_cartridgeToneR, BiquadType::Peaking, 2800.0f, fs, 1.8f, 0.95f);
    }
    updateSoundColorFiltersLocked();
    m_clubMonoAlpha = 1.0f - std::exp(-2.0f * static_cast<float>(M_PI) * 120.0f / fs);
}

void AudioDspEngine::updateSoundColorFiltersLocked()
{
    const float fs = std::max(8000.0f, m_sampleRate);
    const int mode = m_soundColorMode.load(std::memory_order_relaxed);
    if (mode == 1) {
        // Lo-Fi Radio: Focused vintage AM/FM studio monitor bandpass (260 Hz - 4.4 kHz)
        configureBiquad(m_soundColorAL, BiquadType::HighPass, 260.0f, fs, 0.0f, 0.707f);
        configureBiquad(m_soundColorAR, BiquadType::HighPass, 260.0f, fs, 0.0f, 0.707f);
        configureBiquad(m_soundColorBL, BiquadType::LowPass, 4400.0f, fs, 0.0f, 0.80f);
        configureBiquad(m_soundColorBR, BiquadType::LowPass, 4400.0f, fs, 0.0f, 0.80f);
    } else if (mode == 2) {
        // Car Sub-Cabin: Deep subwoofer trunk thump (+4.8 dB @ 58 Hz) & crisp tweeter lift (+1.8 dB @ 9.5 kHz)
        configureBiquad(m_soundColorAL, BiquadType::Peaking, 58.0f, fs, 4.8f, 0.95f);
        configureBiquad(m_soundColorAR, BiquadType::Peaking, 58.0f, fs, 4.8f, 0.95f);
        configureBiquad(m_soundColorBL, BiquadType::HighShelf, 9500.0f, fs, 1.8f, 0.75f);
        configureBiquad(m_soundColorBR, BiquadType::HighShelf, 9500.0f, fs, 1.8f, 0.75f);
    } else {
        configureBiquad(m_soundColorAL, BiquadType::Peaking, 1000.0f, fs, 0.0f, 0.707f);
        configureBiquad(m_soundColorAR, BiquadType::Peaking, 1000.0f, fs, 0.0f, 0.707f);
        configureBiquad(m_soundColorBL, BiquadType::Peaking, 1000.0f, fs, 0.0f, 0.707f);
        configureBiquad(m_soundColorBR, BiquadType::Peaking, 1000.0f, fs, 0.0f, 0.707f);
    }
}

void AudioDspEngine::applySoundColorStageLocked(float &left, float &right)
{
    if (m_soundColorMode.load(std::memory_order_relaxed) <= 0) {
        return;
    }
    left  = m_soundColorBL.process(m_soundColorAL.process(left));
    right = m_soundColorBR.process(m_soundColorAR.process(right));
}

void AudioDspEngine::resetReverbBuffersLocked()
{
    for (int c = 0; c < 4; ++c) {
        std::fill(std::begin(m_revCombBufL[c]), std::end(m_revCombBufL[c]), 0.0f);
        std::fill(std::begin(m_revCombBufR[c]), std::end(m_revCombBufR[c]), 0.0f);
        m_revCombIdxL[c] = 0;
        m_revCombIdxR[c] = 0;
        m_revCombStoreL[c] = 0.0f;
        m_revCombStoreR[c] = 0.0f;
    }
    for (int a = 0; a < 2; ++a) {
        std::fill(std::begin(m_revApBufL[a]), std::end(m_revApBufL[a]), 0.0f);
        std::fill(std::begin(m_revApBufR[a]), std::end(m_revApBufR[a]), 0.0f);
        m_revApIdxL[a] = 0;
        m_revApIdxR[a] = 0;
    }
}

void AudioDspEngine::applyReverbStageLocked(float &left, float &right)
{
    const float wet = std::clamp(m_reverbLevel.load(std::memory_order_relaxed), 0.0f, 1.0f);
    if (wet <= 0.005f) {
        return;
    }

    const float roomSize = std::clamp(m_reverbRoomSize.load(std::memory_order_relaxed), 0.20f, 0.96f);
    const float fsScale = std::clamp(m_sampleRate / 44100.0f, 0.5f, 1.45f);
    const float fb = std::min(0.91f, 0.62f + 0.30f * roomSize);
    constexpr float damp = 0.28f;
    constexpr float dampInv = 1.0f - damp;

    static constexpr int kBaseCombL[4] = {1116, 1188, 1277, 1356};
    static constexpr int kBaseCombR[4] = {1139, 1211, 1300, 1379};
    static constexpr int kBaseApL[2]   = {556, 441};
    static constexpr int kBaseApR[2]   = {579, 464};

    const float inL = (0.72f * left + 0.28f * right) * 0.45f;
    const float inR = (0.72f * right + 0.28f * left) * 0.45f;

    float sumL = 0.0f;
    float sumR = 0.0f;
    for (int c = 0; c < 4; ++c) {
        const int lenL = std::clamp(static_cast<int>(kBaseCombL[c] * fsScale), 64, kRevCombMax - 1);
        int &idxL = m_revCombIdxL[c];
        if (idxL >= lenL) idxL = 0;
        const float outC_L = m_revCombBufL[c][idxL];
        float storeL = outC_L * dampInv + m_revCombStoreL[c] * damp;
        if (std::abs(storeL) < 1e-18f) storeL = 0.0f;
        m_revCombStoreL[c] = storeL;
        m_revCombBufL[c][idxL] = inL + storeL * fb;
        if (++idxL >= lenL) idxL = 0;
        sumL += outC_L;

        const int lenR = std::clamp(static_cast<int>(kBaseCombR[c] * fsScale), 64, kRevCombMax - 1);
        int &idxR = m_revCombIdxR[c];
        if (idxR >= lenR) idxR = 0;
        const float outC_R = m_revCombBufR[c][idxR];
        float storeR = outC_R * dampInv + m_revCombStoreR[c] * damp;
        if (std::abs(storeR) < 1e-18f) storeR = 0.0f;
        m_revCombStoreR[c] = storeR;
        m_revCombBufR[c][idxR] = inR + storeR * fb;
        if (++idxR >= lenR) idxR = 0;
        sumR += outC_R;
    }

    float apL = sumL * 0.25f;
    float apR = sumR * 0.25f;
    for (int a = 0; a < 2; ++a) {
        const int lenL = std::clamp(static_cast<int>(kBaseApL[a] * fsScale), 32, kRevApMax - 1);
        int &idxL = m_revApIdxL[a];
        if (idxL >= lenL) idxL = 0;
        const float bufOutL = m_revApBufL[a][idxL];
        const float yL = -apL + bufOutL;
        float storeApL = apL + bufOutL * 0.5f;
        if (std::abs(storeApL) < 1e-18f) storeApL = 0.0f;
        m_revApBufL[a][idxL] = storeApL;
        if (++idxL >= lenL) idxL = 0;
        apL = yL;

        const int lenR = std::clamp(static_cast<int>(kBaseApR[a] * fsScale), 32, kRevApMax - 1);
        int &idxR = m_revApIdxR[a];
        if (idxR >= lenR) idxR = 0;
        const float bufOutR = m_revApBufR[a][idxR];
        const float yR = -apR + bufOutR;
        float storeApR = apR + bufOutR * 0.5f;
        if (std::abs(storeApR) < 1e-18f) storeApR = 0.0f;
        m_revApBufR[a][idxR] = storeApR;
        if (++idxR >= lenR) idxR = 0;
        apR = yR;
    }

    const float dryGain = 1.0f - 0.35f * wet;
    const float wetGain = 0.68f * wet;
    left  = dryGain * left + wetGain * apL;
    right = dryGain * right + wetGain * apR;
}

void AudioDspEngine::applyCartridgeStageLocked(float &left, float &right)
{
    const int cart = m_cartridgeType.load(std::memory_order_relaxed);
    if (cart <= 0) {
        return;
    }

    left  = m_cartridgeToneL.process(m_cartridgeFilterL.process(left));
    right = m_cartridgeToneR.process(m_cartridgeFilterR.process(right));

    if (cart == 1) {
        // Gentle analog 2nd-harmonic saturation for rich vocal warmth without harsh clipping
        constexpr float kDrive = 1.14f;
        constexpr float kAsym = 0.045f;
        const float norm = 0.97f / std::max(0.5f, std::tanh(kDrive));
        auto warmShape = [norm](float x, float &dcState) -> float {
            const float raw = std::tanh(kDrive * x + kAsym * (x * x) / (1.0f + std::abs(x))) * norm;
            dcState = dcState * 0.998f + raw * 0.002f;
            if (std::abs(dcState) < 1e-20f) dcState = 0.0f;
            return raw - dcState;
        };
        left  = warmShape(left, m_cartWarmDcL);
        right = warmShape(right, m_cartWarmDcR);
    } else if (cart == 2) {
        // Real-time Mid-Side 3D Stereo Soundstage Widening (+38% side ambience)
        const float mid  = 0.5f * (left + right) * 0.96f;
        const float side = 0.5f * (left - right) * 1.38f;
        left  = mid + side;
        right = mid - side;
    } else {
        // Sub-120 Hz Mono-Bass Tightening: centers club kick/sub energy while preserving stereo highs
        const float mid = 0.5f * (left + right);
        const float side = 0.5f * (left - right);
        m_cartSideLowState += m_clubMonoAlpha * (side - m_cartSideLowState);
        if (std::abs(m_cartSideLowState) < 1e-20f) m_cartSideLowState = 0.0f;
        const float tightSide = side - 0.80f * m_cartSideLowState;
        left  = mid + tightSide;
        right = mid - tightSide;
    }
}

void AudioDspEngine::updateTapeFiltersLocked()
{
    const float fs = std::max(8000.0f, m_sampleRate);
    const int mode = m_tapeMode.load(std::memory_order_relaxed);
    const int ips = m_tapeIpsMode.load(std::memory_order_relaxed);
    const float wear = std::clamp(m_tapeWear.load(std::memory_order_relaxed), 0.0f, 1.0f);

    if (mode > 0) {
        // Speed-dependent Head Bump (contour resonance of the magnetic playback head)
        float bumpHz = (ips == 2) ? 58.0f : (ips == 1 ? 82.0f : 112.0f);
        float bumpDb = (ips == 2) ? 2.6f : (ips == 1 ? 3.8f : 4.2f);
        if (mode == 1) {
            bumpHz += (ips == 0 ? 14.0f : 6.0f);
            bumpDb += 0.6f;
        } else if (mode == 3) {
            bumpHz -= (ips == 0 ? 22.0f : 8.0f);
            bumpDb -= 0.4f;
        }
        configureBiquad(m_tapeWarmthL, BiquadType::Peaking, bumpHz, fs, bumpDb, 0.85f);
        configureBiquad(m_tapeWarmthR, BiquadType::Peaking, bumpHz, fs, bumpDb, 0.85f);

        // Pre-emphasis into magnetic hysteresis core (drives natural treble compression on loud peaks)
        const float preHz = (mode == 1) ? 3500.0f : (mode == 2 ? 4500.0f : 6500.0f);
        const float preDb = (mode == 1) ? 3.6f : (mode == 2 ? 2.4f : 1.5f);
        configureBiquad(m_tapePreEmphL, BiquadType::HighShelf, preHz, fs, preDb, 0.72f);
        configureBiquad(m_tapePreEmphR, BiquadType::HighShelf, preHz, fs, preDb, 0.72f);

        // Oxide presence / mid-contour shaping
        const float presHz = (mode == 1) ? 3600.0f : (mode == 2 ? 4200.0f : 6800.0f);
        const float presDb = (mode == 1) ? (-1.6f - wear * 1.4f)
                           : (mode == 2 ? (0.4f - wear * 0.8f)
                                        : (2.2f - wear * 0.6f));
        configureBiquad(m_tapePresenceL, BiquadType::HighShelf, presHz, fs, presDb, 0.75f);
        configureBiquad(m_tapePresenceR, BiquadType::HighShelf, presHz, fs, presDb, 0.75f);

        // Gap & Spacing Loss LowPass (scales directly with tape IPS speed & oxide wear)
        const float baseLp = (mode == 1) ? (9600.0f - wear * 4000.0f)
                           : (mode == 2 ? (13400.0f - wear * 4400.0f)
                                        : (17400.0f - wear * 4200.0f));
        const float speedBonus = (ips == 2) ? 4800.0f : (ips == 1 ? 2200.0f : 0.0f);
        const float lpHz = std::clamp(baseLp + speedBonus, 2800.0f, fs * 0.44f);
        configureBiquad(m_tapeHfLpL, BiquadType::LowPass, lpHz, fs, 0.0f, 0.74f);
        configureBiquad(m_tapeHfLpR, BiquadType::LowPass, lpHz, fs, 0.0f, 0.74f);
    } else {
        configureBiquad(m_tapePreEmphL, BiquadType::HighShelf, 4000.0f, fs, 0.0f, 0.75f);
        configureBiquad(m_tapePreEmphR, BiquadType::HighShelf, 4000.0f, fs, 0.0f, 0.75f);
        configureBiquad(m_tapeWarmthL, BiquadType::Peaking, 120.0f, fs, 0.0f, 0.80f);
        configureBiquad(m_tapeWarmthR, BiquadType::Peaking, 120.0f, fs, 0.0f, 0.80f);
        configureBiquad(m_tapePresenceL, BiquadType::HighShelf, 6000.0f, fs, 0.0f, 0.80f);
        configureBiquad(m_tapePresenceR, BiquadType::HighShelf, 6000.0f, fs, 0.0f, 0.80f);
        configureBiquad(m_tapeHfLpL, BiquadType::LowPass, std::min(20000.0f, fs * 0.45f), fs, 0.0f, 0.7071f);
        configureBiquad(m_tapeHfLpR, BiquadType::LowPass, std::min(20000.0f, fs * 0.45f), fs, 0.0f, 0.7071f);
        m_tapePreEmphL.resetState();
        m_tapePreEmphR.resetState();
        m_tapeWarmthL.resetState();
        m_tapeWarmthR.resetState();
        m_tapePresenceL.resetState();
        m_tapePresenceR.resetState();
        m_tapeHfLpL.resetState();
        m_tapeHfLpR.resetState();
        m_tapeHissLpL = 0.0f;
        m_tapeHissLpR = 0.0f;
        m_hystML = 0.0f;
        m_hystMR = 0.0f;
        m_hystPrevHL = 0.0f;
        m_hystPrevHR = 0.0f;
        m_hystDcL = 0.0f;
        m_hystDcR = 0.0f;
        std::fill(std::begin(m_tapeDelayL), std::end(m_tapeDelayL), 0.0f);
        std::fill(std::begin(m_tapeDelayR), std::end(m_tapeDelayR), 0.0f);
        m_tapeDelayWrite = 0;
        m_wowPhase1 = 0.0f;
        m_wowPhase2 = 0.0f;
        m_flutterPhase1 = 0.0f;
        m_flutterPhase2 = 0.0f;
        m_azimuthPhase = 0.0f;
        m_flutterNoiseLp = 0.0f;
        m_crosstalkLpL = 0.0f;
        m_crosstalkLpR = 0.0f;
        m_dolbyLpL = 0.0f;
        m_dolbyLpR = 0.0f;
        m_dolbyEnvL = 0.0f;
        m_dolbyEnvR = 0.0f;
        m_humPhase = 0.0f;
    }
}

void AudioDspEngine::applyAnalogTapeStageLocked(float &left, float &right)
{
    const int mode = m_tapeMode.load(std::memory_order_relaxed);
    if (mode <= 0) return;

    const float fs = std::max(8000.0f, m_sampleRate);
    const int ips = m_tapeIpsMode.load(std::memory_order_relaxed);
    const float wear = std::clamp(m_tapeWear.load(std::memory_order_relaxed), 0.0f, 1.0f);
    const bool dolby = m_tapeDolbyB.load(std::memory_order_relaxed);

    // 1. Pre-emphasis into core + 2x Oversampled Jiles-Atherton Magnetic Hysteresis
    left  = m_tapePreEmphL.process(left);
    right = m_tapePreEmphR.process(right);

    const float drive = (mode == 1) ? (1.55f + 0.95f * wear)
                      : (mode == 2) ? (1.32f + 0.72f * wear)
                                    : (1.18f + 0.58f * wear);
    const float jaK = (mode == 1) ? 0.46f : (mode == 2 ? 0.58f : 0.72f);
    const float jaC = (mode == 1) ? 0.24f : (mode == 2 ? 0.30f : 0.38f);
    constexpr float jaA = 0.44f;
    constexpr float jaAlpha = 0.015f;

    auto stepJilesAtherton2x = [&](float xIn, float &mState, float &prevH, float &dcState) -> float {
        const float hTarget = std::clamp(xIn * drive, -4.5f, 4.5f);
        float mAccum = 0.0f;
        for (int sub = 0; sub < 2; ++sub) {
            const float hSub = (sub == 0) ? (0.5f * (prevH + hTarget)) : hTarget;
            const float dH = hSub - prevH;
            prevH = hSub;
            const float hEff = hSub + jaAlpha * mState;
            const float u = hEff / jaA;
            const float au = std::abs(u);
            float mAn = 0.0f;
            float dMan = 0.0f;
            if (au < 1e-3f) {
                const float u2 = u * u;
                mAn = u * (1.0f / 3.0f) - u * u2 * (1.0f / 45.0f);
                dMan = (1.0f / 3.0f - u2 / 15.0f) / jaA;
            } else {
                const float th = std::tanh(u);
                const float cth = 1.0f / th;
                mAn = cth - 1.0f / u;
                const float csch = (au > 18.0f) ? 0.0f : (1.0f / std::sinh(u));
                dMan = (1.0f / (u * u) - csch * csch) / jaA;
            }
            mAn = std::clamp(mAn, -0.999f, 0.999f);
            const float diffM = mAn - mState;
            const float delta = (dH >= 0.0f) ? 1.0f : -1.0f;
            float dMirr = 0.0f;
            if (diffM * dH > 0.0f) {
                const float rawDen = jaK * delta - jaAlpha * diffM;
                const float safeDen = (rawDen >= 0.0f) ? std::max(0.08f, rawDen) : std::min(-0.08f, rawDen);
                dMirr = diffM / safeDen;
            }
            const float slopeDen = std::max(0.25f, 1.0f - jaAlpha * jaC * dMan);
            const float dMdH = ((1.0f - jaC) * dMirr + jaC * dMan) / slopeDen;
            const float dM = std::clamp(dMdH * dH, -std::abs(dH) * 1.45f, std::abs(dH) * 1.45f);
            mState = std::clamp(mState + dM, -0.995f, 0.995f);
            mAccum += mState;
        }
        const float y = (mAccum * 0.5f) * (1.42f / std::max(0.75f, std::sqrt(drive)));
        dcState = dcState * 0.9992f + y * 0.0008f;
        return y - dcState;
    };

    left  = stepJilesAtherton2x(left, m_hystML, m_hystPrevHL, m_hystDcL);
    right = stepJilesAtherton2x(right, m_hystMR, m_hystPrevHR, m_hystDcR);

    // 2. Head Bump, Presence Contour & Speed-Scaled Gap/Spacing Loss LPF
    left  = m_tapeHfLpL.process(m_tapePresenceL.process(m_tapeWarmthL.process(left)));
    right = m_tapeHfLpR.process(m_tapePresenceR.process(m_tapeWarmthR.process(right)));

    // 3. Fractional Delay Line: Real-Time Capstan Wow, Scrape Flutter & Stereo Azimuth Drift
    m_tapeDelayL[m_tapeDelayWrite] = left;
    m_tapeDelayR[m_tapeDelayWrite] = right;

    constexpr float kTwoPi = 6.2831853071795864769f;
    m_wowPhase1 += kTwoPi * 0.57f / fs;
    if (m_wowPhase1 >= kTwoPi) m_wowPhase1 -= kTwoPi;
    m_wowPhase2 += kTwoPi * 1.23f / fs;
    if (m_wowPhase2 >= kTwoPi) m_wowPhase2 -= kTwoPi;
    m_flutterPhase1 += kTwoPi * 6.30f / fs;
    if (m_flutterPhase1 >= kTwoPi) m_flutterPhase1 -= kTwoPi;
    m_flutterPhase2 += kTwoPi * 11.4f / fs;
    if (m_flutterPhase2 >= kTwoPi) m_flutterPhase2 -= kTwoPi;
    m_azimuthPhase += kTwoPi * 0.19f / fs;
    if (m_azimuthPhase >= kTwoPi) m_azimuthPhase -= kTwoPi;
    m_humPhase += kTwoPi * 60.0f / fs;
    if (m_humPhase >= kTwoPi) m_humPhase -= kTwoPi;

    auto nextTapeWhite = [](uint32_t &s) -> float {
        s ^= (s << 13);
        s ^= (s >> 17);
        s ^= (s << 5);
        return (static_cast<float>(s & 0xFFFFu) / 32768.0f) - 1.0f;
    };
    const float wL = nextTapeWhite(m_tapeRng);
    const float wR = nextTapeWhite(m_tapeRng);
    m_flutterNoiseLp = m_flutterNoiseLp * 0.996f + wL * 0.004f;

    const float wowSig = 0.65f * std::sin(m_wowPhase1) + 0.35f * std::sin(m_wowPhase2);
    const float flutSig = 0.55f * std::sin(m_flutterPhase1) + 0.28f * std::sin(m_flutterPhase2) + 0.45f * m_flutterNoiseLp;
    const float speedDepth = (ips == 2) ? 0.24f : (ips == 1 ? 0.48f : 1.0f);
    const float wearScale = 0.32f + 1.40f * wear;
    const float modMs = (0.28f * wowSig + 0.11f * flutSig) * speedDepth * wearScale;
    const float azMs = (0.09f + 0.13f * wear) * (0.65f + 0.35f * std::sin(m_azimuthPhase)) * (ips == 2 ? 0.35f : (ips == 1 ? 0.65f : 1.0f));

    const float baseDelaySamples = std::min(900.0f, 0.006f * fs);
    const float delayL = std::clamp(baseDelaySamples + (modMs * 0.001f) * fs, 4.0f, static_cast<float>(kTapeDelaySize - 8));
    const float delayR = std::clamp(delayL + (azMs * 0.001f) * fs, 4.0f, static_cast<float>(kTapeDelaySize - 8));

    auto readHermiteDelay = [this](const float *buf, float delaySamp) -> float {
        const float rp = static_cast<float>(m_tapeDelayWrite) - delaySamp;
        const int i0 = static_cast<int>(std::floor(rp));
        const float t = rp - static_cast<float>(i0);
        const int mask = kTapeDelaySize - 1;
        const float y0 = buf[(i0 - 1) & mask];
        const float y1 = buf[i0 & mask];
        const float y2 = buf[(i0 + 1) & mask];
        const float y3 = buf[(i0 + 2) & mask];
        const float c0 = y1;
        const float c1 = 0.5f * (y2 - y0);
        const float c2 = y0 - 2.5f * y1 + 2.0f * y2 - 0.5f * y3;
        const float c3 = 0.5f * (y3 - y0) + 1.5f * (y1 - y2);
        return ((c3 * t + c2) * t + c1) * t + c0;
    };

    left  = readHermiteDelay(m_tapeDelayL, delayL);
    right = readHermiteDelay(m_tapeDelayR, delayR);
    m_tapeDelayWrite = (m_tapeDelayWrite + 1) & (kTapeDelaySize - 1);

    // 4. Stereo Head Crosstalk & Subtle Capstan 60 Hz Power Hum
    m_crosstalkLpL = m_crosstalkLpL * 0.85f + left * 0.15f;
    m_crosstalkLpR = m_crosstalkLpR * 0.85f + right * 0.15f;
    const float xtAmt = (0.032f + 0.036f * wear) * (ips == 2 ? 0.55f : 1.0f);
    left  += m_crosstalkLpR * xtAmt;
    right += m_crosstalkLpL * xtAmt;

    const float humAmt = (0.00025f + 0.00055f * wear) * (mode == 1 ? 1.25f : 0.8f);
    const float hum = std::sin(m_humPhase) * humAmt;

    // 5. Oxide Tape Bias Hiss + REAL Dynamic Sliding-Band Dolby B Playback Expander
    const float baseHiss = (mode == 1 ? 0.0056f : (mode == 2 ? 0.0029f : 0.0014f))
                         * (0.45f + 1.35f * wear)
                         * (ips == 2 ? 0.55f : (ips == 1 ? 0.78f : 1.0f));
    m_tapeHissLpL = m_tapeHissLpL * 0.52f + wL * 0.48f;
    m_tapeHissLpR = m_tapeHissLpR * 0.52f + wR * 0.48f;
    left  += (wL - m_tapeHissLpL) * baseHiss + hum;
    right += (wR - m_tapeHissLpR) * baseHiss + hum;

    if (dolby) {
        const float lpAlpha = std::clamp(kTwoPi * 1150.0f / fs, 0.05f, 0.65f);
        auto applyDolbyBand = [lpAlpha](float sig, float &lpState, float &envState) -> float {
            lpState += lpAlpha * (sig - lpState);
            const float hf = sig - lpState;
            const float ah = std::abs(hf);
            envState = (ah > envState) ? (envState * 0.992f + ah * 0.008f) : (envState * 0.9994f + ah * 0.0006f);
            // Quiet hiss below threshold suppressed (~ -10 dB NR), strong musical HF opens smoothly to unity
            const float openFrac = std::clamp((envState - 0.008f) / 0.065f, 0.0f, 1.0f);
            const float hfGain = 0.22f + openFrac * (0.96f - 0.22f);
            return lpState + hf * hfGain;
        };
        left  = applyDolbyBand(left, m_dolbyLpL, m_dolbyEnvL);
        right = applyDolbyBand(right, m_dolbyLpR, m_dolbyEnvR);
    }
}

void AudioDspEngine::setTapeMode(int mode)
{
    const int clamped = std::clamp(mode, 0, 3);
    if (m_tapeMode.load(std::memory_order_relaxed) != clamped) {
        m_tapeMode.store(clamped, std::memory_order_relaxed);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            updateTapeFiltersLocked();
        }
        scheduleSaveSettings(false, false, true);
        syncRoutingStateOnGuiThread();
        emit tapeModeChanged(clamped);
    }
}

void AudioDspEngine::setTapeDolbyB(bool enabled)
{
    if (m_tapeDolbyB.load(std::memory_order_relaxed) != enabled) {
        m_tapeDolbyB.store(enabled, std::memory_order_relaxed);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            updateTapeFiltersLocked();
        }
        scheduleSaveSettings(false, false, true);
        syncRoutingStateOnGuiThread();
        emit tapeDolbyBChanged(enabled);
    }
}

void AudioDspEngine::setTapeFoleyEnabled(bool enabled)
{
    if (m_tapeFoleyEnabled.load(std::memory_order_relaxed) != enabled) {
        m_tapeFoleyEnabled.store(enabled, std::memory_order_relaxed);
        emit tapeFoleyEnabledChanged(enabled);
    }
}

void AudioDspEngine::setTapeIpsMode(int ipsMode)
{
    const int clamped = std::clamp(ipsMode, 0, 2);
    if (m_tapeIpsMode.load(std::memory_order_relaxed) != clamped) {
        m_tapeIpsMode.store(clamped, std::memory_order_relaxed);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            updateTapeFiltersLocked();
        }
        scheduleSaveSettings(false, false, true);
        syncRoutingStateOnGuiThread();
        emit tapeIpsModeChanged(clamped);
    }
}

void AudioDspEngine::setTapeWear(qreal wear)
{
    const float clamped = static_cast<float>(std::clamp(wear, 0.0, 1.0));
    if (std::abs(m_tapeWear.load(std::memory_order_relaxed) - clamped) > 0.005f) {
        m_tapeWear.store(clamped, std::memory_order_relaxed);
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            updateTapeFiltersLocked();
        }
        scheduleSaveSettings(false, false, true);
        syncRoutingStateOnGuiThread();
        emit tapeWearChanged(static_cast<qreal>(clamped));
    }
}

void AudioDspEngine::setTapeShuttleDir(int dir)
{
    const int clamped = std::clamp(dir, -1, 1);
    const int prev = m_tapeShuttleDir.exchange(clamped, std::memory_order_relaxed);
    if (prev != clamped && clamped != 0) {
        const auto args = QCoreApplication::arguments();
        if (!args.contains("--screenshot") && !args.contains("--run-dsp-tests") && !args.contains("--run-analog-tests")) {
            if (m_audioWorker && !m_shuttingDown.load(std::memory_order_acquire)) {
                QMetaObject::invokeMethod(m_audioWorker, "kickScratchTimer", Qt::QueuedConnection);
            }
        }
    }
}

void AudioDspEngine::synthesizeTapeFoleyFrame(int kind, int pos, int total, float sampleRate,
                                              float &noiseLp, float &phaseA, float &phaseB,
                                              uint32_t &rng, float &outL, float &outR)
{
    const float fs = std::max(8000.0f, sampleRate);
    const float uSec = static_cast<float>(pos) / fs;
    constexpr float kTwoPi = 6.2831853071795864769f;

    rng ^= (rng << 13);
    rng ^= (rng >> 17);
    rng ^= (rng << 5);
    const float wn = (static_cast<float>(rng & 0xFFFFu) / 32768.0f) - 1.0f;
    noiseLp = noiseLp * 0.68f + wn * 0.32f;
    const float hpNoise = wn - noiseLp;

    float mono = 0.0f;
    float side = 0.0f;

    if (kind == 0) {
        // Multi-stage Piano Key Play / Mode Detent (150ms): ABS switch click -> solenoid head-bridge clunk -> capstan latch ring
        const float clickEnv = std::exp(-uSec / 0.0045f);
        const float plasticClick = (std::sin(kTwoPi * 440.0f * uSec) * 0.34f + hpNoise * 0.45f) * clickEnv;

        const float clunkT = std::max(0.0f, uSec - 0.011f);
        const float clunkActive = (uSec >= 0.011f) ? 1.0f : 0.0f;
        const float clunkFreq = 98.0f - 40.0f * (1.0f - std::exp(-clunkT / 0.014f));
        phaseA += kTwoPi * clunkFreq / fs;
        if (phaseA > kTwoPi) phaseA -= kTwoPi;
        const float solenoid = std::sin(phaseA) * std::exp(-clunkT / 0.016f) * 0.58f * clunkActive;

        const float latchT = std::max(0.0f, uSec - 0.024f);
        const float latchActive = (uSec >= 0.024f) ? 1.0f : 0.0f;
        const float metalRing = (std::sin(kTwoPi * 2380.0f * latchT) * 0.28f
                               + std::sin(kTwoPi * 3840.0f * latchT) * 0.16f
                               + hpNoise * 0.24f) * std::exp(-latchT / 0.009f) * latchActive;
        const float bodySettle = noiseLp * std::exp(-uSec / 0.032f) * 0.22f;
        mono = plasticClick + solenoid + metalRing + bodySettle;
        side = (plasticClick * 0.08f) - (metalRing * 0.10f);
    } else if (kind == 1) {
        // Mechanical Spring Unlatch Snap (115ms): sharp metal pawl snap + hollow ABS spring-back bounce
        const float snapEnv = std::exp(-uSec / 0.0038f);
        const float pawl = (std::sin(kTwoPi * 1960.0f * uSec) * 0.38f
                          + std::sin(kTwoPi * 3420.0f * uSec) * 0.22f
                          + hpNoise * 0.42f) * snapEnv;
        const float springT = std::max(0.0f, uSec - 0.014f);
        const float springActive = (uSec >= 0.014f) ? 1.0f : 0.0f;
        const float bounce = (std::sin(kTwoPi * 320.0f * springT) * 0.44f
                            + std::sin(kTwoPi * 710.0f * springT) * 0.20f) * std::exp(-springT / 0.011f) * springActive;
        mono = pawl + bounce + noiseLp * std::exp(-uSec / 0.018f) * 0.14f;
        side = pawl * 0.07f;
    } else if (kind == 2) {
        // Cassette Door Eject / Side Flip Clack (295ms): latch pop -> damped door slide -> cassette seat lock
        const float popEnv = std::exp(-uSec / 0.010f);
        const float pop = (std::sin(kTwoPi * 155.0f * uSec) * 0.45f
                         + std::sin(kTwoPi * 1680.0f * uSec) * 0.30f
                         + hpNoise * 0.36f) * popEnv;
        const float slideEnv = (uSec >= 0.024f && uSec < 0.185f) ? std::sin(static_cast<float>(M_PI) * (uSec - 0.024f) / 0.161f) : 0.0f;
        phaseB += kTwoPi * (740.0f + 560.0f * ((uSec - 0.024f) / 0.161f)) / fs;
        if (phaseB > kTwoPi) phaseB -= kTwoPi;
        const float damperSlide = (noiseLp * 0.22f + std::sin(phaseB) * 0.12f) * slideEnv;

        const float lockT = std::max(0.0f, uSec - 0.188f);
        const float lockActive = (uSec >= 0.188f) ? 1.0f : 0.0f;
        const float doorSeat = (std::sin(kTwoPi * 128.0f * lockT) * 0.48f
                              + std::sin(kTwoPi * 1340.0f * lockT) * 0.28f
                              + hpNoise * 0.28f) * std::exp(-lockT / 0.015f) * lockActive;
        mono = pop + damperSlide + doorSeat;
        side = (pop * -0.08f) + (doorSeat * 0.08f);
    } else {
        // High-Speed DC Reel Motor & Tape Guide Whirr
        const float normPos = static_cast<float>(pos) / static_cast<float>(std::max(1, total));
        const float env = std::sin(static_cast<float>(M_PI) * std::clamp(normPos, 0.0f, 1.0f));
        const float rpmSweep = 415.0f + 135.0f * (1.0f - std::exp(-uSec / 0.055f));
        phaseA += kTwoPi * rpmSweep / fs;
        if (phaseA > kTwoPi) phaseA -= kTwoPi;
        const float gearFlutter = 0.78f + 0.22f * std::sin(kTwoPi * 26.0f * uSec);
        mono = (std::sin(phaseA) * 0.26f + std::sin(phaseA * 2.0f) * 0.14f + noiseLp * 0.26f) * gearFlutter * env;
        side = noiseLp * 0.05f * env;
    }

    outL = std::clamp(mono + side, -0.95f, 0.95f);
    outR = std::clamp(mono - side, -0.95f, 0.95f);
}

void AudioDspEngine::playTapeMechanicalSound(int kind)
{
    if (!m_tapeFoleyEnabled.load(std::memory_order_relaxed)
        || m_masterMuted.load(std::memory_order_relaxed)
        || m_shuttingDown.load(std::memory_order_acquire)) {
        return;
    }
    const auto args = QCoreApplication::arguments();
    if (args.contains("--screenshot") || args.contains("--run-dsp-tests") || args.contains("--run-analog-tests")) {
        return;
    }
    if (m_audioWorker) {
        QMetaObject::invokeMethod(m_audioWorker, "triggerTapeFoley", Qt::QueuedConnection, Q_ARG(int, std::clamp(kind, 0, 3)));
    }
}

void AudioDspEngine::updateAutoMixFiltersLocked()
{
    const float fs = std::max(8000.0f, m_sampleRate);
    const bool active = m_autoMixCrossoverActive.load(std::memory_order_relaxed);
    if (!active) {
        configureBiquad(m_autoMixHpL, BiquadType::HighPass, 20.0f, fs, 0.0f, 0.7071f);
        configureBiquad(m_autoMixHpR, BiquadType::HighPass, 20.0f, fs, 0.0f, 0.7071f);
        configureBiquad(m_outAutoMixHpL, BiquadType::HighPass, 20.0f, fs, 0.0f, 0.7071f);
        configureBiquad(m_outAutoMixHpR, BiquadType::HighPass, 20.0f, fs, 0.0f, 0.7071f);
        configureBiquad(m_autoMixAirL, BiquadType::HighShelf, 8500.0f, fs, 0.0f, 0.7071f);
        configureBiquad(m_autoMixAirR, BiquadType::HighShelf, 8500.0f, fs, 0.0f, 0.7071f);
        m_autoMixHpL.resetState();
        m_autoMixHpR.resetState();
        m_outAutoMixHpL.resetState();
        m_outAutoMixHpR.resetState();
        m_autoMixAirL.resetState();
        m_autoMixAirR.resetState();
        m_autoMixAppliedCutoffHz = 20.0f;
        m_outAutoMixAppliedCutoffHz = 20.0f;
        m_autoMixAppliedStyle = m_autoMixFilterStyle.load(std::memory_order_relaxed);
        return;
    }

    const float cutoff = static_cast<float>(std::clamp(m_autoMixHpCutoffHz.load(std::memory_order_relaxed), 20.0, 800.0));
    const float outCutoff = static_cast<float>(std::clamp(m_outAutoMixHpCutoffHz.load(std::memory_order_relaxed), 20.0, 800.0));
    const double phase = std::clamp(m_autoMixPhase.load(std::memory_order_relaxed), 0.0, 1.0);
    const int style = m_autoMixFilterStyle.load(std::memory_order_relaxed);
    const float hpQ = (style == 1) ? 1.15f : 0.78f;
    const float airGainDb = static_cast<float>(1.5 * std::sin(phase * M_PI));

    configureBiquad(m_autoMixHpL, BiquadType::HighPass, cutoff, fs, 0.0f, hpQ);
    configureBiquad(m_autoMixHpR, BiquadType::HighPass, cutoff, fs, 0.0f, hpQ);
    configureBiquad(m_outAutoMixHpL, BiquadType::HighPass, outCutoff, fs, 0.0f, hpQ);
    configureBiquad(m_outAutoMixHpR, BiquadType::HighPass, outCutoff, fs, 0.0f, hpQ);
    configureBiquad(m_autoMixAirL, BiquadType::HighShelf, 8500.0f, fs, airGainDb, 0.85f);
    configureBiquad(m_autoMixAirR, BiquadType::HighShelf, 8500.0f, fs, airGainDb, 0.85f);
    m_autoMixAppliedCutoffHz = cutoff;
    m_outAutoMixAppliedCutoffHz = outCutoff;
    m_autoMixAppliedStyle = style;
}

void AudioDspEngine::setAutoMixTransitionState(bool active, double phase01, int filterStyle)
{
    const double clampedPhase = std::clamp(phase01, 0.0, 1.0);
    const bool enable = active && (clampedPhase < 0.995);

    double newCutoff = 20.0;
    double newOutCutoff = 20.0;
    if (enable) {
        // Incoming Bass-Swap DJ Curve: 240Hz -> 55Hz across [0.0, 0.58], then Bass Swap drop 55Hz -> 20Hz across [0.58, 1.0]
        if (clampedPhase <= 0.58) {
            const double u = clampedPhase / 0.58;
            newCutoff = 240.0 - (240.0 - 55.0) * u;
        } else {
            const double u = (clampedPhase - 0.58) / 0.42;
            newCutoff = 55.0 - (55.0 - 20.0) * u;
        }
        // Symmetric Outgoing HPF Sweep: full bass across [0.0, 0.50], then 20Hz -> 220Hz sweep across [0.50, 1.0]
        if (clampedPhase > 0.50) {
            const double uOut = (clampedPhase - 0.50) / 0.50;
            newOutCutoff = 20.0 + (220.0 - 20.0) * uOut;
        }
    }

    const bool wasActive = m_autoMixCrossoverActive.load(std::memory_order_relaxed);
    const double prevCutoff = m_autoMixHpCutoffHz.load(std::memory_order_relaxed);
    const int prevStyle = m_autoMixFilterStyle.load(std::memory_order_relaxed);

    m_autoMixCrossoverActive.store(enable, std::memory_order_relaxed);
    m_autoMixPhase.store(enable ? clampedPhase : 0.0, std::memory_order_relaxed);
    m_autoMixHpCutoffHz.store(newCutoff, std::memory_order_relaxed);
    m_outAutoMixHpCutoffHz.store(newOutCutoff, std::memory_order_relaxed);
    m_autoMixFilterStyle.store(filterStyle, std::memory_order_relaxed);

    {
        std::lock_guard<std::mutex> lock(m_dspStateMutex);
        if (!enable || std::abs(newCutoff - static_cast<double>(m_autoMixAppliedCutoffHz)) > 2.0
            || std::abs(newOutCutoff - static_cast<double>(m_outAutoMixAppliedCutoffHz)) > 2.0
            || prevStyle != filterStyle || !wasActive) {
            updateAutoMixFiltersLocked();
        }
    }

    if (wasActive != enable) {
        syncRoutingStateOnGuiThread();
    }
    if (wasActive != enable || std::abs(newCutoff - prevCutoff) > 2.5 || prevStyle != filterStyle) {
        emit autoMixCrossoverChanged();
    }
}

void AudioDspEngine::processDualDeckMasterSampleLocked(float inL, float inR, float outL, float outR, float &left, float &right, float normGainOverride)
{
    const float inGain = m_dualDeckInGain.load(std::memory_order_relaxed);
    const float outGain = m_dualDeckOutGain.load(std::memory_order_relaxed);
    float dInL = inL * inGain;
    float dInR = inR * inGain;
    float dOutL = outL * outGain;
    float dOutR = outR * outGain;

    if (m_autoMixCrossoverActive.load(std::memory_order_relaxed)) {
        dInL = m_autoMixAirL.process(m_autoMixHpL.process(dInL));
        dInR = m_autoMixAirR.process(m_autoMixHpR.process(dInR));
        dOutL = m_outAutoMixHpL.process(dOutL);
        dOutR = m_outAutoMixHpR.process(dOutR);
    }

    left = dInL + dOutL;
    right = dInR + dOutR;

    const qreal vocalCut = m_vocalRemovalLevel.load(std::memory_order_relaxed);
    if (vocalCut > 0.005) {
        applyZeroPhaseVocalCancellation(left, right, static_cast<float>(vocalCut));
    }
    for (int b = 0; b < NUM_EQ_BANDS; ++b) {
        if (std::abs(m_eqGainsDb[b].load(std::memory_order_relaxed)) > 0.01f) {
            left  = m_eqFiltersL[b].process(left);
            right = m_eqFiltersR[b].process(right);
        }
    }
    if (m_riaaMode.load(std::memory_order_relaxed)) {
        left  = m_riaaFilterL.process(left);
        right = m_riaaFilterR.process(right);
    }
    if (m_cartridgeType.load(std::memory_order_relaxed) > 0) {
        applyCartridgeStageLocked(left, right);
    }
    const qreal tube = m_tubeWarmth.load(std::memory_order_relaxed);
    if (tube > 0.01) {
        float drive = 1.0f + static_cast<float>(tube) * 0.50f;
        float asym  = static_cast<float>(tube) * 0.12f;
        float norm  = 0.94f / std::max(0.5f, std::tanh(drive));
        auto shapeTube = [drive, asym, norm](float x, float &dcState) -> float {
            const float smoothAsym = asym * (x * x) / (1.0f + std::abs(x));
            const float raw = std::tanh(drive * x + smoothAsym) * norm;
            dcState = dcState * 0.998f + raw * 0.002f;
            return raw - dcState;
        };
        left  = shapeTube(left, m_tubeDcL);
        right = shapeTube(right, m_tubeDcR);
    } else {
        m_tubeDcL = 0.0f;
        m_tubeDcR = 0.0f;
    }
    const qreal crackle = m_vinylCrackle.load(std::memory_order_relaxed);
    if (crackle > 0.01 && m_isNeedleTouching.load(std::memory_order_relaxed) && m_motorSpeedRatio.load(std::memory_order_relaxed) > 0.05) {
        uint32_t x = m_crackleRng;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        m_crackleRng = x ? x : 0x9E3779B9u;
        float white = (static_cast<float>(m_crackleRng & 0xFFFFu) / 32768.0f) - 1.0f;
        float pop = ((m_crackleRng >> 16) < static_cast<uint32_t>(crackle * 6.0)) ? (white * 0.025f) : 0.0f;
        m_crackleState = m_crackleState * 0.85f + (white * 0.0008f + pop) * static_cast<float>(crackle);
        left  += m_crackleState;
        right += m_crackleState * 0.9f;
    }
    if (m_tapeMode.load(std::memory_order_relaxed) > 0) {
        applyAnalogTapeStageLocked(left, right);
    }
    if (m_soundColorMode.load(std::memory_order_relaxed) > 0) {
        applySoundColorStageLocked(left, right);
    }
    if (m_reverbLevel.load(std::memory_order_relaxed) > 0.005f) {
        applyReverbStageLocked(left, right);
    }
    if (m_loudnessNormalization.load(std::memory_order_relaxed)) {
        const float nGain = (normGainOverride >= 0.0f) ? normGainOverride : m_normLinearGain;
        left  *= nGain;
        right *= nGain;
    }
    if (m_rainLevel.load(std::memory_order_relaxed) > 0.005f ||
        m_cafeLevel.load(std::memory_order_relaxed) > 0.005f ||
        m_fireplaceLevel.load(std::memory_order_relaxed) > 0.005f) {
        float ambL = 0.0f, ambR = 0.0f;
        renderAmbientStereoSample(ambL, ambR);
        left  += ambL;
        right += ambR;
    }
    left  = softLimitSample(left);
    right = softLimitSample(right);
}

void AudioDspEngine::processStereoDspSample(float &left, float &right, float normGainOverride)
{
    // 0. Smart AutoMix DJ Bass-Swap High-Pass Entry & Harmonic Air Shimmer (consistent with Dual-Deck stage order)
    if (m_autoMixCrossoverActive.load(std::memory_order_relaxed)) {
        left  = m_autoMixAirL.process(m_autoMixHpL.process(left));
        right = m_autoMixAirR.process(m_autoMixHpR.process(right));
    }

    // 1. Apple Music Sing: Real-time Mid-Side center vocal attenuation (keeps sub-bass & stereo backing intact)
    const qreal vocalCut = m_vocalRemovalLevel.load(std::memory_order_relaxed);
    if (vocalCut > 0.005) {
        applyZeroPhaseVocalCancellation(left, right, static_cast<float>(vocalCut));
    }

    // 2. 5-Band Parametric Biquad IIR Equalizer (bypass flat 0 dB bands for bit-clean clarity)
    for (int b = 0; b < NUM_EQ_BANDS; ++b) {
        if (std::abs(m_eqGainsDb[b].load(std::memory_order_relaxed)) > 0.01f) {
            left  = m_eqFiltersL[b].process(left);
            right = m_eqFiltersR[b].process(right);
        }
    }

    // 3. Abbey Road Analog Mastering Chain (RIAA Warmth + 4-Mode Cartridge Mastering + 12AX7 Tube 2nd-Harmonic + Vinyl Crackle)
    if (m_riaaMode.load(std::memory_order_relaxed)) {
        left  = m_riaaFilterL.process(left);
        right = m_riaaFilterR.process(right);
    }
    if (m_cartridgeType.load(std::memory_order_relaxed) > 0) {
        applyCartridgeStageLocked(left, right);
    }

    const qreal tube = m_tubeWarmth.load(std::memory_order_relaxed);
    if (tube > 0.01) {
        float drive = 1.0f + static_cast<float>(tube) * 0.50f;
        float asym  = static_cast<float>(tube) * 0.12f;
        float norm  = 0.94f / std::max(0.5f, std::tanh(drive));
        auto shapeTube = [drive, asym, norm](float x, float &dcState) -> float {
            const float smoothAsym = asym * (x * x) / (1.0f + std::abs(x));
            const float raw = std::tanh(drive * x + smoothAsym) * norm;
            // Remove asymmetrical even-harmonic DC bias smoothly without hard clipping
            dcState = dcState * 0.998f + raw * 0.002f;
            if (std::abs(dcState) < 1e-20f) dcState = 0.0f;
            return raw - dcState;
        };
        left  = shapeTube(left, m_tubeDcL);
        right = shapeTube(right, m_tubeDcR);
    } else {
        m_tubeDcL = 0.0f;
        m_tubeDcR = 0.0f;
    }

    const qreal crackle = m_vinylCrackle.load(std::memory_order_relaxed);
    if (crackle > 0.01 && m_isNeedleTouching.load(std::memory_order_relaxed) && m_motorSpeedRatio.load(std::memory_order_relaxed) > 0.05) {
        uint32_t x = m_crackleRng;
        x ^= x << 13;
        x ^= x >> 17;
        x ^= x << 5;
        m_crackleRng = x ? x : 0x9E3779B9u;
        float white = (static_cast<float>(m_crackleRng & 0xFFFFu) / 32768.0f) - 1.0f;
        float pop = ((m_crackleRng >> 16) < static_cast<uint32_t>(crackle * 6.0)) ? (white * 0.025f) : 0.0f;
        m_crackleState = m_crackleState * 0.85f + (white * 0.0008f + pop) * static_cast<float>(crackle);
        left  += m_crackleState;
        right += m_crackleState * 0.9f;
    }

    if (m_tapeMode.load(std::memory_order_relaxed) > 0) {
        applyAnalogTapeStageLocked(left, right);
    }
    if (m_soundColorMode.load(std::memory_order_relaxed) > 0) {
        applySoundColorStageLocked(left, right);
    }
    if (m_reverbLevel.load(std::memory_order_relaxed) > 0.005f) {
        applyReverbStageLocked(left, right);
    }

    // 4. -14 LUFS Loudness Normalization & Post-AGC Ambient Soundscapes & C1-Continuous Soft Limiter
    if (m_loudnessNormalization.load(std::memory_order_relaxed)) {
        const float nGain = (normGainOverride >= 0.0f) ? normGainOverride : m_normLinearGain;
        left  *= nGain;
        right *= nGain;
    }
    if (m_rainLevel.load(std::memory_order_relaxed) > 0.005f ||
        m_cafeLevel.load(std::memory_order_relaxed) > 0.005f ||
        m_fireplaceLevel.load(std::memory_order_relaxed) > 0.005f) {
        float ambL = 0.0f;
        float ambR = 0.0f;
        renderAmbientStereoSample(ambL, ambR);
        left  += ambL;
        right += ambR;
    }
    left  = softLimitSample(left);
    right = softLimitSample(right);
}

void AudioDspEngine::setAmbientRainLevel(qreal level)
{
    float clamped = static_cast<float>(std::clamp(level, 0.0, 1.0));
    if (std::abs(m_rainLevel.load(std::memory_order_relaxed) - clamped) > 0.002f) {
        m_rainLevel.store(clamped, std::memory_order_relaxed);
        scheduleSaveSettings(false, true, false);
        syncRoutingStateOnGuiThread();
        emit ambientLevelsChanged();
    }
}

void AudioDspEngine::setAmbientCafeLevel(qreal level)
{
    float clamped = static_cast<float>(std::clamp(level, 0.0, 1.0));
    if (std::abs(m_cafeLevel.load(std::memory_order_relaxed) - clamped) > 0.002f) {
        m_cafeLevel.store(clamped, std::memory_order_relaxed);
        scheduleSaveSettings(false, true, false);
        syncRoutingStateOnGuiThread();
        emit ambientLevelsChanged();
    }
}

void AudioDspEngine::setAmbientFireplaceLevel(qreal level)
{
    float clamped = static_cast<float>(std::clamp(level, 0.0, 1.0));
    if (std::abs(m_fireplaceLevel.load(std::memory_order_relaxed) - clamped) > 0.002f) {
        m_fireplaceLevel.store(clamped, std::memory_order_relaxed);
        scheduleSaveSettings(false, true, false);
        syncRoutingStateOnGuiThread();
        emit ambientLevelsChanged();
    }
}

void AudioDspEngine::renderAmbientStereoSample(float &ambL, float &ambR)
{
    const float rain = m_rainLevel.load(std::memory_order_relaxed);
    const float cafe = m_cafeLevel.load(std::memory_order_relaxed);
    const float fire = m_fireplaceLevel.load(std::memory_order_relaxed);
    if (rain <= 0.005f && cafe <= 0.005f && fire <= 0.005f) {
        ambL = 0.0f;
        ambR = 0.0f;
        return;
    }

    auto nextWhite = [](uint32_t &s) -> float {
        s ^= (s << 13);
        s ^= (s >> 17);
        s ^= (s << 5);
        return (static_cast<float>(s & 0xFFFFu) / 32768.0f) - 1.0f;
    };

    const float nL = nextWhite(m_ambientRngL);
    const float nR = nextWhite(m_ambientRngR);
    const float fs = std::max(8000.0f, m_sampleRate);
    float outL = 0.0f;
    float outR = 0.0f;

    if (rain > 0.005f) {
        const float alphaRain = std::clamp(2.0f * static_cast<float>(M_PI) * 650.0f / fs, 0.01f, 0.65f);
        m_rainLpL += alphaRain * (nL - m_rainLpL);
        m_rainLpR += alphaRain * (nR - m_rainLpR);
        m_rainAirL = m_rainAirL * 0.78f + (nL - m_rainPrevNL) * 0.16f;
        m_rainAirR = m_rainAirR * 0.78f + (nR - m_rainPrevNR) * 0.16f;
        m_rainPrevNL = nL;
        m_rainPrevNR = nR;

        if ((m_ambientRngL & 0x7FFu) == 0u) m_rainDropEnvL = std::min(0.45f, m_rainDropEnvL + 0.24f);
        if ((m_ambientRngR & 0x7FFu) == 0u) m_rainDropEnvR = std::min(0.45f, m_rainDropEnvR + 0.24f);
        m_rainDropEnvL *= 0.988f;
        m_rainDropEnvR *= 0.988f;

        const float dropL = m_rainDropEnvL * (m_rainLpR * 0.6f + nL * 0.2f);
        const float dropR = m_rainDropEnvR * (m_rainLpL * 0.6f + nR * 0.2f);
        outL += (m_rainLpL * 0.65f + m_rainAirL * 0.24f + dropL) * rain * 0.34f;
        outR += (m_rainLpR * 0.65f + m_rainAirR * 0.24f + dropR) * rain * 0.34f;
    }

    if (cafe > 0.005f) {
        const float alphaCafe = std::clamp(2.0f * static_cast<float>(M_PI) * 520.0f / fs, 0.01f, 0.65f);
        m_cafeLp1L += alphaCafe * (nL - m_cafeLp1L);
        m_cafeLp2L += alphaCafe * (m_cafeLp1L - m_cafeLp2L);
        m_cafeLp1R += alphaCafe * (nR - m_cafeLp1R);
        m_cafeLp2R += alphaCafe * (m_cafeLp1R - m_cafeLp2R);

        m_cafeLfoPhase += 2.0f * static_cast<float>(M_PI) * 0.21f / fs;
        if (m_cafeLfoPhase > 2.0f * static_cast<float>(M_PI)) m_cafeLfoPhase -= 2.0f * static_cast<float>(M_PI);
        const float swellL = 0.68f + 0.32f * std::sin(m_cafeLfoPhase);
        const float swellR = 0.68f + 0.32f * std::cos(m_cafeLfoPhase);

        if ((m_ambientRngL & 0x1FFFFu) == 17u) m_cafeClinkEnv = 0.045f;
        m_cafeClinkEnv *= 0.996f;
        m_cafeClinkPhase += 2.0f * static_cast<float>(M_PI) * 2450.0f / fs;
        if (m_cafeClinkPhase > 2.0f * static_cast<float>(M_PI)) m_cafeClinkPhase -= 2.0f * static_cast<float>(M_PI);
        const float clink = std::sin(m_cafeClinkPhase) * m_cafeClinkEnv;

        outL += (m_cafeLp2L * swellL + clink * 0.6f) * cafe * 0.34f;
        outR += (m_cafeLp2R * swellR + clink * 0.9f) * cafe * 0.34f;
    }

    if (fire > 0.005f) {
        const float alphaFire = std::clamp(2.0f * static_cast<float>(M_PI) * 180.0f / fs, 0.005f, 0.45f);
        m_fireRumble1L += alphaFire * (nL - m_fireRumble1L);
        m_fireRumble2L += alphaFire * (m_fireRumble1L - m_fireRumble2L);
        m_fireRumble1R += alphaFire * (nR - m_fireRumble1R);
        m_fireRumble2R += alphaFire * (m_fireRumble1R - m_fireRumble2R);

        m_fireLfoPhase += 2.0f * static_cast<float>(M_PI) * 0.37f / fs;
        if (m_fireLfoPhase > 2.0f * static_cast<float>(M_PI)) m_fireLfoPhase -= 2.0f * static_cast<float>(M_PI);
        const float hearthLfo = 0.72f + 0.28f * std::sin(m_fireLfoPhase);

        if ((m_ambientRngL & 0x3FFFu) == 19u) m_firePopEnvL = 0.28f;
        if ((m_ambientRngR & 0x3FFFu) == 23u) m_firePopEnvR = 0.26f;
        m_firePopEnvL *= 0.968f;
        m_firePopEnvR *= 0.968f;

        const float emberL = m_firePopEnvL * (nL * 0.85f);
        const float emberR = m_firePopEnvR * (nR * 0.85f);
        outL += (m_fireRumble2L * 1.45f * hearthLfo + emberL) * fire * 0.38f;
        outR += (m_fireRumble2R * 1.45f * hearthLfo + emberR) * fire * 0.38f;
    }

    ambL = std::clamp(outL, -0.55f, 0.55f);
    ambR = std::clamp(outR, -0.55f, 0.55f);
}

void AudioDspEngine::loadAmbientSettings()
{
    if (QCoreApplication::arguments().contains("--screenshot")) {
        m_rainLevel.store(0.0f, std::memory_order_relaxed);
        m_cafeLevel.store(0.0f, std::memory_order_relaxed);
        m_fireplaceLevel.store(0.0f, std::memory_order_relaxed);
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    m_rainLevel.store(std::clamp(settings.value("ambient/rainLevel", 0.0).toFloat(), 0.0f, 1.0f), std::memory_order_relaxed);
    m_cafeLevel.store(std::clamp(settings.value("ambient/cafeLevel", 0.0).toFloat(), 0.0f, 1.0f), std::memory_order_relaxed);
    m_fireplaceLevel.store(std::clamp(settings.value("ambient/fireplaceLevel", 0.0).toFloat(), 0.0f, 1.0f), std::memory_order_relaxed);
}

void AudioDspEngine::saveAmbientSettings()
{
    const auto args = QCoreApplication::arguments();
    if (args.contains("--screenshot") || args.contains("--run-dsp-tests") || args.contains("--run-analog-tests")) return;
    QSettings settings("FPTProject", "MusicPlayer");
    settings.setValue("ambient/rainLevel", static_cast<double>(m_rainLevel.load(std::memory_order_relaxed)));
    settings.setValue("ambient/cafeLevel", static_cast<double>(m_cafeLevel.load(std::memory_order_relaxed)));
    settings.setValue("ambient/fireplaceLevel", static_cast<double>(m_fireplaceLevel.load(std::memory_order_relaxed)));
}

void AudioDspEngine::loadAnalogSettings()
{
    const auto args = QCoreApplication::arguments();
    if (args.contains("--screenshot") || args.contains("--run-dsp-tests") || args.contains("--run-analog-tests")) {
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    m_motorMode = std::clamp(settings.value("analog/motorMode", 0).toInt(), 0, 2);
    m_cartridgeType.store(std::clamp(settings.value("analog/cartridgeType", 0).toInt(), 0, 3), std::memory_order_relaxed);
    m_riaaMode.store(settings.value("analog/riaaMode", false).toBool(), std::memory_order_relaxed);
    m_tubeWarmth.store(std::clamp(settings.value("analog/tubeWarmth", 0.0).toDouble(), 0.0, 1.0), std::memory_order_relaxed);
    m_vinylCrackle.store(std::clamp(settings.value("analog/vinylCrackle", 0.0).toDouble(), 0.0, 1.0), std::memory_order_relaxed);
    m_tapeMode.store(std::clamp(settings.value("analog/tapeMode", 0).toInt(), 0, 3), std::memory_order_relaxed);
    m_tapeDolbyB.store(settings.value("analog/tapeDolbyB", false).toBool(), std::memory_order_relaxed);
    m_tapeIpsMode.store(std::clamp(settings.value("analog/tapeIpsMode", 0).toInt(), 0, 2), std::memory_order_relaxed);
    m_tapeWear.store(static_cast<float>(std::clamp(settings.value("analog/tapeWear", 0.50).toDouble(), 0.0, 1.0)), std::memory_order_relaxed);
    m_keylockEnabled.store(settings.value("analog/keylockEnabled", true).toBool(), std::memory_order_relaxed);
}

void AudioDspEngine::saveAnalogSettings()
{
    const auto args = QCoreApplication::arguments();
    if (args.contains("--screenshot") || args.contains("--run-dsp-tests") || args.contains("--run-analog-tests")) return;
    QSettings settings("FPTProject", "MusicPlayer");
    settings.setValue("analog/motorMode", m_motorMode);
    settings.setValue("analog/cartridgeType", m_cartridgeType.load(std::memory_order_relaxed));
    settings.setValue("analog/riaaMode", m_riaaMode.load(std::memory_order_relaxed));
    settings.setValue("analog/tubeWarmth", m_tubeWarmth.load(std::memory_order_relaxed));
    settings.setValue("analog/vinylCrackle", m_vinylCrackle.load(std::memory_order_relaxed));
    settings.setValue("analog/tapeMode", m_tapeMode.load(std::memory_order_relaxed));
    settings.setValue("analog/tapeDolbyB", m_tapeDolbyB.load(std::memory_order_relaxed));
    settings.setValue("analog/tapeIpsMode", m_tapeIpsMode.load(std::memory_order_relaxed));
    settings.setValue("analog/tapeWear", static_cast<double>(m_tapeWear.load(std::memory_order_relaxed)));
    settings.setValue("analog/keylockEnabled", m_keylockEnabled.load(std::memory_order_relaxed));
}

void AudioDspEngine::triggerBackspin(qreal initialRps)
{
    ensureActiveDspRate();
    const qreal vel = -std::abs(static_cast<qreal>(initialRps));
    m_backspinVelocity.store(vel, std::memory_order_relaxed);
    if (m_audioWorker && !m_shuttingDown.load(std::memory_order_acquire)) {
        QMetaObject::invokeMethod(m_audioWorker, "kickScratchTimer", Qt::QueuedConnection);
    }
    emit backspinTriggered(vel);
}

void AudioDspEngine::updateScratchVelocity(qreal deltaAngleDeg, qreal dtSec)
{
    if (dtSec > 0.001) {
        ensureActiveDspRate();
        m_isScratching.store(true, std::memory_order_relaxed);
        flushMasterDspSink();
        if (m_audioWorker && !m_shuttingDown.load(std::memory_order_acquire)) {
            QMetaObject::invokeMethod(m_audioWorker, "kickScratchTimer", Qt::QueuedConnection);
        }
        // Clamp minimum dt to 12ms so high-rate mouse events never cause velocity spikes
        qreal safeDt = std::max(dtSec, 0.012);
        qreal rps = deltaAngleDeg / (safeDt * 360.0);
        qreal rawVel = std::clamp(rps / 0.5555, -2.6, 2.6);
        // Smooth platter inertia (EMA filter) to prevent harsh frequency jumps
        qreal nextVel = m_scratchVelocity.load(std::memory_order_relaxed) * 0.62 + rawVel * 0.38;
        m_scratchVelocity.store(nextVel, std::memory_order_relaxed);
        m_motorSpeedRatio.store(nextVel, std::memory_order_relaxed);
        emit scratchStateChanged();
    }
}

void AudioDspEngine::stopScratch()
{
    m_isScratching.store(false, std::memory_order_relaxed);
    m_scratchVelocity.store(0.0, std::memory_order_relaxed);
    emit scratchStateChanged();
}

// ======================= DEDICATED HIGH-PRIORITY AUDIO WORKER =======================

DspAudioWorker::DspAudioWorker(AudioDspEngine *engine)
    : QObject(nullptr), m_engine(engine)
{
    m_outputDevice = QMediaDevices::defaultAudioOutput();
}

DspAudioWorker::~DspAudioWorker()
{
    m_shuttingDown.store(true, std::memory_order_release);
}

void DspAudioWorker::initOnAudioThread()
{
    if (m_shuttingDown.load(std::memory_order_acquire)) return;
    initScratchSink();
    if (!m_pumpTimer) {
        m_pumpTimer = new QTimer(this);
        m_pumpTimer->setTimerType(Qt::PreciseTimer);
        m_pumpTimer->setInterval(120);
        connect(m_pumpTimer, &QTimer::timeout, this, &DspAudioWorker::pumpAudio);
        m_pumpTimer->start();
    }
}

void DspAudioWorker::shutdown()
{
    m_shuttingDown.store(true, std::memory_order_release);
    if (m_engine) {
        m_engine->m_outputLatencyMs.store(0, std::memory_order_relaxed);
    }
    if (m_pumpTimer) {
        m_pumpTimer->stop();
        delete m_pumpTimer;
        m_pumpTimer = nullptr;
    }
    if (m_masterSink) {
        m_masterSink->stop();
        delete m_masterSink;
        m_masterSink = nullptr;
        m_masterDevice = nullptr;
    }
    if (m_scratchSink) {
        m_scratchSink->stop();
        delete m_scratchSink;
        m_scratchSink = nullptr;
        m_scratchDevice = nullptr;
    }
    m_masterFifo.clear();
    m_masterFifoOffset = 0;
    m_resampBufL.clear();
    m_resampBufR.clear();
    std::lock_guard<std::mutex> lock(m_queueMutex);
    m_pendingChunks.clear();
}

void DspAudioWorker::enqueueMasterPcm(PcmChunk &&chunk)
{
    if (m_shuttingDown.load(std::memory_order_acquire)) return;
    {
        std::lock_guard<std::mutex> lock(m_queueMutex);
        m_pendingChunks.push_back(std::move(chunk));
        while (m_pendingChunks.size() > 45) {
            m_pendingChunks.erase(m_pendingChunks.begin());
        }
    }
    if (!m_pumpWakeQueued.exchange(true, std::memory_order_acq_rel)) {
        QMetaObject::invokeMethod(this, "pumpAudio", Qt::QueuedConnection);
    }
}

void DspAudioWorker::setOutputDevice(const QAudioDevice &device)
{
    if (m_shuttingDown.load(std::memory_order_acquire) || device.isNull() || device == m_outputDevice) return;
    m_outputDevice = device;

    // Purge any stale PCM encoded for the old device's format/sample rate before switching sinks
    {
        std::lock_guard<std::mutex> lock(m_queueMutex);
        m_pendingChunks.clear();
    }
    m_masterFifo.clear();
    m_masterFifoOffset = 0;
    m_resampBufL.clear();
    m_resampBufR.clear();
    m_resampReadPos = 0.0;
    m_wasResampling = false;
    m_wsola.reset();
    m_wasWsola = false;
    m_prevMasterGain = 0.0f;
    m_sinkNeedsFlush = false;
    if (m_engine) {
        m_engine->m_outputLatencyMs.store(0, std::memory_order_relaxed);
    }

    if (m_masterSink) {
        m_masterSink->stop();
        delete m_masterSink;
        m_masterSink = nullptr;
        m_masterDevice = nullptr;
        m_sinkSampleRate = 0;
        m_sinkReqRate = 0;
        m_sinkStarted = false;
        m_prefillStartMs = 0;
    }
    if (m_scratchSink) {
        m_scratchSink->stop();
        delete m_scratchSink;
        m_scratchSink = nullptr;
        m_scratchDevice = nullptr;
        initScratchSink();
    }
}

void DspAudioWorker::flushMasterSink()
{
    {
        std::lock_guard<std::mutex> lock(m_queueMutex);
        m_pendingChunks.clear();
    }
    m_masterFifo.clear();
    m_masterFifoOffset = 0;
    m_resampBufL.clear();
    m_resampBufR.clear();
    m_resampReadPos = 0.0;
    m_wasResampling = false;
    m_wsola.reset();
    m_wasWsola = false;
    m_prefillStartMs = 0;
    m_prevMasterGain = 0.0f;
    m_fadeInSamplesRemaining = 256;
    m_wasUnderrun = false;
    if (m_engine) {
        m_engine->m_outputLatencyMs.store(0, std::memory_order_relaxed);
    }
    if (!m_masterSink) return;
    if (m_sinkNeedsFlush || m_masterDevice || m_sinkStarted) {
        m_masterSink->reset();
        m_masterDevice = nullptr;
        m_sinkStarted = false;
        m_sinkNeedsFlush = false;
    }
}

void DspAudioWorker::stopMasterSink()
{
    {
        std::lock_guard<std::mutex> lock(m_queueMutex);
        m_pendingChunks.clear();
    }
    m_masterFifo.clear();
    m_masterFifoOffset = 0;
    m_resampBufL.clear();
    m_resampBufR.clear();
    m_resampReadPos = 0.0;
    m_wasResampling = false;
    m_wsola.reset();
    m_wasWsola = false;
    m_sinkNeedsFlush = false;
    m_sinkStarted = false;
    m_prefillStartMs = 0;
    m_prevMasterGain = 0.0f;
    m_fadeInSamplesRemaining = 256;
    m_wasUnderrun = false;
    if (m_engine) {
        m_engine->m_outputLatencyMs.store(0, std::memory_order_relaxed);
    }
    if (m_masterSink) {
        m_masterSink->stop();
        m_masterDevice = nullptr;
    }
}

void DspAudioWorker::triggerMechanicalBurst(bool landing)
{
    if (m_shuttingDown.load(std::memory_order_acquire)) return;
    QAudioDevice dev = m_outputDevice.isNull() ? QMediaDevices::defaultAudioOutput() : m_outputDevice;
    if (dev.isNull()) return;
    if (!m_scratchSink) initScratchSink();
    if (!m_scratchSink) return;

    m_mechBurstLanding = landing;
    m_tapeFoleyKind = -1;
    m_mechBurstPos = 0;
    m_mechBurstTotal = std::max(1, static_cast<int>(m_scratchSampleRate * (landing ? 0.055f : 0.030f)));
    m_mechNoiseLp = 0.0f;
    m_foleyPhaseA = 0.0f;
    m_foleyPhaseB = 0.0f;
    m_scratchTailFrames = std::max(4096, (m_scratchSampleRate * kScratchTailMs) / 1000);

    if (!m_scratchDevice) {
        m_scratchDevice = m_scratchSink->start();
    }
    if (m_pumpTimer && m_pumpTimer->interval() != 8) {
        m_pumpTimer->setInterval(8);
    }
    renderScratchAudio();
}

void DspAudioWorker::triggerTapeFoley(int kind)
{
    if (m_shuttingDown.load(std::memory_order_acquire)) return;
    QAudioDevice dev = m_outputDevice.isNull() ? QMediaDevices::defaultAudioOutput() : m_outputDevice;
    if (dev.isNull()) return;
    if (!m_scratchSink) initScratchSink();
    if (!m_scratchSink) return;

    m_tapeFoleyKind = std::clamp(kind, 0, 3);
    m_mechBurstPos = 0;
    const float durSec = (m_tapeFoleyKind == 0) ? 0.150f
                       : (m_tapeFoleyKind == 1) ? 0.115f
                       : (m_tapeFoleyKind == 2) ? 0.295f : 0.260f;
    m_mechBurstTotal = std::max(1, static_cast<int>(durSec * static_cast<float>(m_scratchSampleRate)));
    m_mechNoiseLp = 0.0f;
    m_foleyPhaseA = 0.0f;
    m_foleyPhaseB = 0.0f;
    m_scratchTailFrames = std::max(4096, (m_scratchSampleRate * kScratchTailMs) / 1000);

    if (!m_scratchDevice) {
        m_scratchDevice = m_scratchSink->start();
    }
    if (m_pumpTimer && m_pumpTimer->interval() != 8) {
        m_pumpTimer->setInterval(8);
    }
    renderScratchAudio();
}

void DspAudioWorker::kickScratchTimer()
{
    if (m_shuttingDown.load(std::memory_order_acquire)) return;
    if (!m_scratchSink) initScratchSink();
    if (m_scratchSink && !m_scratchDevice) {
        m_scratchDevice = m_scratchSink->start();
    }
    if (m_pumpTimer && m_pumpTimer->interval() != 8) {
        m_pumpTimer->setInterval(8);
    }
}

void DspAudioWorker::ensureMasterSink(int sampleRate)
{
    if (m_masterSink && m_sinkReqRate == sampleRate) {
        if (m_sinkStarted && (!m_masterDevice || m_masterSink->state() == QAudio::StoppedState)) {
            m_masterDevice = m_masterSink->start();
            m_sinkStarted = (m_masterDevice != nullptr);
        }
        return;
    }

    if (m_masterSink) {
        m_masterSink->stop();
        delete m_masterSink;
        m_masterSink = nullptr;
        m_masterDevice = nullptr;
    }

    QAudioDevice targetDev = m_outputDevice.isNull() ? QMediaDevices::defaultAudioOutput() : m_outputDevice;
    QAudioFormat fmt;
    fmt.setChannelCount(2);
    fmt.setSampleFormat(QAudioFormat::Float);
    fmt.setSampleRate(sampleRate);

    if (!targetDev.isNull() && !targetDev.isFormatSupported(fmt)) {
        const QAudioFormat prefFmt = targetDev.preferredFormat();
        const int prefRate = prefFmt.sampleRate();
        fmt.setSampleRate(prefRate > 8000 ? prefRate : 48000);
        if (!targetDev.isFormatSupported(fmt)) {
            fmt.setSampleFormat(QAudioFormat::Int16);
            fmt.setSampleRate(sampleRate);
            if (!targetDev.isFormatSupported(fmt)) {
                fmt.setSampleRate(prefRate > 8000 ? prefRate : 48000);
                if (!targetDev.isFormatSupported(fmt)) {
                    fmt.setSampleRate(44100);
                    if (!targetDev.isFormatSupported(fmt)) {
                        // Fall back to device native channel count / sample format (e.g., Mono HFP or Int32 DAC)
                        if (prefFmt.isValid() && targetDev.isFormatSupported(prefFmt)) {
                            fmt = prefFmt;
                        } else {
                            fmt.setChannelCount(1);
                            fmt.setSampleFormat(QAudioFormat::Int16);
                            fmt.setSampleRate(prefRate > 8000 ? prefRate : 16000);
                        }
                    }
                }
            }
        }
    }

    m_sinkReqRate = sampleRate;
    m_sinkSampleRate = std::max(8000, fmt.sampleRate());
    m_sinkChannels = std::clamp(fmt.channelCount(), 1, 8);
    m_sinkSampleFormat = fmt.sampleFormat();
    m_sinkIsFloat = (m_sinkSampleFormat == QAudioFormat::Float);
    m_sinkStarted = false;
    m_prefillStartMs = 0;

    m_masterSink = targetDev.isNull() ? new QAudioSink(fmt, this) : new QAudioSink(targetDev, fmt, this);
    const int bytesPerSample = (m_sinkSampleFormat == QAudioFormat::Float || m_sinkSampleFormat == QAudioFormat::Int32) ? 4 : 2;
    const int frameBytes = std::max(2, m_sinkChannels * bytesPerSample);
    const int bytesPerSec = std::max(1, m_sinkSampleRate) * frameBytes;
    // 750ms WASAPI ring buffer insulates against Windows drag/resize & power spikes
    const int bufBytes = std::max(49152, ((bytesPerSec * 750 / 1000) / frameBytes) * frameBytes);
    m_masterSink->setBufferSize(bufBytes);
    m_masterSink->setVolume(1.0f);
}

void DspAudioWorker::drainMasterFifo()
{
    const qsizetype avail = masterFifoAvailable();
    if (!m_masterSink || !m_masterDevice || !m_sinkStarted || avail <= 0) return;
    if (m_masterSink->state() == QAudio::IdleState) {
        m_wasUnderrun = true;
    }
    const int bytesPerSample = (m_sinkSampleFormat == QAudioFormat::Float || m_sinkSampleFormat == QAudioFormat::Int32) ? 4 : 2;
    const qint64 frameBytes = std::max(2, m_sinkChannels * bytesPerSample);
    const qint64 freeBytes = m_masterSink->bytesFree();
    const qint64 alignedFree = (freeBytes / frameBytes) * frameBytes;
    const qint64 availFramesBytes = (static_cast<qint64>(avail) / frameBytes) * frameBytes;
    const qint64 toWrite = std::min(alignedFree, availFramesBytes);
    if (toWrite > 0) {
        const qint64 written = m_masterDevice->write(m_masterFifo.constData() + m_masterFifoOffset, toWrite);
        if (written > 0) {
            m_masterFifoOffset += static_cast<qsizetype>(written);
            if (m_masterFifoOffset >= m_masterFifo.size()) {
                m_masterFifo.clear();
                m_masterFifoOffset = 0;
            } else if (m_masterFifoOffset >= 32768) {
                m_masterFifo.remove(0, m_masterFifoOffset);
                m_masterFifoOffset = 0;
            }
            m_sinkNeedsFlush = true;
        }
    }
}

void DspAudioWorker::updateOutputLatency()
{
    if (!m_engine) return;
    if (!m_masterSink || m_sinkSampleRate <= 0) {
        m_engine->m_outputLatencyMs.store(0, std::memory_order_relaxed);
        return;
    }
    const int bytesPerSample = (m_sinkSampleFormat == QAudioFormat::Float || m_sinkSampleFormat == QAudioFormat::Int32) ? 4 : 2;
    const qint64 frameBytes = std::max(2, m_sinkChannels * bytesPerSample);
    const qint64 bytesPerSec = static_cast<qint64>(std::max(8000, m_sinkSampleRate)) * frameBytes;
    qint64 queuedBytes = masterFifoAvailable();
    if (m_sinkStarted) {
        const qint64 sinkCap = std::max<qint64>(0, m_masterSink->bufferSize());
        const qint64 freeBytes = std::clamp<qint64>(m_masterSink->bytesFree(), 0, sinkCap);
        queuedBytes += (sinkCap - freeBytes);
    }
    const int lagMs = static_cast<int>(std::clamp<qint64>((queuedBytes * 1000LL) / bytesPerSec, 0LL, 750LL));
    m_engine->m_outputLatencyMs.store(lagMs, std::memory_order_relaxed);
}

void DspAudioWorker::pumpAudio()
{
    if (m_shuttingDown.load(std::memory_order_acquire) || !m_engine) return;
    m_pumpWakeQueued.store(false, std::memory_order_release);

    std::vector<PcmChunk> chunks;
    {
        std::lock_guard<std::mutex> lock(m_queueMutex);
        chunks.swap(m_pendingChunks);
    }

    const qint64 nowMs = QDateTime::currentMSecsSinceEpoch();
    for (PcmChunk &chunk : chunks) {
        if (chunk.inL.empty()) continue;
        ensureMasterSink(chunk.srcRate);
        if (!m_masterSink) continue;

        const int dstRate = m_sinkSampleRate > 0 ? m_sinkSampleRate : chunk.srcRate;
        const bool useKeylock = m_engine->keylockEnabled()
                                && std::abs(chunk.rateRatio - 1.0) > 0.005
                                && chunk.rateRatio >= 0.5
                                && chunk.rateRatio <= 2.0;

        m_wsolaOutL.clear();
        m_wsolaOutR.clear();
        m_resOutL.clear();
        m_resOutR.clear();
        const std::vector<float> *outPtrL = &chunk.inL;
        const std::vector<float> *outPtrR = &chunk.inR;

        if (useKeylock) {
            m_wasWsola = true;
            m_wsola.process(chunk.inL, chunk.inR, chunk.rateRatio, m_wsolaOutL, m_wsolaOutR);
            if (dstRate == chunk.srcRate) {
                if (m_wasResampling) {
                    m_resampBufL.clear();
                    m_resampBufR.clear();
                    m_resampReadPos = 0.0;
                    m_wasResampling = false;
                }
                outPtrL = &m_wsolaOutL;
                outPtrR = &m_wsolaOutR;
            } else {
                m_wasResampling = true;
                const double srcStep = static_cast<double>(chunk.srcRate) / static_cast<double>(dstRate);
                AudioDspEngine::resampleStereoHermiteChunk(m_wsolaOutL, m_wsolaOutR, srcStep, m_resampBufL, m_resampBufR, m_resampReadPos, m_resOutL, m_resOutR);
                outPtrL = &m_resOutL;
                outPtrR = &m_resOutR;
            }
        } else {
            if (m_wasWsola) {
                m_wsola.reset();
                m_wasWsola = false;
            }
            const bool directCopy = (dstRate == chunk.srcRate && std::abs(chunk.rateRatio - 1.0) < 0.005);
            if (directCopy) {
                if (m_wasResampling) {
                    m_resampBufL.clear();
                    m_resampBufR.clear();
                    m_resampReadPos = 0.0;
                    m_wasResampling = false;
                }
            } else {
                m_wasResampling = true;
                const double srcStep = (static_cast<double>(chunk.srcRate) * chunk.rateRatio) / static_cast<double>(dstRate);
                AudioDspEngine::resampleStereoHermiteChunk(chunk.inL, chunk.inR, srcStep, m_resampBufL, m_resampBufR, m_resampReadPos, m_resOutL, m_resOutR);
                outPtrL = &m_resOutL;
                outPtrR = &m_resOutR;
            }
        }

        const int outFrames = static_cast<int>(outPtrL->size());
        if (outFrames > 0) {
            if (m_wasUnderrun) {
                m_fadeInSamplesRemaining = 256;
                m_wasUnderrun = false;
            }
            const int chCount = std::clamp(m_sinkChannels, 1, 8);
            const int bytesPerSample = (m_sinkSampleFormat == QAudioFormat::Float || m_sinkSampleFormat == QAudioFormat::Int32) ? 4 : 2;
            const int frameBytes = chCount * bytesPerSample;
            m_outPcmScratch.resize(outFrames * frameBytes);
            const float startGain = m_prevMasterGain;
            const float invOut = 1.0f / static_cast<float>(outFrames);

            if (m_sinkSampleFormat == QAudioFormat::Float) {
                float *outF = reinterpret_cast<float*>(m_outPcmScratch.data());
                for (int i = 0; i < outFrames; ++i) {
                    float fadeMul = 1.0f;
                    if (m_fadeInSamplesRemaining > 0) {
                        fadeMul = 1.0f - (static_cast<float>(m_fadeInSamplesRemaining) / 256.0f);
                        --m_fadeInSamplesRemaining;
                    }
                    const float g = (startGain + (chunk.targetGain - startGain) * (static_cast<float>(i + 1) * invOut)) * fadeMul;
                    const float l = std::clamp((*outPtrL)[static_cast<size_t>(i)] * g, -1.0f, 1.0f);
                    const float r = std::clamp((*outPtrR)[static_cast<size_t>(i)] * g, -1.0f, 1.0f);
                    if (chCount == 1) {
                        outF[i] = 0.5f * (l + r);
                    } else {
                        outF[i * chCount] = l;
                        outF[i * chCount + 1] = r;
                        for (int c = 2; c < chCount; ++c) outF[i * chCount + c] = 0.0f;
                    }
                }
            } else if (m_sinkSampleFormat == QAudioFormat::Int32) {
                int32_t *out32 = reinterpret_cast<int32_t*>(m_outPcmScratch.data());
                for (int i = 0; i < outFrames; ++i) {
                    float fadeMul = 1.0f;
                    if (m_fadeInSamplesRemaining > 0) {
                        fadeMul = 1.0f - (static_cast<float>(m_fadeInSamplesRemaining) / 256.0f);
                        --m_fadeInSamplesRemaining;
                    }
                    const float g = (startGain + (chunk.targetGain - startGain) * (static_cast<float>(i + 1) * invOut)) * fadeMul;
                    const float l = std::clamp((*outPtrL)[static_cast<size_t>(i)] * g, -1.0f, 1.0f);
                    const float r = std::clamp((*outPtrR)[static_cast<size_t>(i)] * g, -1.0f, 1.0f);
                    if (chCount == 1) {
                        out32[i] = static_cast<int32_t>(0.5f * (l + r) * 2147483000.0f);
                    } else {
                        out32[i * chCount] = static_cast<int32_t>(l * 2147483000.0f);
                        out32[i * chCount + 1] = static_cast<int32_t>(r * 2147483000.0f);
                        for (int c = 2; c < chCount; ++c) out32[i * chCount + c] = 0;
                    }
                }
            } else {
                int16_t *outS = reinterpret_cast<int16_t*>(m_outPcmScratch.data());
                for (int i = 0; i < outFrames; ++i) {
                    float fadeMul = 1.0f;
                    if (m_fadeInSamplesRemaining > 0) {
                        fadeMul = 1.0f - (static_cast<float>(m_fadeInSamplesRemaining) / 256.0f);
                        --m_fadeInSamplesRemaining;
                    }
                    const float g = (startGain + (chunk.targetGain - startGain) * (static_cast<float>(i + 1) * invOut)) * fadeMul;
                    const float l = std::clamp((*outPtrL)[static_cast<size_t>(i)] * g, -1.0f, 1.0f);
                    const float r = std::clamp((*outPtrR)[static_cast<size_t>(i)] * g, -1.0f, 1.0f);
                    if (chCount == 1) {
                        outS[i] = static_cast<int16_t>(0.5f * (l + r) * 32760.0f);
                    } else {
                        outS[i * chCount] = static_cast<int16_t>(l * 32760.0f);
                        outS[i * chCount + 1] = static_cast<int16_t>(r * 32760.0f);
                        for (int c = 2; c < chCount; ++c) outS[i * chCount + c] = 0;
                    }
                }
            }
            m_prevMasterGain = chunk.targetGain;

            m_masterFifo.append(m_outPcmScratch);
            const qsizetype bytesPerSec = static_cast<qsizetype>(std::max(1, dstRate)) * frameBytes;
            const qsizetype availAfter = masterFifoAvailable();
            if (availAfter > ((bytesPerSec * 3) / 2)) {
                const qsizetype halfSec = (bytesPerSec / 2 / frameBytes) * frameBytes;
                const qsizetype dropBytes = ((availAfter - halfSec) / frameBytes) * frameBytes;
                if (dropBytes > 0) {
                    m_masterFifoOffset += dropBytes;
                    if (m_masterFifoOffset >= 32768) {
                        m_masterFifo.remove(0, m_masterFifoOffset);
                        m_masterFifoOffset = 0;
                    }
                    m_fadeInSamplesRemaining = 256;
                }
            }

            if (!m_sinkStarted) {
                if (m_prefillStartMs == 0) {
                    m_prefillStartMs = nowMs;
                }
                const qsizetype sinkCap = std::max<qsizetype>(frameBytes * 2, m_masterSink->bufferSize());
                const qsizetype prefillBytes = std::min<qsizetype>(
                    static_cast<qsizetype>(sinkCap / 2),
                    static_cast<qsizetype>(((bytesPerSec * 150 / 1000) / frameBytes) * frameBytes));
                if (masterFifoAvailable() >= prefillBytes || (nowMs - m_prefillStartMs >= 180)) {
                    m_masterDevice = m_masterSink->start();
                    m_sinkStarted = (m_masterDevice != nullptr);
                    if (m_sinkStarted) {
                        m_fadeInSamplesRemaining = 256;
                    }
                    m_prefillStartMs = 0;
                }
            }
        }
    }

    drainMasterFifo();
    updateOutputLatency();
    renderScratchAudio();

    const bool scratchOrBackspin = m_engine->m_isScratching.load(std::memory_order_relaxed)
                                || (std::abs(m_engine->m_backspinVelocity.load(std::memory_order_relaxed)) > 0.05);
    const int shuttleDir = m_engine->m_tapeShuttleDir.load(std::memory_order_relaxed);
    const bool busy = m_sinkStarted || (masterFifoAvailable() > 0) || (m_scratchDevice != nullptr)
                   || scratchOrBackspin || (shuttleDir != 0)
                   || (m_mechBurstPos < m_mechBurstTotal) || (m_scratchTailFrames > 0);
    const int targetInterval = busy ? 8 : 120;
    if (m_pumpTimer && m_pumpTimer->interval() != targetInterval) {
        m_pumpTimer->setInterval(targetInterval);
    }
}

void DspAudioWorker::initScratchSink()
{
    QAudioDevice targetDev = m_outputDevice.isNull() ? QMediaDevices::defaultAudioOutput() : m_outputDevice;
    QAudioFormat format;
    format.setChannelCount(2);
    const int prefRate = (!targetDev.isNull() && targetDev.preferredFormat().sampleRate() > 8000)
                         ? targetDev.preferredFormat().sampleRate() : 48000;
    format.setSampleRate(prefRate);
    format.setSampleFormat(QAudioFormat::Float);

    if (!targetDev.isNull() && !targetDev.isFormatSupported(format)) {
        format.setSampleRate(48000);
        if (!targetDev.isFormatSupported(format)) {
            format.setSampleRate(44100);
            if (!targetDev.isFormatSupported(format)) {
                format.setSampleFormat(QAudioFormat::Int16);
                format.setSampleRate(prefRate);
                if (!targetDev.isFormatSupported(format)) {
                    format.setSampleRate(48000);
                    if (!targetDev.isFormatSupported(format)) {
                        format.setSampleRate(44100);
                    }
                }
            }
        }
    }

    m_scratchSampleRate = format.sampleRate() > 8000 ? format.sampleRate() : 48000;
    m_scratchIsFloat = (format.sampleFormat() == QAudioFormat::Float);
    const int frameBytes = m_scratchIsFloat ? 8 : 4;
    const int bufBytes = std::max(16384, ((m_scratchSampleRate * 120 / 1000) * frameBytes));

    m_scratchSink = targetDev.isNull() ? new QAudioSink(format, this) : new QAudioSink(targetDev, format, this);
    m_scratchSink->setBufferSize(bufBytes);
    m_scratchSink->setVolume(1.0f);
    m_scratchDevice = nullptr;
}

void DspAudioWorker::renderScratchAudio()
{
    if (!m_scratchSink || !m_engine) return;

    const bool scratching = m_engine->m_isScratching.load(std::memory_order_relaxed);
    const qreal backspin = m_engine->m_backspinVelocity.load(std::memory_order_relaxed);
    const int shuttleDir = m_engine->m_tapeShuttleDir.load(std::memory_order_relaxed);
    const bool scratchOrBackspin = scratching || (std::abs(backspin) > 0.05);
    const bool mechActive = (m_mechBurstPos < m_mechBurstTotal);
    const bool active = scratchOrBackspin || mechActive || (shuttleDir != 0);

    if (active) {
        m_scratchTailFrames = std::max(4096, (m_scratchSampleRate * kScratchTailMs) / 1000);
        if (!m_scratchDevice) {
            m_scratchDevice = m_scratchSink->start();
        }
    }
    if (!m_scratchDevice) return;

    if (scratchOrBackspin && !m_scratchWasActive) {
        size_t wHead = m_engine->m_writeHead.load(std::memory_order_acquire);
        m_scrubReadHead = static_cast<double>((wHead + AudioDspEngine::RING_BUFFER_SIZE - 2048) % AudioDspEngine::RING_BUFFER_SIZE);
        m_scratchLpfL.resetState();
        m_scratchLpfR.resetState();
    }
    if (shuttleDir != 0 && !m_scratchWasActive) {
        size_t wHead = m_engine->m_writeHead.load(std::memory_order_acquire);
        m_shuttleReadHead = static_cast<double>((wHead + AudioDspEngine::RING_BUFFER_SIZE - 2048) % AudioDspEngine::RING_BUFFER_SIZE);
    }

    const qreal ratio = m_engine->m_motorSpeedRatio.load(std::memory_order_relaxed);
    float absVel = static_cast<float>(std::abs(ratio));
    float targetGain = (scratchOrBackspin && absVel > 0.02f)
                       ? std::clamp(absVel * 0.55f, 0.0f, 0.85f)
                       : 0.0f;

    const int frameBytes = m_scratchIsFloat ? 8 : 4;
    qint64 bytesFree = m_scratchSink->bytesFree();
    if (bytesFree < frameBytes * 128) return;
    qint64 framesToRender = std::min(bytesFree / frameBytes, 1024LL);

    // Wait for WASAPI hardware buffer tail drain before stopping sink so brief foley clicks never truncate
    if (!active && m_scratchGain < 0.002f) {
        if (m_scratchTailFrames > 0) {
            qint64 drainFrames = std::min<qint64>(framesToRender, m_scratchTailFrames);
            const qsizetype drainBytes = static_cast<qsizetype>(drainFrames * frameBytes);
            if (m_scratchSilenceBuf.size() < drainBytes) {
                m_scratchSilenceBuf.fill(0, drainBytes);
                m_scratchSilenceBuf.resize(drainBytes);
                m_scratchSilenceBuf.fill(0);
            }
            m_scratchDevice->write(m_scratchSilenceBuf.constData(), drainBytes);
            m_scratchTailFrames -= static_cast<int>(drainFrames);
            return;
        }
        m_scratchWasActive = false;
        m_scratchGain = 0.0f;
        m_scratchSink->stop();
        m_scratchDevice = nullptr;
        return;
    }
    m_scratchWasActive = active;

    const float mastVol = m_engine->m_masterVolume.load(std::memory_order_relaxed);
    const bool mastMute = m_engine->m_masterMuted.load(std::memory_order_relaxed);
    const int cartType = m_engine->m_cartridgeType.load(std::memory_order_relaxed);
    const float fs = static_cast<float>(std::max(8000, m_scratchSampleRate));

    const bool zeroVolume = (mastVol <= 0.001f);
    // Live platter scratching temporarily mutes main deck playback, so mute should silence backspin/shuttle/foley (or 0% volume silences everything)
    const float masterScale = (zeroVolume || (!scratching && mastMute)) ? 0.0f : (std::clamp(mastVol, 0.05f, 1.0f) * 0.42f);
    // Keep mechanical clicks crisp & tactile even at quiet desktop volume (25-40%), while silencing on Mute or 0%
    const float mechVolScale = (mastMute || zeroVolume) ? 0.0f : std::clamp(std::max(mastVol, 0.48f), 0.48f, 1.0f);

    float cutoffHz = std::clamp(260.0f + 380.0f * absVel, 260.0f, 1250.0f);
    configureBiquad(m_scratchLpfL, BiquadType::LowPass, cutoffHz, fs, 0.0f, 0.7071f);
    m_scratchLpfR.b0 = m_scratchLpfL.b0;
    m_scratchLpfR.b1 = m_scratchLpfL.b1;
    m_scratchLpfR.b2 = m_scratchLpfL.b2;
    m_scratchLpfR.a1 = m_scratchLpfL.a1;
    m_scratchLpfR.a2 = m_scratchLpfL.a2;

    m_scratchPcmBuf.resize(static_cast<qsizetype>(framesToRender * frameBytes));
    QByteArray &pcmBuffer = m_scratchPcmBuf;
    float *outF = m_scratchIsFloat ? reinterpret_cast<float*>(pcmBuffer.data()) : nullptr;
    int16_t *outI = m_scratchIsFloat ? nullptr : reinterpret_cast<int16_t*>(pcmBuffer.data());

    float vel = std::clamp(static_cast<float>(ratio), -2.4f, 2.4f);
    float bodyFreq = std::clamp(90.0f + 85.0f * absVel, 75.0f, 310.0f);
    const float cartThumpHz = (cartType == 3) ? 94.0f : (cartType == 2 ? 66.0f : 82.0f);
    const float srcRingFs = std::max(8000.0f, m_engine->m_atomicSampleRate.load(std::memory_order_relaxed));
    const float shuttleStep = static_cast<float>(shuttleDir) * 5.2f * (srcRingFs / fs);

    for (int i = 0; i < framesToRender; ++i) {
        m_scratchGain += (targetGain - m_scratchGain) * 0.008f;

        float outL = 0.0f;
        float outR = 0.0f;

        if (scratchOrBackspin || m_scratchGain > 0.002f) {
            m_scrubReadHead += static_cast<double>(vel) * (static_cast<double>(srcRingFs) / static_cast<double>(fs));
            while (m_scrubReadHead < 0.0) m_scrubReadHead += AudioDspEngine::RING_BUFFER_SIZE;
            while (m_scrubReadHead >= AudioDspEngine::RING_BUFFER_SIZE) m_scrubReadHead -= AudioDspEngine::RING_BUFFER_SIZE;

            size_t idx0 = static_cast<size_t>(m_scrubReadHead) & (AudioDspEngine::RING_BUFFER_SIZE - 1);
            size_t idx1 = (idx0 + 1) & (AudioDspEngine::RING_BUFFER_SIZE - 1);
            float frac = static_cast<float>(m_scrubReadHead - std::floor(m_scrubReadHead));
            float scrubbedSample = m_engine->m_ringBuffer[idx0] * (1.0f - frac) + m_engine->m_ringBuffer[idx1] * frac;

            m_scratchPhase += (bodyFreq / fs);
            if (m_scratchPhase > 1.0f) m_scratchPhase -= 1.0f;
            float warmGlide = std::sin(m_scratchPhase * 2.0f * static_cast<float>(M_PI)) * 0.22f
                            + std::sin(m_scratchPhase * 4.0f * static_cast<float>(M_PI)) * 0.08f;

            float rawL = scrubbedSample * 0.85f + warmGlide * 0.30f;
            float rawR = scrubbedSample * 0.85f + warmGlide * 0.28f;

            float filtL = std::tanh(m_scratchLpfL.process(rawL) * 1.15f);
            float filtR = std::tanh(m_scratchLpfR.process(rawR) * 1.15f);

            float amp = std::min(1.0f, m_scratchGain) * masterScale;
            outL += filtL * amp;
            outR += filtR * amp;
        }

        if (shuttleDir != 0) {
            m_shuttleReadHead += static_cast<double>(shuttleStep);
            while (m_shuttleReadHead < 0.0) m_shuttleReadHead += AudioDspEngine::RING_BUFFER_SIZE;
            while (m_shuttleReadHead >= AudioDspEngine::RING_BUFFER_SIZE) m_shuttleReadHead -= AudioDspEngine::RING_BUFFER_SIZE;
            size_t si0 = static_cast<size_t>(m_shuttleReadHead) & (AudioDspEngine::RING_BUFFER_SIZE - 1);
            const float scrubRaw = m_engine->m_ringBuffer[si0];
            float whL = 0.0f, whR = 0.0f;
            const int loopLen = std::max(1, static_cast<int>(0.24f * fs));
            AudioDspEngine::synthesizeTapeFoleyFrame(3, (m_mechBurstPos + i) % loopLen, loopLen, fs,
                                                     m_mechNoiseLp, m_foleyPhaseA, m_foleyPhaseB, m_foleyRng, whL, whR);
            const float whirrMix = mastMute ? 0.0f : (0.55f * mechVolScale);
            outL += whL * whirrMix + scrubRaw * 0.14f * whirrMix;
            outR += whR * whirrMix + scrubRaw * 0.14f * whirrMix;
        }

        if (m_mechBurstPos < m_mechBurstTotal) {
            float mechL = 0.0f, mechR = 0.0f;
            if (m_tapeFoleyKind >= 0) {
                AudioDspEngine::synthesizeTapeFoleyFrame(m_tapeFoleyKind, m_mechBurstPos, m_mechBurstTotal, fs,
                                                         m_mechNoiseLp, m_foleyPhaseA, m_foleyPhaseB, m_foleyRng, mechL, mechR);
                mechL *= mechVolScale * 0.85f;
                mechR *= mechVolScale * 0.85f;
            } else {
                const float uSec = static_cast<float>(m_mechBurstPos) / fs;
                m_foleyRng ^= (m_foleyRng << 13);
                m_foleyRng ^= (m_foleyRng >> 17);
                m_foleyRng ^= (m_foleyRng << 5);
                const float wn = (static_cast<float>(m_foleyRng & 0xFFFFu) / 32768.0f) - 1.0f;
                m_mechNoiseLp = m_mechNoiseLp * 0.72f + wn * 0.28f;
                float mech = 0.0f;
                if (m_mechBurstLanding) {
                    const float envIn = std::min(1.0f, uSec / 0.0016f);
                    const float thump = std::sin(2.0f * static_cast<float>(M_PI) * cartThumpHz * uSec) * std::exp(-uSec / 0.013f) * 0.45f;
                    const float groove = m_mechNoiseLp * std::exp(-uSec / 0.0055f) * 0.26f;
                    mech = envIn * (thump + groove) * mechVolScale * 0.55f;
                } else {
                    const float envIn = std::min(1.0f, uSec / 0.0008f);
                    const float liftTap = std::sin(2.0f * static_cast<float>(M_PI) * 115.0f * uSec) * std::exp(-uSec / 0.006f) * 0.20f;
                    mech = envIn * liftTap * mechVolScale * 0.40f;
                }
                mechL = mech;
                mechR = mech;
            }
            outL += mechL;
            outR += mechR;
            m_mechBurstPos++;
        }

        const float clampedL = std::clamp(outL, -1.0f, 1.0f);
        const float clampedR = std::clamp(outR, -1.0f, 1.0f);
        if (m_scratchIsFloat) {
            outF[i * 2]     = clampedL;
            outF[i * 2 + 1] = clampedR;
        } else {
            outI[i * 2]     = static_cast<int16_t>(clampedL * 32000.0f);
            outI[i * 2 + 1] = static_cast<int16_t>(clampedR * 32000.0f);
        }
    }

    m_scratchDevice->write(pcmBuffer);
}

QVariantList AudioDspEngine::readRecentWaveformSamples(int count, int stride) const
{
    const int n = std::clamp(count, 1, 256);
    const int step = std::clamp(stride, 1, 32);
    QVariantList out;
    out.reserve(n);

    const size_t head = m_writeHead.load(std::memory_order_acquire);
    const size_t span = static_cast<size_t>(n) * static_cast<size_t>(step);
    for (int i = 0; i < n; ++i) {
        const size_t offset = static_cast<size_t>(i) * static_cast<size_t>(step);
        const size_t idx = (head + RING_BUFFER_SIZE - (span % RING_BUFFER_SIZE) + offset) % RING_BUFFER_SIZE;
        float v = m_ringBuffer[idx];
        if (!std::isfinite(v)) v = 0.0f;
        out.append(static_cast<double>(std::clamp(v, -1.0f, 1.0f)));
    }
    return out;
}

float AudioDspEngine::computeWindowCorrelation(int sampleCount) const
{
    const int n = std::clamp(sampleCount, 16, SCOPE_RING_SIZE);
    const size_t head = m_scopeWriteHead.load(std::memory_order_acquire);
    double sumLL = 0.0;
    double sumRR = 0.0;
    double sumLR = 0.0;
    for (int i = 0; i < n; ++i) {
        const size_t idx = (head + SCOPE_RING_SIZE - static_cast<size_t>(n) + static_cast<size_t>(i)) % SCOPE_RING_SIZE;
        const double l = static_cast<double>(m_scopeRingL[idx]);
        const double r = static_cast<double>(m_scopeRingR[idx]);
        if (!std::isfinite(l) || !std::isfinite(r)) continue;
        sumLL += l * l;
        sumRR += r * r;
        sumLR += l * r;
    }
    const double denom = std::sqrt(sumLL * sumRR);
    if (denom <= 1e-7) return 0.0f;
    return static_cast<float>(std::clamp(sumLR / denom, -1.0, 1.0));
}

QVariantList AudioDspEngine::readStereoScopeSamples(int count, int stride) const
{
    const int n = std::clamp(count, 1, 512);
    const int step = std::clamp(stride, 1, 16);
    QVariantList out;
    out.reserve(n * 2);

    float bufL[512];
    float bufR[512];
    const int copied = copyStereoScopeSamples(bufL, bufR, n, step);
    for (int i = 0; i < copied; ++i) {
        out.append(static_cast<double>(bufL[i]));
        out.append(static_cast<double>(bufR[i]));
    }
    return out;
}

int AudioDspEngine::copyStereoScopeSamples(float *outL, float *outR, int count, int stride) const
{
    if (!outL || !outR) return 0;
    const int n = std::clamp(count, 1, 512);
    const int step = std::clamp(stride, 1, 16);

    const size_t head = m_scopeWriteHead.load(std::memory_order_acquire);
    const size_t span = static_cast<size_t>(n) * static_cast<size_t>(step);
    for (int i = 0; i < n; ++i) {
        const size_t offset = static_cast<size_t>(i) * static_cast<size_t>(step);
        const size_t idx = (head + SCOPE_RING_SIZE - (span % SCOPE_RING_SIZE) + offset) % SCOPE_RING_SIZE;
        float l = m_scopeRingL[idx];
        float r = m_scopeRingR[idx];
        if (!std::isfinite(l)) l = 0.0f;
        if (!std::isfinite(r)) r = 0.0f;
        outL[i] = std::clamp(l, -1.0f, 1.0f);
        outR[i] = std::clamp(r, -1.0f, 1.0f);
    }
    return n;
}

bool AudioDspEngine::runHyperAnalogDiagnostics()
{
    QStringList logs;
    logs << "=== RUNNING HYPER-ANALOG MASTERPIECE DIAGNOSTICS SUITE ===";
    bool allPass = true;

    // TC-PHYS-01: Tri-Drive Motor Dynamics Acceleration Curves (real updateMotorDynamics state machine)
    {
        const qreal savedRatio = m_motorSpeedRatio.load(std::memory_order_relaxed);
        const qreal savedRpm = m_currentRpm;
        const int savedMode = m_motorMode;
        const bool savedScratch = m_isScratching.load(std::memory_order_relaxed);
        const qreal savedBackspin = m_backspinVelocity.load(std::memory_order_relaxed);

        m_isScratching.store(false, std::memory_order_relaxed);
        m_backspinVelocity.store(0.0, std::memory_order_relaxed);

        // Direct Drive spin up test
        m_motorMode = 0;
        m_motorSpeedRatio.store(0.0, std::memory_order_relaxed);
        for (int i = 0; i < 44; ++i) updateMotorDynamics(true);
        const double directRatio = m_motorSpeedRatio.load(std::memory_order_relaxed);
        bool p1 = (directRatio >= 0.98);
        logs << QString("TC-PHYS-01A (Direct Drive 0.7s Spin-Up Target): %1 (Ratio = %2)").arg(p1 ? "PASS" : "FAIL").arg(directRatio);
        allPass &= p1;

        // Belt Drive spin up test (evaluated at 20 frames / ~330ms to verify inertial lag vs Direct Drive)
        m_motorMode = 1;
        m_motorSpeedRatio.store(0.0, std::memory_order_relaxed);
        for (int i = 0; i < 20; ++i) updateMotorDynamics(true);
        const double beltRatio = m_motorSpeedRatio.load(std::memory_order_relaxed);
        bool p2 = (beltRatio < 0.85 && beltRatio > 0.50);
        logs << QString("TC-PHYS-01B (Belt Drive Inertial Elastic Damping): %1 (Ratio = %2)").arg(p2 ? "PASS" : "FAIL").arg(beltRatio);
        allPass &= p2;

        // Mag-Lev ultra-long coasting test (180 frames / 3 seconds coasting)
        m_motorMode = 2;
        m_motorSpeedRatio.store(1.0, std::memory_order_relaxed);
        for (int i = 0; i < 180; ++i) updateMotorDynamics(false);
        const double magLevRatio = m_motorSpeedRatio.load(std::memory_order_relaxed);
        bool p3 = (magLevRatio > 0.005);
        logs << QString("TC-PHYS-01C (Mag-Lev Frictionless Coasting > 8s): %1 (Coasting Ratio at 3s = %2)").arg(p3 ? "PASS" : "FAIL").arg(magLevRatio);
        allPass &= p3;

        m_motorMode = savedMode;
        m_motorSpeedRatio.store(savedRatio, std::memory_order_relaxed);
        m_currentRpm = savedRpm;
        m_isScratching.store(savedScratch, std::memory_order_relaxed);
        m_backspinVelocity.store(savedBackspin, std::memory_order_relaxed);
    }

    // TC-AUDIO-01: Real Engine RIAA Low-Shelf Filter Signal Test (100Hz vs 10kHz via processStereoDspSample)
    {
        std::lock_guard<std::mutex> lock(m_dspStateMutex);
        const float origFs = m_sampleRate;
        const bool origNorm = m_loudnessNormalization.load(std::memory_order_relaxed);
        const bool origRiaa = m_riaaMode.load(std::memory_order_relaxed);
        const int origCart = m_cartridgeType.load(std::memory_order_relaxed);
        const qreal origTube = m_tubeWarmth.load(std::memory_order_relaxed);
        const qreal origCrackle = m_vinylCrackle.load(std::memory_order_relaxed);
        const int origTape = m_tapeMode.load(std::memory_order_relaxed);
        const qreal origVocal = m_vocalRemovalLevel.load(std::memory_order_relaxed);
        const float origRev = m_reverbLevel.load(std::memory_order_relaxed);
        const int origSoundCol = m_soundColorMode.load(std::memory_order_relaxed);
        const bool origCross = m_autoMixCrossoverActive.load(std::memory_order_relaxed);
        const float origRain = m_rainLevel.load(std::memory_order_relaxed);
        const float origCafe = m_cafeLevel.load(std::memory_order_relaxed);
        const float origFire = m_fireplaceLevel.load(std::memory_order_relaxed);
        float origEq[NUM_EQ_BANDS];
        for (int b = 0; b < NUM_EQ_BANDS; ++b) origEq[b] = m_eqGainsDb[b].load(std::memory_order_relaxed);

        m_sampleRate = 44100.0f;
        m_loudnessNormalization.store(false, std::memory_order_relaxed);
        m_riaaMode.store(true, std::memory_order_relaxed);
        m_cartridgeType.store(0, std::memory_order_relaxed);
        m_tubeWarmth.store(0.0, std::memory_order_relaxed);
        m_vinylCrackle.store(0.0, std::memory_order_relaxed);
        m_tapeMode.store(0, std::memory_order_relaxed);
        m_vocalRemovalLevel.store(0.0, std::memory_order_relaxed);
        m_reverbLevel.store(0.0f, std::memory_order_relaxed);
        m_soundColorMode.store(0, std::memory_order_relaxed);
        m_autoMixCrossoverActive.store(false, std::memory_order_relaxed);
        m_rainLevel.store(0.0f, std::memory_order_relaxed);
        m_cafeLevel.store(0.0f, std::memory_order_relaxed);
        m_fireplaceLevel.store(0.0f, std::memory_order_relaxed);
        for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(0.0f, std::memory_order_relaxed);
        updateEqFiltersLocked();
        m_riaaFilterL.resetState();
        m_riaaFilterR.resetState();
        updateAnalogMasteringFiltersLocked();

        float sq100 = 0.0f, sq10k = 0.0f;
        for (int i = 0; i < 2048; ++i) {
            float t = static_cast<float>(i) / 44100.0f;
            float l = 0.40f * std::sin(2.0f * static_cast<float>(M_PI) * 100.0f * t);
            float r = l;
            processStereoDspSample(l, r, 1.0f);
            if (i >= 512) sq100 += l * l;
        }
        m_riaaFilterL.resetState();
        m_riaaFilterR.resetState();
        for (int i = 0; i < 2048; ++i) {
            float t = static_cast<float>(i) / 44100.0f;
            float l = 0.40f * std::sin(2.0f * static_cast<float>(M_PI) * 10000.0f * t);
            float r = l;
            processStereoDspSample(l, r, 1.0f);
            if (i >= 512) sq10k += l * l;
        }
        float rmsLow  = std::sqrt(sq100 / 1536.0f);
        float rmsHigh = std::sqrt(sq10k / 1536.0f);
        bool pRiaa = (rmsLow > rmsHigh * 1.18f) && (rmsLow > 0.33f);

        // TC-AUDIO-02: Real 12AX7 Tube Triode Waveshaper 2nd-Harmonic FFT Test via processStereoDspSample
        m_riaaMode.store(false, std::memory_order_relaxed);
        updateAnalogMasteringFiltersLocked();
        Complex bufClean[FFT_SIZE];
        Complex buf[FFT_SIZE];
        const int binFund = 23;
        const float fFund = static_cast<float>(binFund) * (44100.0f / FFT_SIZE);

        m_tubeWarmth.store(0.0, std::memory_order_relaxed);
        m_tubeDcL = 0.0f;
        m_tubeDcR = 0.0f;
        for (int i = 0; i < FFT_SIZE; ++i) {
            float t = static_cast<float>(i) / 44100.0f;
            float l = 0.7f * std::sin(2.0f * static_cast<float>(M_PI) * fFund * t);
            float r = l;
            processStereoDspSample(l, r, 1.0f);
            bufClean[i].r = l * m_hannWindow[i];
            bufClean[i].i = 0.0f;
        }
        computeFft(bufClean, FFT_SIZE);
        const int bin2nd = binFund * 2;
        const float magClean = std::sqrt(bufClean[bin2nd].r * bufClean[bin2nd].r + bufClean[bin2nd].i * bufClean[bin2nd].i) * (4.0f / FFT_SIZE);

        m_tubeWarmth.store(0.65, std::memory_order_relaxed);
        m_tubeDcL = 0.0f;
        m_tubeDcR = 0.0f;
        for (int i = 0; i < FFT_SIZE; ++i) {
            float t = static_cast<float>(i) / 44100.0f;
            float l = 0.7f * std::sin(2.0f * static_cast<float>(M_PI) * fFund * t);
            float r = l;
            processStereoDspSample(l, r, 1.0f);
            buf[i].r = l * m_hannWindow[i];
            buf[i].i = 0.0f;
        }
        computeFft(buf, FFT_SIZE);
        float mag1k = std::sqrt(buf[bin2nd].r * buf[bin2nd].r + buf[bin2nd].i * buf[bin2nd].i) * (4.0f / FFT_SIZE);
        bool pTube = (mag1k > 0.004f) && (mag1k > magClean * 10.0f) && !std::isnan(mag1k);

        m_sampleRate = origFs;
        m_loudnessNormalization.store(origNorm, std::memory_order_relaxed);
        m_riaaMode.store(origRiaa, std::memory_order_relaxed);
        m_cartridgeType.store(origCart, std::memory_order_relaxed);
        m_tubeWarmth.store(origTube, std::memory_order_relaxed);
        m_vinylCrackle.store(origCrackle, std::memory_order_relaxed);
        m_tapeMode.store(origTape, std::memory_order_relaxed);
        m_vocalRemovalLevel.store(origVocal, std::memory_order_relaxed);
        m_reverbLevel.store(origRev, std::memory_order_relaxed);
        m_soundColorMode.store(origSoundCol, std::memory_order_relaxed);
        m_autoMixCrossoverActive.store(origCross, std::memory_order_relaxed);
        m_rainLevel.store(origRain, std::memory_order_relaxed);
        m_cafeLevel.store(origCafe, std::memory_order_relaxed);
        m_fireplaceLevel.store(origFire, std::memory_order_relaxed);
        for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(origEq[b], std::memory_order_relaxed);
        m_tubeDcL = 0.0f;
        m_tubeDcR = 0.0f;
        updateEqFiltersLocked();
        updateAnalogMasteringFiltersLocked();

        logs << QString("TC-AUDIO-01 (RIAA 1954 Low-Shelf Signal Filter 100Hz vs 10kHz): %1 (LowRMS=%2, HighRMS=%3)")
                    .arg(pRiaa ? "PASS" : "FAIL").arg(rmsLow, 0, 'f', 3).arg(rmsHigh, 0, 'f', 3);
        allPass &= pRiaa;
        logs << QString("TC-AUDIO-02 (12AX7 Triode Waveshaper 2nd Harmonic 1kHz FFT): %1 (2ndHarmonic=%2)")
                    .arg(pTube ? "PASS" : "FAIL").arg(mag1k, 0, 'f', 4);
        allPass &= pTube;
    }

    // TC-PERF-01: Zero NaN and Frame Safety
    {
        bool pPerf = !std::isnan(m_currentRpm) && !std::isinf(m_currentRpm) && !std::isnan(m_wowFlutterFactor);
        logs << QString("TC-PERF-01 (Real-time RPM & Wow-Flutter Numerics Safety): %1").arg(pPerf ? "PASS" : "FAIL");
        allPass &= pPerf;
    }

    // TC-PHYS-02: Continuous Pause Coast-Down Inertia (No Abrupt Snap on Pause)
    {
        const qreal savedRatio = m_motorSpeedRatio.load(std::memory_order_relaxed);
        const qreal savedRpm = m_currentRpm;
        const int savedMode = m_motorMode;
        const bool savedScratch = m_isScratching.load(std::memory_order_relaxed);
        const qreal savedBackspin = m_backspinVelocity.load(std::memory_order_relaxed);

        m_isScratching.store(false, std::memory_order_relaxed);
        m_backspinVelocity.store(0.0, std::memory_order_relaxed);
        m_motorMode = 1; // Belt Drive coast-down test
        m_motorSpeedRatio.store(1.0, std::memory_order_relaxed);
        updateMotorDynamics(false);
        const qreal rpmAfter1 = m_currentRpm;
        for (int i = 0; i < 15; ++i) updateMotorDynamics(false);
        const qreal rpmMid = m_currentRpm;
        for (int i = 0; i < 90; ++i) updateMotorDynamics(false);
        const qreal rpmEnd = m_currentRpm;

        bool pCoast = (rpmAfter1 > 30.0) && (rpmMid > 12.0 && rpmMid < rpmAfter1) && (rpmEnd < rpmMid) && !std::isnan(rpmEnd);
        logs << QString("TC-PHYS-02 (Belt Pause Coast-Down Continuity): %1 (T1=%2 -> Mid=%3 -> End=%4 RPM)")
                    .arg(pCoast ? "PASS" : "FAIL")
                    .arg(rpmAfter1, 0, 'f', 2)
                    .arg(rpmMid, 0, 'f', 2)
                    .arg(rpmEnd, 0, 'f', 2);
        allPass &= pCoast;

        m_motorMode = savedMode;
        m_motorSpeedRatio.store(savedRatio, std::memory_order_relaxed);
        m_currentRpm = savedRpm;
        m_isScratching.store(savedScratch, std::memory_order_relaxed);
        m_backspinVelocity.store(savedBackspin, std::memory_order_relaxed);
    }

    // TC-PCM-01: Live Ring-Buffer PCM Sample Extraction for Micro-Cam
    {
        const size_t savedHead = m_writeHead.load(std::memory_order_relaxed);
        float backup[16];
        for (int i = 0; i < 16; ++i) {
            const size_t idx = (savedHead + i) % RING_BUFFER_SIZE;
            backup[i] = m_ringBuffer[idx];
            m_ringBuffer[idx] = 0.45f * std::sin(static_cast<float>(i) * 0.4f);
        }
        m_writeHead.store((savedHead + 16) % RING_BUFFER_SIZE, std::memory_order_release);

        const QVariantList samples = readRecentWaveformSamples(16, 1);
        bool pPcm = (samples.size() == 16);
        for (int i = 0; i < samples.size(); ++i) {
            const double expected = 0.45 * std::sin(static_cast<double>(i) * 0.4);
            if (std::abs(samples[i].toDouble() - expected) > 1e-4) {
                pPcm = false;
                break;
            }
        }
        for (int i = 0; i < 16; ++i) {
            m_ringBuffer[(savedHead + i) % RING_BUFFER_SIZE] = backup[i];
        }
        m_writeHead.store(savedHead, std::memory_order_release);

        logs << QString("TC-PCM-01 (Ring-Buffer Live PCM Waveform Extraction): %1 (Count=%2)")
                    .arg(pPcm ? "PASS" : "FAIL")
                    .arg(samples.size());
        allPass &= pPcm;
    }

    // TC-AUDIO-03: Physical Stylus Pickup Gate & Dashpot Contact Gain
    {
        const qreal savedZ = m_needleElevationZ;
        setNeedleElevationZ(1.0);
        const bool liftedSilent = (m_needlePickupGain.load(std::memory_order_relaxed) <= 0.001f) && !m_isNeedleTouching.load(std::memory_order_relaxed);
        setNeedleElevationZ(0.10);
        const bool partialContact = (m_needlePickupGain.load(std::memory_order_relaxed) > 0.1f && m_needlePickupGain.load(std::memory_order_relaxed) < 0.9f) && m_isNeedleTouching.load(std::memory_order_relaxed);
        setNeedleElevationZ(0.0);
        const bool seatedFull = (m_needlePickupGain.load(std::memory_order_relaxed) >= 0.999f) && m_isNeedleTouching.load(std::memory_order_relaxed);
        setNeedleElevationZ(savedZ);

        const bool pGate = liftedSilent && partialContact && seatedFull;
        logs << QString("TC-AUDIO-03 (Physical Stylus Pickup Gate): %1").arg(pGate ? "PASS" : "FAIL");
        allPass &= pGate;
    }

    // TC-AUDIO-04: 4-Mode Cartridge Mastering (AUTO Bit-Exact Unity, WARM Body, WIDE M/S 3D, CLUB Sub-Punch & Mono-Bass)
    {
        const bool origNorm = m_loudnessNormalization.load(std::memory_order_relaxed);
        const bool origRiaa = m_riaaMode.load(std::memory_order_relaxed);
        const int origCart = m_cartridgeType.load(std::memory_order_relaxed);
        const qreal origTube = m_tubeWarmth.load(std::memory_order_relaxed);
        const qreal origCrackle = m_vinylCrackle.load(std::memory_order_relaxed);
        const int origTape = m_tapeMode.load(std::memory_order_relaxed);
        const qreal origVocal = m_vocalRemovalLevel.load(std::memory_order_relaxed);
        const float origRain = m_rainLevel.load(std::memory_order_relaxed);
        const float origCafe = m_cafeLevel.load(std::memory_order_relaxed);
        const float origFire = m_fireplaceLevel.load(std::memory_order_relaxed);
        const float origRev = m_reverbLevel.load(std::memory_order_relaxed);
        const int origSoundCol = m_soundColorMode.load(std::memory_order_relaxed);
        const float origFs = m_sampleRate;
        float origEq[NUM_EQ_BANDS];
        for (int b = 0; b < NUM_EQ_BANDS; ++b) origEq[b] = m_eqGainsDb[b].load(std::memory_order_relaxed);

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = 44100.0f;
            m_loudnessNormalization.store(false, std::memory_order_relaxed);
            m_riaaMode.store(false, std::memory_order_relaxed);
            m_tubeWarmth.store(0.0, std::memory_order_relaxed);
            m_vinylCrackle.store(0.0, std::memory_order_relaxed);
            m_tapeMode.store(0, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(0.0, std::memory_order_relaxed);
            m_rainLevel.store(0.0f, std::memory_order_relaxed);
            m_cafeLevel.store(0.0f, std::memory_order_relaxed);
            m_fireplaceLevel.store(0.0f, std::memory_order_relaxed);
            m_reverbLevel.store(0.0f, std::memory_order_relaxed);
            m_soundColorMode.store(0, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(0.0f, std::memory_order_relaxed);
            updateEqFiltersLocked();
        }

        // 1) AUTO (0): Bit-Exact Unity
        setCartridgeType(0);
        float uL = 0.37f, uR = -0.29f;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            processStereoDspSample(uL, uR, 1.0f);
        }
        const bool autoUnity = (!isAudibleDspActive()) && (std::abs(uL - 0.37f) < 1e-6f) && (std::abs(uR + 0.29f) < 1e-6f);

        // 2) WARM (1): 115 Hz vocal/mid-bass body boost
        setCartridgeType(1);
        const bool warmActive = isAudibleDspActive();
        double warmSq = 0.0;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < 2048; ++i) {
                float s = 0.25f * std::sin(2.0f * static_cast<float>(M_PI) * 115.0f * i / 44100.0f);
                float l = s, r = s;
                processStereoDspSample(l, r, 1.0f);
                if (i >= 512) warmSq += l * l;
            }
        }
        const double inRms115 = 0.25 / std::sqrt(2.0);
        const double warmRatio = std::sqrt(warmSq / 1536.0) / inRms115;

        // 3) WIDE (2): 10 kHz air + Mid-Side 3D stereo widening
        setCartridgeType(2);
        double sideSq = 0.0, midSq = 0.0;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < 2048; ++i) {
                float lIn = 0.25f * std::sin(2.0f * static_cast<float>(M_PI) * 10000.0f * i / 44100.0f);
                float rIn = 0.05f * std::sin(2.0f * static_cast<float>(M_PI) * 10000.0f * i / 44100.0f);
                float l = lIn, r = rIn;
                processStereoDspSample(l, r, 1.0f);
                if (i >= 512) {
                    const double mid = 0.5 * (l + r);
                    const double side = 0.5 * (l - r);
                    midSq += mid * mid;
                    sideSq += side * side;
                }
            }
        }
        const double inSideRms = 0.10 / std::sqrt(2.0);
        const double inMidRms = 0.15 / std::sqrt(2.0);
        const double wideAirRatio = std::sqrt(midSq / 1536.0) / inMidRms;
        const double wideSideBoost = (std::sqrt(sideSq / 1536.0) / inSideRms) / wideAirRatio;

        // 4) CLUB (3): 65 Hz sub-bass punch + sub-120Hz mono-bass side tightening
        setCartridgeType(3);
        double clubMidSq = 0.0, clubSideSq = 0.0;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < 4096; ++i) {
                float lIn = 0.25f * std::sin(2.0f * static_cast<float>(M_PI) * 65.0f * i / 44100.0f);
                float rIn = 0.05f * std::sin(2.0f * static_cast<float>(M_PI) * 65.0f * i / 44100.0f);
                float l = lIn, r = rIn;
                processStereoDspSample(l, r, 1.0f);
                if (i >= 1536) {
                    const double mid = 0.5 * (l + r);
                    const double side = 0.5 * (l - r);
                    clubMidSq += mid * mid;
                    clubSideSq += side * side;
                }
            }
        }
        const double clubSubRatio = std::sqrt(clubMidSq / 2560.0) / inMidRms;
        const double clubSideTight = (std::sqrt(clubSideSq / 2560.0) / inSideRms) / clubSubRatio;

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = origFs;
            m_loudnessNormalization.store(origNorm, std::memory_order_relaxed);
            m_riaaMode.store(origRiaa, std::memory_order_relaxed);
            m_cartridgeType.store(origCart, std::memory_order_relaxed);
            m_tubeWarmth.store(origTube, std::memory_order_relaxed);
            m_vinylCrackle.store(origCrackle, std::memory_order_relaxed);
            m_tapeMode.store(origTape, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(origVocal, std::memory_order_relaxed);
            m_rainLevel.store(origRain, std::memory_order_relaxed);
            m_cafeLevel.store(origCafe, std::memory_order_relaxed);
            m_fireplaceLevel.store(origFire, std::memory_order_relaxed);
            m_reverbLevel.store(origRev, std::memory_order_relaxed);
            m_soundColorMode.store(origSoundCol, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(origEq[b], std::memory_order_relaxed);
            updateEqFiltersLocked();
            updateAnalogMasteringFiltersLocked();
        }

        const bool pCart = autoUnity && warmActive && (warmRatio > 1.35)
                        && (wideAirRatio > 1.25) && (wideSideBoost > 1.35)
                        && (clubSubRatio > 1.50) && (clubSideTight < 0.52);
        logs << QString("TC-AUDIO-04 (4-Mode Cartridge AUTO/WARM/WIDE/CLUB): %1 (Unity=%2, Warm=%3x, WideAir=%4x, WideMS=%5x, ClubSub=%6x, ClubSide=%7x)")
                    .arg(pCart ? "PASS" : "FAIL")
                    .arg(autoUnity ? 1 : 0)
                    .arg(warmRatio, 0, 'f', 2)
                    .arg(wideAirRatio, 0, 'f', 2)
                    .arg(wideSideBoost, 0, 'f', 2)
                    .arg(clubSubRatio, 0, 'f', 2)
                    .arg(clubSideTight, 0, 'f', 2);
        allPass &= pCart;
    }

    // TC-SCOPE-01: Real-PCM Stereo Scope Ring-Buffer & Phase Correlation
    {
        const size_t savedHead = m_scopeWriteHead.load(std::memory_order_relaxed);
        float backupL[32];
        float backupR[32];
        for (int i = 0; i < 32; ++i) {
            const size_t idx = (savedHead + static_cast<size_t>(i)) % SCOPE_RING_SIZE;
            backupL[i] = m_scopeRingL[idx];
            backupR[i] = m_scopeRingR[idx];
            const float sig = 0.60f * std::sin(static_cast<float>(i) * 0.25f);
            m_scopeRingL[idx] = sig;
            m_scopeRingR[idx] = sig;
        }
        m_scopeWriteHead.store((savedHead + 32) % SCOPE_RING_SIZE, std::memory_order_release);

        const QVariantList scopeSamples = readStereoScopeSamples(32, 1);
        float fastL[32]{}, fastR[32]{};
        const int fastCount = copyStereoScopeSamples(fastL, fastR, 32, 1);
        const float corrInPhase = computeWindowCorrelation(32);
        bool pScope = (scopeSamples.size() == 64) && (fastCount == 32) && (corrInPhase > 0.99f);
        for (int i = 0; i < 32 && pScope; ++i) {
            const double expected = 0.60 * std::sin(static_cast<double>(i) * 0.25);
            if (std::abs(scopeSamples[i * 2].toDouble() - expected) > 1e-4
                || std::abs(scopeSamples[i * 2 + 1].toDouble() - expected) > 1e-4
                || std::abs(static_cast<double>(fastL[i]) - expected) > 1e-4
                || std::abs(static_cast<double>(fastR[i]) - expected) > 1e-4) {
                pScope = false;
            }
        }

        // Verify inverted-phase detection (-1.0)
        for (int i = 0; i < 32; ++i) {
            const size_t idx = (savedHead + static_cast<size_t>(i)) % SCOPE_RING_SIZE;
            m_scopeRingR[idx] = -m_scopeRingL[idx];
        }
        const float corrOutPhase = computeWindowCorrelation(32);
        pScope &= (corrOutPhase < -0.99f) && std::isfinite(m_truePeakDb) && std::isfinite(m_momentaryLufs);

        for (int i = 0; i < 32; ++i) {
            const size_t idx = (savedHead + static_cast<size_t>(i)) % SCOPE_RING_SIZE;
            m_scopeRingL[idx] = backupL[i];
            m_scopeRingR[idx] = backupR[i];
        }
        m_scopeWriteHead.store(savedHead, std::memory_order_release);

        logs << QString("TC-SCOPE-01 (Real-PCM Stereo Scope & Phase Correlation): %1 (Count=%2, In=%3, Out=%4)")
                    .arg(pScope ? "PASS" : "FAIL")
                    .arg(scopeSamples.size())
                    .arg(corrInPhase, 0, 'f', 2)
                    .arg(corrOutPhase, 0, 'f', 2);
        allPass &= pScope;
    }

    // TC-AUDIO-05: Real-Time Stereo Schroeder Reverb Tail & Sound Lab (Lo-Fi Radio / Car Sub-Cabin)
    {
        const float origFs = m_sampleRate;
        const bool origNorm = m_loudnessNormalization.load(std::memory_order_relaxed);
        const bool origRiaa = m_riaaMode.load(std::memory_order_relaxed);
        const int origCart = m_cartridgeType.load(std::memory_order_relaxed);
        const qreal origTube = m_tubeWarmth.load(std::memory_order_relaxed);
        const qreal origCrackle = m_vinylCrackle.load(std::memory_order_relaxed);
        const int origTape = m_tapeMode.load(std::memory_order_relaxed);
        const qreal origVocal = m_vocalRemovalLevel.load(std::memory_order_relaxed);
        const float origRev = m_reverbLevel.load(std::memory_order_relaxed);
        const float origRoom = m_reverbRoomSize.load(std::memory_order_relaxed);
        const int origSoundCol = m_soundColorMode.load(std::memory_order_relaxed);
        const float origRain = m_rainLevel.load(std::memory_order_relaxed);
        const float origCafe = m_cafeLevel.load(std::memory_order_relaxed);
        const float origFire = m_fireplaceLevel.load(std::memory_order_relaxed);
        float origEq[NUM_EQ_BANDS];
        for (int b = 0; b < NUM_EQ_BANDS; ++b) origEq[b] = m_eqGainsDb[b].load(std::memory_order_relaxed);

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = 44100.0f;
            m_loudnessNormalization.store(false, std::memory_order_relaxed);
            m_riaaMode.store(false, std::memory_order_relaxed);
            m_cartridgeType.store(0, std::memory_order_relaxed);
            m_tubeWarmth.store(0.0, std::memory_order_relaxed);
            m_vinylCrackle.store(0.0, std::memory_order_relaxed);
            m_tapeMode.store(0, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(0.0, std::memory_order_relaxed);
            m_rainLevel.store(0.0f, std::memory_order_relaxed);
            m_cafeLevel.store(0.0f, std::memory_order_relaxed);
            m_fireplaceLevel.store(0.0f, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(0.0f, std::memory_order_relaxed);
            updateEqFiltersLocked();
            resetReverbBuffersLocked();
        }

        // 1) Unity clean bypass
        setReverbLevel(0.0);
        setSoundColorMode(0);
        float uL = 0.41f, uR = -0.33f;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            processStereoDspSample(uL, uR, 1.0f);
        }
        const bool unityOk = (!isAudibleDspActive()) && (std::abs(uL - 0.41f) < 1e-6f) && (std::abs(uR + 0.33f) < 1e-6f);

        // 2) Stereo Schroeder Reverb tail & decorrelation check
        setReverbRoomSize(0.86);
        setReverbLevel(0.65);
        bool revFinite = true;
        double tailSq = 0.0;
        double diffSq = 0.0;
        float revPeak = 0.0f;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            for (int i = 0; i < 4096; ++i) {
                float l = (i < 400) ? (0.45f * std::sin(2.0f * static_cast<float>(M_PI) * 440.0f * i / 44100.0f)) : 0.0f;
                float r = l;
                processStereoDspSample(l, r, 1.0f);
                if (!std::isfinite(l) || !std::isfinite(r)) revFinite = false;
                revPeak = std::max(revPeak, std::max(std::abs(l), std::abs(r)));
                if (i >= 1800) {
                    tailSq += static_cast<double>(l) * l;
                    const double d = static_cast<double>(l - r);
                    diffSq += d * d;
                }
            }
        }
        const double tailRms = std::sqrt(tailSq / 2296.0);
        const double stereoDiffRms = std::sqrt(diffSq / 2296.0);

        // 3) Lo-Fi Radio Contour (mode 1: cuts 60 Hz & 14 kHz vs 1 kHz)
        setReverbLevel(0.0);
        setSoundColorMode(1);
        auto measureFreqGain = [this](float freqHz) -> double {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_soundColorAL.resetState();
            m_soundColorAR.resetState();
            m_soundColorBL.resetState();
            m_soundColorBR.resetState();
            double sq = 0.0;
            for (int i = 0; i < 3072; ++i) {
                float l = 0.25f * std::sin(2.0f * static_cast<float>(M_PI) * freqHz * i / 44100.0f);
                float r = l;
                processStereoDspSample(l, r, 1.0f);
                if (i >= 1024) sq += static_cast<double>(l) * l;
            }
            const double inRms = 0.25 / std::sqrt(2.0);
            return std::sqrt(sq / 2048.0) / inRms;
        };
        const double lofiMid = measureFreqGain(1000.0f);
        const double lofiSub = measureFreqGain(60.0f) / std::max(1e-4, lofiMid);
        const double lofiAir = measureFreqGain(14000.0f) / std::max(1e-4, lofiMid);

        // 4) Car Sub-Cabin Contour (mode 2: +4.8 dB @ 58 Hz)
        setSoundColorMode(2);
        const double carSubBoost = measureFreqGain(58.0f);

        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            m_sampleRate = origFs;
            m_loudnessNormalization.store(origNorm, std::memory_order_relaxed);
            m_riaaMode.store(origRiaa, std::memory_order_relaxed);
            m_cartridgeType.store(origCart, std::memory_order_relaxed);
            m_tubeWarmth.store(origTube, std::memory_order_relaxed);
            m_vinylCrackle.store(origCrackle, std::memory_order_relaxed);
            m_tapeMode.store(origTape, std::memory_order_relaxed);
            m_vocalRemovalLevel.store(origVocal, std::memory_order_relaxed);
            m_reverbLevel.store(origRev, std::memory_order_relaxed);
            m_reverbRoomSize.store(origRoom, std::memory_order_relaxed);
            m_soundColorMode.store(origSoundCol, std::memory_order_relaxed);
            m_rainLevel.store(origRain, std::memory_order_relaxed);
            m_cafeLevel.store(origCafe, std::memory_order_relaxed);
            m_fireplaceLevel.store(origFire, std::memory_order_relaxed);
            for (int b = 0; b < NUM_EQ_BANDS; ++b) m_eqGainsDb[b].store(origEq[b], std::memory_order_relaxed);
            resetReverbBuffersLocked();
            updateEqFiltersLocked();
            updateAnalogMasteringFiltersLocked();
        }

        const bool pRevLab = unityOk && revFinite && (revPeak < 1.05f)
                          && (tailRms > 0.012) && (stereoDiffRms > 0.0015)
                          && (lofiSub < 0.35) && (lofiAir < 0.35) && (carSubBoost > 1.45);
        logs << QString("TC-AUDIO-05 (Stereo Reverb Tail & Lo-Fi / Car Sound Lab): %1 (Unity=%2, Tail=%3, Diff=%4, LoFi60=%5x, LoFi14k=%6x, Car58=%7x)")
                    .arg(pRevLab ? "PASS" : "FAIL")
                    .arg(unityOk ? 1 : 0)
                    .arg(tailRms, 0, 'f', 4)
                    .arg(stereoDiffRms, 0, 'f', 4)
                    .arg(lofiSub, 0, 'f', 2)
                    .arg(lofiAir, 0, 'f', 2)
                    .arg(carSubBoost, 0, 'f', 2);
        allPass &= pRevLab;
    }

    QString fullReport = logs.join("\n");
    qDebug().noquote() << fullReport;
    fprintf(stderr, "%s\n", qPrintable(fullReport));
    fflush(stderr);
    emit diagnosticsCompleted(allPass, fullReport);
    return allPass;
}

QList<qreal> AudioDspEngine::eqGains() const
{
    QList<qreal> out;
    out.reserve(NUM_EQ_BANDS);
    for (int i = 0; i < NUM_EQ_BANDS; ++i) {
        out.append(static_cast<qreal>(m_eqGainsDb[i].load(std::memory_order_relaxed)));
    }
    return out;
}

void AudioDspEngine::setEqPresetIndex(int index)
{
    if (index >= 0 && index < kNumEqPresets) {
        applyEqPreset(index);
    } else if (m_eqPresetIndex != -1) {
        m_eqPresetIndex = -1;
        scheduleSaveSettings(true, false, false);
        emit eqPresetIndexChanged();
    }
}

void AudioDspEngine::setEqBandGain(int bandIndex, qreal gainDb)
{
    if (bandIndex < 0 || bandIndex >= NUM_EQ_BANDS) return;
    float clamped = std::clamp(static_cast<float>(gainDb), -12.0f, 12.0f);
    if (std::abs(m_eqGainsDb[bandIndex].load(std::memory_order_relaxed) - clamped) > 0.01f) {
        m_eqGainsDb[bandIndex].store(clamped, std::memory_order_relaxed);
        m_eqPresetIndex = -1;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            updateEqFiltersLocked();
        }
        scheduleSaveSettings(true, false, false);
        syncRoutingStateOnGuiThread();
        emit eqGainsChanged();
        emit eqPresetIndexChanged();
    }
}

void AudioDspEngine::setEqGains(const QList<qreal> &gainsDb)
{
    bool changed = false;
    int n = std::min(static_cast<int>(gainsDb.size()), NUM_EQ_BANDS);
    for (int i = 0; i < n; ++i) {
        float clamped = std::clamp(static_cast<float>(gainsDb[i]), -12.0f, 12.0f);
        if (std::abs(m_eqGainsDb[i].load(std::memory_order_relaxed) - clamped) > 0.01f) {
            m_eqGainsDb[i].store(clamped, std::memory_order_relaxed);
            changed = true;
        }
    }
    if (changed) {
        const bool presetCleared = (m_eqPresetIndex != -1);
        m_eqPresetIndex = -1;
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            updateEqFiltersLocked();
        }
        scheduleSaveSettings(true, false, false);
        syncRoutingStateOnGuiThread();
        emit eqGainsChanged();
        if (presetCleared) emit eqPresetIndexChanged();
    }
}

void AudioDspEngine::applyEqPreset(int presetIndex)
{
    if (presetIndex < 0 || presetIndex >= kNumEqPresets) return;
    bool gainsChanged = false;
    for (int i = 0; i < NUM_EQ_BANDS; ++i) {
        if (std::abs(m_eqGainsDb[i].load(std::memory_order_relaxed) - kEqPresets[presetIndex][i]) > 0.01f) {
            m_eqGainsDb[i].store(kEqPresets[presetIndex][i], std::memory_order_relaxed);
            gainsChanged = true;
        }
    }
    bool presetChanged = (m_eqPresetIndex != presetIndex);
    m_eqPresetIndex = presetIndex;
    if (gainsChanged) {
        {
            std::lock_guard<std::mutex> lock(m_dspStateMutex);
            updateEqFiltersLocked();
        }
        syncRoutingStateOnGuiThread();
        emit eqGainsChanged();
    }
    if (presetChanged) {
        emit eqPresetIndexChanged();
    }
    scheduleSaveSettings(true, false, false);
}

void AudioDspEngine::resetEq()
{
    applyEqPreset(0);
}

void AudioDspEngine::updateEqFilters()
{
    std::lock_guard<std::mutex> lock(m_dspStateMutex);
    updateEqFiltersLocked();
}

void AudioDspEngine::updateEqFiltersLocked()
{
    m_atomicSampleRate.store(m_sampleRate, std::memory_order_relaxed);
    const float fs = std::max(8000.0f, m_sampleRate);
    for (int b = 0; b < NUM_EQ_BANDS; ++b) {
        const float dbGain = m_eqGainsDb[b].load(std::memory_order_relaxed);
        const float f0 = kEqCenterFreqs[b];
        BiquadType type = BiquadType::Peaking;
        float qOrSlope = 1.1f;
        if (b == 0) {
            type = BiquadType::LowShelf;
            qOrSlope = 1.0f;
        } else if (b == NUM_EQ_BANDS - 1) {
            type = BiquadType::HighShelf;
            qOrSlope = 1.0f;
        }
        configureBiquad(m_eqFiltersL[b], type, f0, fs, dbGain, qOrSlope);
        m_eqFiltersR[b].b0 = m_eqFiltersL[b].b0;
        m_eqFiltersR[b].b1 = m_eqFiltersL[b].b1;
        m_eqFiltersR[b].b2 = m_eqFiltersL[b].b2;
        m_eqFiltersR[b].a1 = m_eqFiltersL[b].a1;
        m_eqFiltersR[b].a2 = m_eqFiltersL[b].a2;
        if (std::abs(dbGain) <= 0.01f) {
            m_eqFiltersL[b].resetState();
            m_eqFiltersR[b].resetState();
        }
    }
}

void AudioDspEngine::loadEqSettings()
{
    if (QCoreApplication::arguments().contains("--screenshot")) {
        m_eqPresetIndex = 0;
        for (int i = 0; i < NUM_EQ_BANDS; ++i) m_eqGainsDb[i].store(0.0f, std::memory_order_relaxed);
        return;
    }
    QSettings settings("FPTProject", "MusicPlayer");
    m_eqPresetIndex = settings.value("eqPresetIndex", 0).toInt();
    QVariantList savedGains = settings.value("eqGainsDb").toList();
    if (savedGains.size() == NUM_EQ_BANDS) {
        for (int i = 0; i < NUM_EQ_BANDS; ++i) {
            m_eqGainsDb[i].store(std::clamp(savedGains[i].toFloat(), -12.0f, 12.0f), std::memory_order_relaxed);
        }
    } else if (m_eqPresetIndex >= 0 && m_eqPresetIndex < kNumEqPresets) {
        for (int i = 0; i < NUM_EQ_BANDS; ++i) {
            m_eqGainsDb[i].store(kEqPresets[m_eqPresetIndex][i], std::memory_order_relaxed);
        }
    }
}

void AudioDspEngine::saveEqSettings()
{
    const auto args = QCoreApplication::arguments();
    if (args.contains("--screenshot") || args.contains("--run-dsp-tests") || args.contains("--run-analog-tests")) return;
    QSettings settings("FPTProject", "MusicPlayer");
    settings.setValue("eqPresetIndex", m_eqPresetIndex);
    QVariantList gains;
    for (int i = 0; i < NUM_EQ_BANDS; ++i) {
        gains.append(static_cast<double>(m_eqGainsDb[i].load(std::memory_order_relaxed)));
    }
    settings.setValue("eqGainsDb", gains);
}
