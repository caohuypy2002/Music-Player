#include "waveformworker.h"

#include <QAudioBuffer>
#include <QAudioDecoder>
#include <QAudioFormat>
#include <QFileInfo>
#include <QHash>
#include <QMetaObject>
#include <QTimer>
#include <QUrl>
#include <algorithm>
#include <cmath>

WaveformWorker::WaveformWorker(QObject *parent)
    : QObject(parent)
{
}

WaveformWorker::~WaveformWorker() = default;

QVariantList WaveformWorker::fallbackEnvelope(const QString &filePath)
{
    QVariantList out;
    out.reserve(kWaveformBins);
    uint32_t seed = static_cast<uint32_t>(qHash(QFileInfo(filePath).fileName()));
    if (seed == 0u) seed = 0x5A17C93Du;

    std::vector<float> raw(kWaveformBins, 0.20f);
    for (int i = 0; i < kWaveformBins; ++i) {
        seed ^= (seed << 13);
        seed ^= (seed >> 17);
        seed ^= (seed << 5);
        const float n = static_cast<float>(seed & 0xFFFFu) / 65535.0f;
        const float phase = static_cast<float>(i) / static_cast<float>(kWaveformBins);
        // Expressive dynamic contour: quiet intro -> chorus swell -> breakdown -> final drop
        const float macro = 0.26f
                            + 0.34f * std::pow(std::max(0.0f, std::sin(phase * 3.14159f)), 1.35f)
                            + 0.24f * std::max(0.0f, std::sin(phase * 9.42477f - 0.7f));
        const float transient = 0.45f + 0.72f * std::pow(n, 1.35f);
        raw[static_cast<size_t>(i)] = std::clamp(macro * transient, 0.08f, 0.98f);
    }

    for (int i = 0; i < kWaveformBins; ++i) {
        const float prev = raw[static_cast<size_t>(std::max(0, i - 1))];
        const float cur  = raw[static_cast<size_t>(i)];
        const float next = raw[static_cast<size_t>(std::min(kWaveformBins - 1, i + 1))];
        const double smooth = static_cast<double>(std::clamp(0.20f * prev + 0.60f * cur + 0.20f * next, 0.08f, 0.98f));
        out.append(smooth);
    }
    return out;
}

void WaveformWorker::requestDecode(const QString &filePath)
{
    if (filePath.isEmpty()) return;
    const quint64 reqId = m_latestRequestId.fetch_add(1, std::memory_order_acq_rel) + 1;
    QMetaObject::invokeMethod(
        this,
        "startDecodeOnWorker",
        Qt::QueuedConnection,
        Q_ARG(QString, filePath),
        Q_ARG(quint64, reqId)
    );
}

void WaveformWorker::cancelAll()
{
    m_latestRequestId.fetch_add(1, std::memory_order_acq_rel);
}

void WaveformWorker::shutdown()
{
    m_latestRequestId.fetch_add(1, std::memory_order_acq_rel);
    if (m_timeoutTimer) {
        m_timeoutTimer->stop();
    }
    if (m_decoder) {
        m_decoder->stop();
        delete m_decoder;
        m_decoder = nullptr;
    }
}

void WaveformWorker::ensureDecoderOnThread()
{
    if (!m_decoder) {
        m_decoder = new QAudioDecoder(this);
        QAudioFormat targetFmt;
        targetFmt.setSampleFormat(QAudioFormat::Int16);
        m_decoder->setAudioFormat(targetFmt);

        connect(m_decoder, &QAudioDecoder::bufferReady, this, &WaveformWorker::handleBufferReady);
        connect(m_decoder, &QAudioDecoder::finished, this, &WaveformWorker::handleFinished);
        connect(m_decoder, qOverload<QAudioDecoder::Error>(&QAudioDecoder::error),
                this, &WaveformWorker::handleError);
    }
    if (!m_timeoutTimer) {
        m_timeoutTimer = new QTimer(this);
        m_timeoutTimer->setSingleShot(true);
        connect(m_timeoutTimer, &QTimer::timeout, this, &WaveformWorker::handleTimeout);
    }
}

