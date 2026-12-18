#ifndef GPUSCOPEITEM_H
#define GPUSCOPEITEM_H

#include <QColor>
#include <QPointer>
#include <QPointF>
#include <QQuickItem>
#include <QTimer>

class AudioDspEngine;

class GpuScopeItem : public QQuickItem
{
    Q_OBJECT
    Q_PROPERTY(QObject *dspEngine READ dspEngine WRITE setDspEngine NOTIFY dspEngineChanged)
    Q_PROPERTY(int mode READ mode WRITE setMode NOTIFY modeChanged)
    Q_PROPERTY(bool playing READ playing WRITE setPlaying NOTIFY playingChanged)
    Q_PROPERTY(bool lightMode READ lightMode WRITE setLightMode NOTIFY lightModeChanged)
    Q_PROPERTY(bool activeVisual READ activeVisual WRITE setActiveVisual NOTIFY activeVisualChanged)
    Q_PROPERTY(QColor coreColor READ coreColor WRITE setCoreColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor glowColor READ glowColor WRITE setGlowColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor auxColor READ auxColor WRITE setAuxColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor gridColor READ gridColor WRITE setGridColor NOTIFY colorsChanged)
    Q_PROPERTY(QColor gridBoldColor READ gridBoldColor WRITE setGridBoldColor NOTIFY colorsChanged)
    Q_PROPERTY(bool frozen READ frozen WRITE setFrozen NOTIFY frozenChanged)
    Q_PROPERTY(int timebaseZoom READ timebaseZoom WRITE setTimebaseZoom NOTIFY timebaseZoomChanged)
    Q_PROPERTY(bool peakHoldEnabled READ peakHoldEnabled WRITE setPeakHoldEnabled NOTIFY peakHoldEnabledChanged)

public:
    explicit GpuScopeItem(QQuickItem *parent = nullptr);

    QObject *dspEngine() const;
    void setDspEngine(QObject *engine);

    int mode() const { return m_mode; }
    void setMode(int mode);

    bool playing() const { return m_playing; }
    void setPlaying(bool playing);

    bool lightMode() const { return m_lightMode; }
    void setLightMode(bool light);

    bool activeVisual() const { return m_activeVisual; }
    void setActiveVisual(bool active);

    QColor coreColor() const { return m_coreColor; }
    void setCoreColor(const QColor &c);

    QColor glowColor() const { return m_glowColor; }
    void setGlowColor(const QColor &c);

    QColor auxColor() const { return m_auxColor; }
    void setAuxColor(const QColor &c);

    QColor gridColor() const { return m_gridColor; }
    void setGridColor(const QColor &c);

    QColor gridBoldColor() const { return m_gridBoldColor; }
    void setGridBoldColor(const QColor &c);

    bool frozen() const { return m_frozen; }
    void setFrozen(bool frozen);

    int timebaseZoom() const { return m_timebaseZoom; }
    void setTimebaseZoom(int zoom);

    bool peakHoldEnabled() const { return m_peakHoldEnabled; }
    void setPeakHoldEnabled(bool enabled);

    Q_INVOKABLE void clearTrails();

protected:
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *data) override;
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;
    void itemChange(ItemChange change, const ItemChangeData &value) override;

signals:
    void dspEngineChanged();
    void modeChanged();
    void playingChanged();
    void lightModeChanged();
    void activeVisualChanged();
    void colorsChanged();
    void frozenChanged();
    void timebaseZoomChanged();
    void peakHoldEnabledChanged();

private:
    static constexpr int kMaxSamples = 256;
    static constexpr int kGonioPts = 180;
    static constexpr int kOscPts = 148;
    static constexpr int kTrailFrames = 4;
    static constexpr int kPeakEnvBins = 72;

    void syncTimerState();
    void sampleFrame();
    void buildGoniometerVertices(float gx, float gy, float gw, float gh, int samplePairs, QPointF *dst);
    void buildOscilloscopeVertices(float ox, float oy, float ow, float oh, int samplePairs,
                                   QPointF *dstL, QPointF *dstR, bool stereo);

    QPointer<AudioDspEngine> m_dsp;
    QTimer m_refreshTimer;

    int m_mode = 0; // 0: SPLIT, 1: GONIOMETER, 2: OSCILLOSCOPE, 3: SINGLE_WAVE
    bool m_playing = false;
    bool m_lightMode = false;
    bool m_activeVisual = true;
    bool m_frozen = false;
    int m_timebaseZoom = 1;
    bool m_peakHoldEnabled = true;

    QColor m_coreColor = QColor(QStringLiteral("#6EE7B7"));
    QColor m_glowColor = QColor(QStringLiteral("#10B981"));
    QColor m_auxColor = QColor(QStringLiteral("#38BDF8"));
    QColor m_gridColor = QColor(148, 163, 184, 36);
    QColor m_gridBoldColor = QColor(148, 163, 184, 62);

    float m_rawL[kMaxSamples]{};
    float m_rawR[kMaxSamples]{};

    QPointF m_gonioTrail[kTrailFrames][kGonioPts]{};
    int m_gonioTrailLen[kTrailFrames]{};

    QPointF m_oscLeftTrail[kTrailFrames][kOscPts]{};
    int m_oscLeftTrailLen[kTrailFrames]{};

    QPointF m_oscRightPts[kOscPts]{};
    int m_oscRightLen = 0;

    float m_gonioPeakEnv[kPeakEnvBins]{};
    QPointF m_gonioPeakPts[kPeakEnvBins]{};
    bool m_hasPeakEnv = false;

    int m_trailHead = 0;
    int m_trailCount = 0;
    bool m_gridDirty = true;
};

#endif // GPUSCOPEITEM_H
