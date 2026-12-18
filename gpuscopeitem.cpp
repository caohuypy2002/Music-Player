#include "gpuscopeitem.h"
#include "audiodspengine.h"

#include <QQuickWindow>
#include <QSGFlatColorMaterial>
#include <QSGGeometry>
#include <QSGGeometryNode>
#include <QSGNode>

#include <algorithm>
#include <cmath>

namespace {

constexpr int kGonioOuterSegs = 48;
constexpr int kGonioInnerSegs = 36;
constexpr int kTrailSlots = 4;

struct ScopeSceneNode : public QSGNode
{
    QSGGeometryNode *gridMain = nullptr;
    QSGGeometryNode *gridBold = nullptr;
    QSGGeometryNode *gonioPeakLoop = nullptr;
    QSGGeometryNode *gonioGlowOffset = nullptr;
    QSGGeometryNode *gonioTrail[kTrailSlots] = {};
    QSGGeometryNode *oscRight = nullptr;
    QSGGeometryNode *oscGlowOffset = nullptr;
    QSGGeometryNode *oscLeftTrail[kTrailSlots] = {};

    static QSGGeometryNode *makeLineNode(unsigned int drawMode, float lineWidth)
    {
        auto *node = new QSGGeometryNode();
        auto *geom = new QSGGeometry(QSGGeometry::defaultAttributes_Point2D(), 0);
        geom->setDrawingMode(drawMode);
        geom->setLineWidth(lineWidth);
        node->setGeometry(geom);
        node->setFlag(QSGNode::OwnsGeometry);

        auto *mat = new QSGFlatColorMaterial();
        node->setMaterial(mat);
        node->setFlag(QSGNode::OwnsMaterial);
        return node;
    }

    static void updateColor(QSGGeometryNode *node, const QColor &col, float alphaScale = 1.0f)
    {
        if (!node) return;
        auto *mat = static_cast<QSGFlatColorMaterial *>(node->material());
        QColor c = col.toRgb();
        c.setAlphaF(std::clamp(c.alphaF() * alphaScale, 0.0f, 1.0f));
        if (mat->color() != c) {
            mat->setColor(c);
            node->markDirty(QSGNode::DirtyMaterial);
        }
    }

    static void setPoints(QSGGeometryNode *node, const QPointF *pts, int count)
    {
        if (!node) return;
        auto *geom = node->geometry();
        if (count <= 0) {
            if (geom->vertexCount() != 0) {
                geom->allocate(0);
                node->markDirty(QSGNode::DirtyGeometry);
            }
            return;
        }
        if (geom->vertexCount() != count) {
            geom->allocate(count);
        }
        auto *v = geom->vertexDataAsPoint2D();
        for (int i = 0; i < count; ++i) {
            v[i].set(static_cast<float>(pts[i].x()), static_cast<float>(pts[i].y()));
        }
        node->markDirty(QSGNode::DirtyGeometry);
    }

    static void setOffsetGlowPoints(QSGGeometryNode *node, const QPointF *pts, int count, float dy)
    {
        if (!node) return;
        auto *geom = node->geometry();
        if (count <= 1) {
            if (geom->vertexCount() != 0) {
                geom->allocate(0);
                node->markDirty(QSGNode::DirtyGeometry);
            }
            return;
        }
        if (geom->vertexCount() != count) {
            geom->allocate(count);
        }
        auto *v = geom->vertexDataAsPoint2D();
        for (int i = 0; i < count; ++i) {
            v[i].set(static_cast<float>(pts[i].x()), static_cast<float>(pts[i].y()) + dy);
        }
        node->markDirty(QSGNode::DirtyGeometry);
    }
};

inline void appendLine(QSGGeometry::Point2D *v, int &idx, float x1, float y1, float x2, float y2)
{
    v[idx++].set(x1, y1);
    v[idx++].set(x2, y2);
}

inline void appendCircle(QSGGeometry::Point2D *v, int &idx, float cx, float cy, float r, int segs)
{
    constexpr float kTwoPi = 6.28318530718f;
    for (int s = 0; s < segs; ++s) {
        const float a0 = (static_cast<float>(s) / segs) * kTwoPi;
        const float a1 = (static_cast<float>(s + 1) / segs) * kTwoPi;
        appendLine(v, idx,
                   cx + std::cos(a0) * r, cy + std::sin(a0) * r,
                   cx + std::cos(a1) * r, cy + std::sin(a1) * r);
    }
}

} // namespace

