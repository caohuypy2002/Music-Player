#ifndef WAVEFORMWORKER_H
#define WAVEFORMWORKER_H

#include <QObject>
#include <QString>
#include <QVariantList>
#include <atomic>
#include <vector>

class QAudioDecoder;
class QTimer;

class WaveformWorker : public QObject
{
    Q_OBJECT
public:
    static constexpr int kWaveformBins = 96;

    explicit WaveformWorker(QObject *parent = nullptr);
    ~WaveformWorker() override;

    static QVariantList fallbackEnvelope(const QString &filePath);

    // Thread-safe call from GUI thread
    void requestDecode(const QString &filePath);
    void cancelAll();

public slots:
    void shutdown();

signals:
    void waveformReady(const QString &filePath, const QVariantList &bins);

private slots:
    void startDecodeOnWorker(const QString &filePath, quint64 reqId);
    void handleBufferReady();
    void handleFinished();
    void handleError();
    void handleTimeout();

private:
    void ensureDecoderOnThread();
    void finalizeCurrent(bool allowFallback);

    std::atomic<quint64> m_latestRequestId{0};
    quint64 m_activeRequestId = 0;
    QString m_activeFile;
    QAudioDecoder *m_decoder = nullptr;
    QTimer *m_timeoutTimer = nullptr;
    std::vector<float> m_chunkPeaks;
    bool m_finalized = false;
};

#endif // WAVEFORMWORKER_H