void WaveformWorker::startDecodeOnWorker(const QString &filePath, quint64 reqId)
{
    if (reqId != m_latestRequestId.load(std::memory_order_acquire)) {
        return; // Newer request superseded this one before starting
    }
    if (!QFileInfo::exists(filePath)) {
        emit waveformReady(filePath, fallbackEnvelope(filePath));
        return;
    }

    ensureDecoderOnThread();
    m_timeoutTimer->stop();
    m_decoder->stop();

    m_activeRequestId = reqId;
    m_activeFile = filePath;
    m_chunkPeaks.clear();
    m_chunkPeaks.reserve(1024);
    m_finalized = false;

    m_decoder->setSource(QUrl::fromLocalFile(filePath));
    m_timeoutTimer->start(3500);
    m_decoder->start();
}

void WaveformWorker::handleBufferReady()
{
    if (!m_decoder || m_finalized) return;
    if (m_activeRequestId != m_latestRequestId.load(std::memory_order_acquire)) {
        m_decoder->stop();
        if (m_timeoutTimer) m_timeoutTimer->stop();
        return;
    }

    while (m_decoder->bufferAvailable()) {
        const QAudioBuffer buf = m_decoder->read();
        const int frames = buf.frameCount();
        const int channels = std::max(1, buf.format().channelCount());
        const int sampleCount = frames * channels;
        if (sampleCount <= 0) continue;

        double sumSq = 0.0;
        float maxAbs = 0.0f;
        int counted = 0;
        const int stride = std::max(1, channels * 2);

        switch (buf.format().sampleFormat()) {
        case QAudioFormat::Int16: {
            const int16_t *ptr = buf.constData<int16_t>();
            for (int i = 0; i < sampleCount; i += stride) {
                float v = 0.0f;
                for (int c = 0; c < channels && (i + c) < sampleCount; ++c) {
                    const float chVal = static_cast<float>(ptr[i + c]) / 32768.0f;
                    if (std::abs(chVal) > std::abs(v)) v = chVal;
                }
                maxAbs = std::max(maxAbs, std::abs(v));
                sumSq += static_cast<double>(v) * v;
                ++counted;
            }
            break;
        }
        case QAudioFormat::Float: {
            const float *ptr = buf.constData<float>();
            for (int i = 0; i < sampleCount; i += stride) {
                float v = 0.0f;
                bool hasFinite = false;
                for (int c = 0; c < channels && (i + c) < sampleCount; ++c) {
                    const float raw = ptr[i + c];
                    if (!std::isfinite(raw)) continue;
                    hasFinite = true;
                    const float clamped = std::clamp(raw, -1.0f, 1.0f);
                    if (std::abs(clamped) > std::abs(v)) v = clamped;
                }
                if (!hasFinite) continue;
                maxAbs = std::max(maxAbs, std::abs(v));
                sumSq += static_cast<double>(v) * v;
                ++counted;
            }
            break;
        }
        case QAudioFormat::Int32: {
            const int32_t *ptr = buf.constData<int32_t>();
            for (int i = 0; i < sampleCount; i += stride) {
                float v = 0.0f;
                for (int c = 0; c < channels && (i + c) < sampleCount; ++c) {
                    const float chVal = static_cast<float>(ptr[i + c]) / 2147483648.0f;
                    if (std::abs(chVal) > std::abs(v)) v = chVal;
                }
                maxAbs = std::max(maxAbs, std::abs(v));
                sumSq += static_cast<double>(v) * v;
                ++counted;
            }
            break;
        }
        case QAudioFormat::UInt8: {
            const uint8_t *ptr = buf.constData<uint8_t>();
            for (int i = 0; i < sampleCount; i += stride) {
                float v = 0.0f;
                for (int c = 0; c < channels && (i + c) < sampleCount; ++c) {
                    const float chVal = (static_cast<float>(ptr[i + c]) - 128.0f) / 128.0f;
                    if (std::abs(chVal) > std::abs(v)) v = chVal;
                }
                maxAbs = std::max(maxAbs, std::abs(v));
                sumSq += static_cast<double>(v) * v;
                ++counted;
            }
            break;
        }
        default:
            break;
        }

        if (counted > 0) {
            const float rms = static_cast<float>(std::sqrt(sumSq / static_cast<double>(counted)));
            const float level = 0.65f * rms + 0.35f * maxAbs;
            if (std::isfinite(level)) {
                m_chunkPeaks.push_back(std::clamp(level, 0.0f, 1.0f));
            }
        }

        if (m_chunkPeaks.size() >= 18000) {
            finalizeCurrent(true);
            return;
        }
    }
}