GpuScopeItem::GpuScopeItem(QQuickItem *parent)
    : QQuickItem(parent)
{
    setFlag(ItemHasContents, true);
    setClip(true);

    m_refreshTimer.setInterval(33);
    connect(&m_refreshTimer, &QTimer::timeout, this, [this]() {
        if (window() && !window()->isActive()) {
            return;
        }
        sampleFrame();
        update();
    });
}

QObject *GpuScopeItem::dspEngine() const
{
    return m_dsp.data();
}

void GpuScopeItem::setDspEngine(QObject *engine)
{
    auto *dsp = qobject_cast<AudioDspEngine *>(engine);
    if (m_dsp == dsp) return;
    m_dsp = dsp;
    clearTrails();
    emit dspEngineChanged();
    syncTimerState();
}

void GpuScopeItem::setMode(int mode)
{
    const int clamped = std::clamp(mode, 0, 3);
    if (m_mode == clamped) return;
    m_mode = clamped;
    m_gridDirty = true;
    clearTrails();
    emit modeChanged();
    update();
}

void GpuScopeItem::setPlaying(bool playing)
{
    if (m_playing == playing) return;
    m_playing = playing;
    if (!m_playing && !m_frozen) {
        clearTrails();
    } else if (m_playing && !m_frozen) {
        sampleFrame();
    }
    emit playingChanged();
    syncTimerState();
    update();
}

void GpuScopeItem::setFrozen(bool frozen)
{
    if (m_frozen == frozen) return;
    m_frozen = frozen;
    emit frozenChanged();
    syncTimerState();
    if (!m_frozen && m_playing) {
        sampleFrame();
    } else if (!m_frozen && !m_playing) {
        clearTrails();
    }
    update();
}

void GpuScopeItem::setTimebaseZoom(int zoom)
{
    const int snapped = (zoom >= 4) ? 4 : (zoom >= 2 ? 2 : 1);
    if (m_timebaseZoom == snapped) return;
    m_timebaseZoom = snapped;
    emit timebaseZoomChanged();
    if (m_playing && !m_frozen) {
        sampleFrame();
    }
    update();
}

void GpuScopeItem::setPeakHoldEnabled(bool enabled)
{
    if (m_peakHoldEnabled == enabled) return;
    m_peakHoldEnabled = enabled;
    emit peakHoldEnabledChanged();
    update();
}

void GpuScopeItem::setLightMode(bool light)
{
    if (m_lightMode == light) return;
    m_lightMode = light;
    clearTrails();
    emit lightModeChanged();
    update();
}

void GpuScopeItem::setActiveVisual(bool active)
{
    if (m_activeVisual == active) return;
    m_activeVisual = active;
    emit activeVisualChanged();
    syncTimerState();
    if (m_activeVisual) {
        sampleFrame();
        update();
    }
}

void GpuScopeItem::setCoreColor(const QColor &c)
{
    if (m_coreColor == c) return;
    m_coreColor = c;
    emit colorsChanged();
    update();
}

void GpuScopeItem::setGlowColor(const QColor &c)
{
    if (m_glowColor == c) return;
    m_glowColor = c;
    emit colorsChanged();
    update();
}

void GpuScopeItem::setAuxColor(const QColor &c)
{
    if (m_auxColor == c) return;
    m_auxColor = c;
    emit colorsChanged();
    update();
}

void GpuScopeItem::setGridColor(const QColor &c)
{
    if (m_gridColor == c) return;
    m_gridColor = c;
    emit colorsChanged();
    update();
}

void GpuScopeItem::setGridBoldColor(const QColor &c)
{
    if (m_gridBoldColor == c) return;
    m_gridBoldColor = c;
    emit colorsChanged();
    update();
}

void GpuScopeItem::clearTrails()
{
    m_trailCount = 0;
    m_trailHead = 0;
    m_oscRightLen = 0;
    m_hasPeakEnv = false;
    std::fill(std::begin(m_gonioPeakEnv), std::end(m_gonioPeakEnv), 0.0f);
    for (int f = 0; f < kTrailFrames; ++f) {
        m_gonioTrailLen[f] = 0;
        m_oscLeftTrailLen[f] = 0;
    }
    update();
}

void GpuScopeItem::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry)
{
    QQuickItem::geometryChange(newGeometry, oldGeometry);
    if (newGeometry.size() != oldGeometry.size()) {
        m_gridDirty = true;
        clearTrails();
        syncTimerState();
        update();
    }
}

void GpuScopeItem::itemChange(ItemChange change, const ItemChangeData &value)
{
    QQuickItem::itemChange(change, value);
    if (change == ItemVisibleHasChanged || change == ItemSceneChange) {
        syncTimerState();
        if (isVisible()) {
            m_gridDirty = true;
            sampleFrame();
            update();
        }
    }
}

void GpuScopeItem::syncTimerState()
{
    const bool wantRun = m_activeVisual && m_playing && !m_frozen && isVisible()
                      && width() >= 40.0 && height() >= 20.0 && !m_dsp.isNull();
    if (wantRun) {
        if (!m_refreshTimer.isActive()) {
            sampleFrame();
            m_refreshTimer.start();
        }
    } else if (m_refreshTimer.isActive()) {
        m_refreshTimer.stop();
    }
}

void GpuScopeItem::sampleFrame()
{
    if (m_frozen) return;
    const float w = static_cast<float>(width());
    const float h = static_cast<float>(height());
    if (w < 40.0f || h < 20.0f) return;

    int pairs = 0;
    if (m_dsp && m_playing) {
        const int want = (m_timebaseZoom >= 4) ? 64
                       : (m_timebaseZoom >= 2 ? 128 : ((m_mode == 3) ? 160 : 256));
        const int stride = (m_timebaseZoom >= 2) ? 1 : 2;
        pairs = m_dsp->copyStereoScopeSamples(m_rawL, m_rawR, want, stride);
    }

    const int slot = m_trailHead;
    m_trailHead = (m_trailHead + 1) % kTrailFrames;
    m_trailCount = std::min(kTrailFrames, m_trailCount + 1);

    if (m_mode == 1) {
        buildGoniometerVertices(4.0f, 4.0f, w - 8.0f, h - 8.0f, pairs, m_gonioTrail[slot]);
        m_gonioTrailLen[slot] = (pairs >= 4) ? std::min(pairs, kGonioPts) : 0;
        m_oscLeftTrailLen[slot] = 0;
        m_oscRightLen = 0;
    } else if (m_mode == 2) {
        m_gonioTrailLen[slot] = 0;
        buildOscilloscopeVertices(4.0f, 4.0f, w - 8.0f, h - 8.0f, pairs,
                                  m_oscLeftTrail[slot], m_oscRightPts, true);
        m_oscLeftTrailLen[slot] = (pairs >= 8) ? std::min(kOscPts, pairs) : 0;
        m_oscRightLen = m_oscLeftTrailLen[slot];
    } else if (m_mode == 3) {
        m_gonioTrailLen[slot] = 0;
        buildOscilloscopeVertices(0.0f, 0.0f, w, h, pairs,
                                  m_oscLeftTrail[slot], m_oscRightPts, false);
        m_oscLeftTrailLen[slot] = (pairs >= 8) ? std::min(kOscPts, pairs) : 0;
        m_oscRightLen = 0;
    } else {
        const float splitX = std::round(w * 0.43f);
        buildGoniometerVertices(4.0f, 4.0f, splitX - 10.0f, h - 8.0f, pairs, m_gonioTrail[slot]);
        m_gonioTrailLen[slot] = (pairs >= 4) ? std::min(pairs, kGonioPts) : 0;
        buildOscilloscopeVertices(splitX + 8.0f, 4.0f, w - splitX - 12.0f, h - 8.0f, pairs,
                                  m_oscLeftTrail[slot], m_oscRightPts, true);
        m_oscLeftTrailLen[slot] = (pairs >= 8) ? std::min(kOscPts, pairs) : 0;
        m_oscRightLen = m_oscLeftTrailLen[slot];
    }
}