void WaveformWorker::handleFinished()
{
    finalizeCurrent(true);
}

void WaveformWorker::handleError()
{
    finalizeCurrent(true);
}

void WaveformWorker::handleTimeout()
{
    finalizeCurrent(true);
}

void WaveformWorker::finalizeCurrent(bool allowFallback)
{
    if (m_finalized) return;
    m_finalized = true;

    if (m_timeoutTimer) m_timeoutTimer->stop();
    if (m_decoder) m_decoder->stop();

    if (m_activeRequestId != m_latestRequestId.load(std::memory_order_acquire)) {
        return; // Obsolete track
    }

    if (m_chunkPeaks.size() < 4) {
        if (allowFallback && !m_activeFile.isEmpty()) {
            emit waveformReady(m_activeFile, fallbackEnvelope(m_activeFile));
        }
        return;
    }

    std::vector<float> binned(kWaveformBins, 0.0f);
    const size_t totalChunks = m_chunkPeaks.size();
    float maxBin = 0.001f;

    for (int b = 0; b < kWaveformBins; ++b) {
        const size_t start = (static_cast<size_t>(b) * totalChunks) / kWaveformBins;
        const size_t end   = std::max(start + 1, (static_cast<size_t>(b + 1) * totalChunks) / kWaveformBins);
        float sum = 0.0f;
        float peak = 0.0f;
        size_t count = 0;
        for (size_t idx = start; idx < end && idx < totalChunks; ++idx) {
            const float v = m_chunkPeaks[idx];
            sum += v;
            peak = std::max(peak, v);
            ++count;
        }
        const float avg = (count > 0) ? (sum / static_cast<float>(count)) : 0.0f;
        const float barVal = 0.65f * avg + 0.35f * peak;
        binned[static_cast<size_t>(b)] = barVal;
        maxBin = std::max(maxBin, barVal);
    }

    std::vector<float> sortedBins = binned;
    std::sort(sortedBins.begin(), sortedBins.end());
    const float p10 = sortedBins[static_cast<size_t>(kWaveformBins * 10 / 100)];
    const float p98 = sortedBins[static_cast<size_t>(std::min(kWaveformBins - 1, kWaveformBins * 98 / 100))];
    const float floorRef = p10 * 0.82f;
    const float dynSpan  = std::max(0.001f, p98 - floorRef);
    const bool silentTrack = (maxBin < 0.002f);

    QVariantList result;
    result.reserve(kWaveformBins);
    for (int b = 0; b < kWaveformBins; ++b) {
        double sculpted = 0.08;
        if (!silentTrack) {
            const float rel = std::clamp((binned[static_cast<size_t>(b)] - floorRef) / dynSpan, 0.0f, 1.0f);
            sculpted = static_cast<double>(std::clamp(0.08f + 0.92f * std::pow(rel, 1.32f), 0.08f, 1.0f));
        }
        result.append(sculpted);
    }
    emit waveformReady(m_activeFile, result);
}