void GpuScopeItem::buildGoniometerVertices(float gx, float gy, float gw, float gh, int samplePairs, QPointF *dst)
{
    if (samplePairs < 4) return;
    const float cx = gx + gw * 0.5f;
    const float cy = gy + gh * 0.5f;
    const float rad = std::max(24.0f, std::min(gw, gh) * 0.44f);

    float maxMag = 0.08f;
    for (int i = 0; i < samplePairs; ++i) {
        maxMag = std::max({maxMag, std::abs(m_rawL[i]), std::abs(m_rawR[i])});
    }
    const float autoGain = std::min(2.6f, 0.82f / std::max(0.12f, maxMag));
    const int outCount = std::min(samplePairs, kGonioPts);
    const int startIdx = samplePairs - outCount;
    constexpr float kInvSqrt2 = 0.70710678f;
    constexpr float kTwoPi = 6.28318530718f;
    constexpr float kPi = 3.14159265359f;

    for (int b = 0; b < kPeakEnvBins; ++b) {
        m_gonioPeakEnv[b] *= 0.988f;
    }

    for (int j = 0; j < outCount; ++j) {
        const float lv = m_rawL[startIdx + j] * autoGain;
        const float rv = m_rawR[startIdx + j] * autoGain;
        const float vx = std::clamp((lv - rv) * kInvSqrt2, -1.0f, 1.0f);
        const float vy = std::clamp((lv + rv) * kInvSqrt2, -1.0f, 1.0f);
        dst[j] = QPointF(cx + vx * rad * 0.92f, cy - vy * rad * 0.92f);

        const float mag = std::min(1.0f, std::hypot(vx, vy));
        if (mag > 0.04f) {
            const float ang = std::atan2(-vy, vx) + kPi;
            int bin = static_cast<int>((ang / kTwoPi) * static_cast<float>(kPeakEnvBins));
            bin = std::clamp(bin, 0, kPeakEnvBins - 1);
            m_gonioPeakEnv[bin] = std::max(m_gonioPeakEnv[bin], mag);
            const int prevBin = (bin - 1 + kPeakEnvBins) % kPeakEnvBins;
            const int nextBin = (bin + 1) % kPeakEnvBins;
            m_gonioPeakEnv[prevBin] = std::max(m_gonioPeakEnv[prevBin], mag * 0.78f);
            m_gonioPeakEnv[nextBin] = std::max(m_gonioPeakEnv[nextBin], mag * 0.78f);
        }
    }

    for (int b = 0; b < kPeakEnvBins; ++b) {
        const float a = (static_cast<float>(b) / static_cast<float>(kPeakEnvBins)) * kTwoPi - kPi;
        const float r = std::max(0.03f, m_gonioPeakEnv[b]) * rad * 0.92f;
        m_gonioPeakPts[b] = QPointF(cx + std::cos(a) * r, cy + std::sin(a) * r);
    }
    m_hasPeakEnv = true;
}

void GpuScopeItem::buildOscilloscopeVertices(float ox, float oy, float ow, float oh, int samplePairs,
                                             QPointF *dstL, QPointF *dstR, bool stereo)
{
    const float cy = oy + oh * 0.5f;
    if (samplePairs < 8) return;

    int trig = 0;
    const int searchLimit = std::min(samplePairs - 32, static_cast<int>(samplePairs * 0.45f));
    for (int s = 1; s < searchLimit; ++s) {
        const float prevM = (m_rawL[s - 1] + m_rawR[s - 1]) * 0.5f;
        const float curM = (m_rawL[s] + m_rawR[s]) * 0.5f;
        if (prevM < 0.0f && curM >= 0.0f) {
            trig = s;
            break;
        }
    }

    const int drawLen = std::min(kOscPts, samplePairs - trig);
    float maxAmp = 0.08f;
    for (int a = 0; a < drawLen; ++a) {
        maxAmp = std::max({maxAmp, std::abs(m_rawL[trig + a]), std::abs(m_rawR[trig + a])});
    }
    const float scaleAmp = std::min(2.8f, 0.85f / std::max(0.12f, maxAmp)) * (oh * (stereo ? 0.36f : 0.42f));
    const float denom = static_cast<float>(std::max(1, drawLen - 1));

    for (int i = 0; i < drawLen; ++i) {
        const float px = ox + (static_cast<float>(i) / denom) * ow;
        const float sL = stereo ? m_rawL[trig + i] : (m_rawL[trig + i] + m_rawR[trig + i]) * 0.5f;
        dstL[i] = QPointF(px, cy - std::clamp(sL * scaleAmp, -oh * 0.46f, oh * 0.46f));
        if (stereo && dstR) {
            dstR[i] = QPointF(px, cy - std::clamp(m_rawR[trig + i] * scaleAmp, -oh * 0.46f, oh * 0.46f));
        }
    }

    // Pad remaining slots if samplePairs - trig < kOscPts so trail length stays predictable
    m_oscRightLen = drawLen;
}

QSGNode *GpuScopeItem::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *)
{
    auto *root = static_cast<ScopeSceneNode *>(oldNode);
    const float w = static_cast<float>(width());
    const float h = static_cast<float>(height());
    if (w < 40.0f || h < 20.0f) {
        delete root;
        return nullptr;
    }

    if (!root) {
        root = new ScopeSceneNode();
        root->gridMain = ScopeSceneNode::makeLineNode(QSGGeometry::DrawLines, 1.0f);
        root->gridBold = ScopeSceneNode::makeLineNode(QSGGeometry::DrawLines, 1.2f);
        root->gonioPeakLoop = ScopeSceneNode::makeLineNode(QSGGeometry::DrawLineLoop, 1.2f);
        root->gonioGlowOffset = ScopeSceneNode::makeLineNode(QSGGeometry::DrawLineStrip, 2.5f);
        root->oscRight = ScopeSceneNode::makeLineNode(QSGGeometry::DrawLineStrip, 1.5f);
        root->oscGlowOffset = ScopeSceneNode::makeLineNode(QSGGeometry::DrawLineStrip, 2.5f);

        root->appendChildNode(root->gridMain);
        root->appendChildNode(root->gridBold);
        root->appendChildNode(root->gonioPeakLoop);
        root->appendChildNode(root->gonioGlowOffset);
        for (int t = 0; t < kTrailSlots; ++t) {
            root->gonioTrail[t] = ScopeSceneNode::makeLineNode(QSGGeometry::DrawLineStrip, t == kTrailSlots - 1 ? 1.6f : 1.4f);
            root->appendChildNode(root->gonioTrail[t]);
        }
        root->appendChildNode(root->oscRight);
        root->appendChildNode(root->oscGlowOffset);
        for (int t = 0; t < kTrailSlots; ++t) {
            root->oscLeftTrail[t] = ScopeSceneNode::makeLineNode(QSGGeometry::DrawLineStrip, t == kTrailSlots - 1 ? 1.8f : 1.4f);
            root->appendChildNode(root->oscLeftTrail[t]);
        }
        m_gridDirty = true;
    }

    // Material colors
    ScopeSceneNode::updateColor(root->gridMain, m_gridColor);
    ScopeSceneNode::updateColor(root->gridBold, m_gridBoldColor);
    ScopeSceneNode::updateColor(root->gonioPeakLoop, m_auxColor, m_lightMode ? 0.32f : 0.38f);
    ScopeSceneNode::updateColor(root->oscRight, m_auxColor, m_lightMode ? 0.78f : 0.70f);
    ScopeSceneNode::updateColor(root->gonioGlowOffset, m_glowColor, m_lightMode ? 0.25f : 0.42f);
    ScopeSceneNode::updateColor(root->oscGlowOffset, m_glowColor, m_lightMode ? 0.28f : 0.44f);

    if (m_gridDirty) {
        m_gridDirty = false;
        const bool hasGonio = (m_mode == 0 || m_mode == 1);
        const bool hasOsc = (m_mode == 0 || m_mode == 2);
        const bool isSingle = (m_mode == 3);
        const float splitX = std::round(w * 0.43f);

        int mainLines = 0;
        int boldLines = 0;
        if (hasGonio) {
            mainLines += kGonioInnerSegs + 4; // inner ring + H/V/2x diag
            boldLines += kGonioOuterSegs;
        }
        if (hasOsc) {
            mainLines += 3 + 5; // 3 horizontal + 5 vertical grid lines
            boldLines += 1;     // center zero line
        }
        if (m_mode == 0) {
            boldLines += 1;     // vertical divider
        }
        if (isSingle) {
            mainLines += 9;     // 10 vertical divisions -> 9 interior lines
            boldLines += 1;     // center line
        }

        auto *gm = root->gridMain->geometry();
        gm->allocate(mainLines * 2);
        auto *vm = gm->vertexDataAsPoint2D();
        int im = 0;

        auto *gb = root->gridBold->geometry();
        gb->allocate(boldLines * 2);
        auto *vb = gb->vertexDataAsPoint2D();
        int ib = 0;

        if (hasGonio) {
            const float gx = 4.0f;
            const float gy = 4.0f;
            const float gw = (m_mode == 0) ? (splitX - 10.0f) : (w - 8.0f);
            const float gh = h - 8.0f;
            const float cx = gx + gw * 0.5f;
            const float cy = gy + gh * 0.5f;
            const float rad = std::max(24.0f, std::min(gw, gh) * 0.44f);
            const float diag = rad * 0.70710678f;

            appendCircle(vb, ib, cx, cy, rad, kGonioOuterSegs);
            appendCircle(vm, im, cx, cy, rad * 0.55f, kGonioInnerSegs);
            appendLine(vm, im, cx - rad, cy, cx + rad, cy);
            appendLine(vm, im, cx, cy - rad, cx, cy + rad);
            appendLine(vm, im, cx - diag, cy - diag, cx + diag, cy + diag);
            appendLine(vm, im, cx - diag, cy + diag, cx + diag, cy - diag);
        }

        if (hasOsc) {
            const float ox = (m_mode == 0) ? (splitX + 8.0f) : 4.0f;
            const float oy = 4.0f;
            const float ow = (m_mode == 0) ? (w - splitX - 12.0f) : (w - 8.0f);
            const float oh = h - 8.0f;
            for (int r = 1; r <= 3; ++r) {
                const float ry = oy + (oh * r) / 4.0f;
                appendLine(vm, im, ox, ry, ox + ow, ry);
            }
            for (int c = 1; c < 6; ++c) {
                const float rx = ox + (ow * c) / 6.0f;
                appendLine(vm, im, rx, oy + 8.0f, rx, oy + oh - 8.0f);
            }
            appendLine(vb, ib, ox, oy + oh * 0.5f, ox + ow, oy + oh * 0.5f);
        }

        if (m_mode == 0) {
            appendLine(vb, ib, splitX, 10.0f, splitX, h - 10.0f);
        }

        if (isSingle) {
            for (int d = 1; d < 10; ++d) {
                const float gx = (static_cast<float>(d) / 10.0f) * w;
                appendLine(vm, im, gx, 0.0f, gx, h);
            }
            appendLine(vb, ib, 0.0f, h * 0.5f, w, h * 0.5f);
        }

        root->gridMain->markDirty(QSGNode::DirtyGeometry);
        root->gridBold->markDirty(QSGNode::DirtyGeometry);
    }

    const bool showLiveSignal = m_playing || m_frozen;
    if ((m_mode == 0 || m_mode == 1) && m_peakHoldEnabled && m_hasPeakEnv && showLiveSignal) {
        ScopeSceneNode::setPoints(root->gonioPeakLoop, m_gonioPeakPts, kPeakEnvBins);
    } else {
        ScopeSceneNode::setPoints(root->gonioPeakLoop, nullptr, 0);
    }

    // Phosphor trail ages: Light Mode renders crisp ink (only newest frame), Dark Mode decays 4 historical frames
    const float trailAlphas[kTrailSlots] = { 0.14f, 0.24f, 0.40f, 1.0f };
    const int newestSlot = (m_trailHead + kTrailSlots - 1) % kTrailSlots;
    const int activeHistory = m_lightMode ? 1 : m_trailCount;

    for (int ageOffset = 0; ageOffset < kTrailSlots; ++ageOffset) {
        // ageOffset 0 = oldest slot, kTrailSlots-1 = newest slot
        const int stepsBack = kTrailSlots - 1 - ageOffset;
        const bool slotValid = (stepsBack < activeHistory) && showLiveSignal;
        const int srcSlot = (newestSlot - stepsBack + kTrailSlots) % kTrailSlots;
        const bool isNewest = (ageOffset == kTrailSlots - 1);

        const QColor col = isNewest ? m_coreColor : m_glowColor;
        const float alphaScale = isNewest ? 1.0f : trailAlphas[ageOffset];

        ScopeSceneNode::updateColor(root->gonioTrail[ageOffset], col, alphaScale);
        ScopeSceneNode::updateColor(root->oscLeftTrail[ageOffset], col, alphaScale);

        if (slotValid && m_gonioTrailLen[srcSlot] >= 2) {
            ScopeSceneNode::setPoints(root->gonioTrail[ageOffset], m_gonioTrail[srcSlot], m_gonioTrailLen[srcSlot]);
        } else {
            ScopeSceneNode::setPoints(root->gonioTrail[ageOffset], nullptr, 0);
        }

        if (slotValid && m_oscLeftTrailLen[srcSlot] >= 2) {
            ScopeSceneNode::setPoints(root->oscLeftTrail[ageOffset], m_oscLeftTrail[srcSlot], m_oscLeftTrailLen[srcSlot]);
        } else {
            ScopeSceneNode::setPoints(root->oscLeftTrail[ageOffset], nullptr, 0);
        }
    }

    // Glow offset ribbon & right channel trace on newest frame
    if (showLiveSignal && m_trailCount > 0 && m_gonioTrailLen[newestSlot] >= 2) {
        ScopeSceneNode::setOffsetGlowPoints(root->gonioGlowOffset, m_gonioTrail[newestSlot], m_gonioTrailLen[newestSlot], 1.0f);
    } else {
        ScopeSceneNode::setPoints(root->gonioGlowOffset, nullptr, 0);
    }

    if (showLiveSignal && m_trailCount > 0 && m_oscLeftTrailLen[newestSlot] >= 2) {
        ScopeSceneNode::setOffsetGlowPoints(root->oscGlowOffset, m_oscLeftTrail[newestSlot], m_oscLeftTrailLen[newestSlot], 1.0f);
    } else if (m_mode == 2 || m_mode == 3) {
        const float ox = (m_mode == 3) ? 0.0f : 4.0f;
        const float ow = (m_mode == 3) ? w : (w - 8.0f);
        const QPointF flat[2] = { QPointF(ox, h * 0.5f), QPointF(ox + ow, h * 0.5f) };
        ScopeSceneNode::updateColor(root->oscLeftTrail[kTrailSlots - 1], m_coreColor, 0.45f);
        ScopeSceneNode::setPoints(root->oscLeftTrail[kTrailSlots - 1], flat, 2);
        ScopeSceneNode::setPoints(root->oscGlowOffset, nullptr, 0);
    } else {
        ScopeSceneNode::setPoints(root->oscGlowOffset, nullptr, 0);
    }

    if (showLiveSignal && m_oscRightLen >= 2 && (m_mode == 0 || m_mode == 2)) {
        ScopeSceneNode::setPoints(root->oscRight, m_oscRightPts, m_oscRightLen);
    } else {
        ScopeSceneNode::setPoints(root->oscRight, nullptr, 0);
    }

    return root;
}
