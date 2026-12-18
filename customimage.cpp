#include "customimage.h"
#include <QPainter>
#include <QPainterPath>

CustomImage::CustomImage(QQuickItem* parent)
    : QQuickPaintedItem(parent)
{
    setPerformanceHint(QQuickPaintedItem::FastFBOResizing, true);
    setMipmap(true);
    m_resizeTimer.setSingleShot(true);
    m_resizeTimer.setInterval(65);
    connect(&m_resizeTimer, &QTimer::timeout, this, [this]() {
        if (width() <= 512.0 && height() <= 512.0 && !textureSize().isEmpty()) {
            setTextureSize(QSize());
        }
        if (!m_pixmap.isNull() && isVisible() && width() > 0.5 && height() > 0.5) {
            update();
        }
    });
}

void CustomImage::geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry)
{
    const bool sizeChanged = (newGeometry.size() != oldGeometry.size());
    const bool isContinuousResize = sizeChanged
                                    && oldGeometry.width() >= 1.0 && oldGeometry.height() >= 1.0
                                    && newGeometry.width() > 0.5 && newGeometry.height() > 0.5;

    // Update/lock textureSize BEFORE QQuickPaintedItem::geometryChange so continuous drag-resize
    // never marks DirtyContent on every pixel step when textureSize() would otherwise be empty.
    if (newGeometry.width() > 512.0 || newGeometry.height() > 512.0) {
        const qreal aspect = (newGeometry.height() > 0.5) ? (newGeometry.width() / newGeometry.height()) : 1.0;
        auto snap64 = [](qreal v) { return qMax(64, ((qRound(v) + 32) / 64) * 64); };
        const int tw = (aspect >= 1.0) ? 512 : qMin(512, snap64(512.0 * aspect));
        const int th = (aspect >= 1.0) ? qMin(512, snap64(512.0 / aspect)) : 512;
        if (textureSize() != QSize(tw, th)) {
            setTextureSize(QSize(tw, th));
        }
    } else if (isContinuousResize && !m_pixmap.isNull()) {
        if (textureSize() != QSize(256, 256)) {
            setTextureSize(QSize(256, 256));
        }
    } else if (!textureSize().isEmpty()) {
        setTextureSize(QSize());
    }

    QQuickPaintedItem::geometryChange(newGeometry, oldGeometry);
    if (!sizeChanged)
        return;

    if (newGeometry.width() > 0.5 && newGeometry.height() > 0.5 && !m_pixmap.isNull()) {
        if (oldGeometry.width() < 1.0 || oldGeometry.height() < 1.0) {
            update();
        } else {
            m_resizeTimer.start();
        }
    }
}

void CustomImage::itemChange(ItemChange change, const ItemChangeData &value)
{
    QQuickPaintedItem::itemChange(change, value);
    if ((change == ItemVisibleHasChanged && value.boolValue)
        || (change == ItemSceneChange && value.window != nullptr)
        || (change == ItemParentHasChanged && value.item != nullptr)) {
        if (width() > 0.5 && height() > 0.5 && !m_pixmap.isNull()) {
            update();
        }
    }
}

void CustomImage::paint(QPainter *painter)
{
    if (m_pixmap.isNull())
        return;

    painter->setRenderHint(QPainter::Antialiasing, true);
    painter->setRenderHint(QPainter::SmoothPixmapTransform, true);

    QPainterPath path;
    if (m_isCircular || m_radius >= width() / 2.0 - 1.0) {
        path.addEllipse(boundingRect());
    } else {
        path.addRoundedRect(boundingRect(), m_radius, m_radius);
    }

    painter->setClipPath(path);

    // Aspect-ratio fill using QPixmapCache (256x256 thumbnail) so QPixmaps are purged before QGuiApplication teardown
    QRectF target = boundingRect();
    QPixmap srcPix = m_pixmap;
    if (target.width() <= 280.0 && target.height() <= 280.0
        && (m_pixmap.width() > 320 || m_pixmap.height() > 320)) {
        const QString cacheKey = QStringLiteral("auralis_ci_%1").arg(m_pixmap.cacheKey());
        QPixmap cachedThumb;
        if (QPixmapCache::find(cacheKey, &cachedThumb)) {
            srcPix = cachedThumb;
        } else {
            srcPix = m_pixmap.scaled(256, 256, Qt::KeepAspectRatioByExpanding, Qt::SmoothTransformation);
            QPixmapCache::insert(cacheKey, srcPix);
        }
    }

    QSize pixSize = srcPix.size();
    if (pixSize.width() > 0 && pixSize.height() > 0 && target.height() > 0) {
        qreal targetRatio = target.width() / target.height();
        qreal pixRatio = (qreal)pixSize.width() / (qreal)pixSize.height();
        QRectF srcRect;
        if (pixRatio > targetRatio) {
            qreal newW = pixSize.height() * targetRatio;
            srcRect = QRectF((pixSize.width() - newW) / 2.0, 0, newW, pixSize.height());
        } else {
            qreal newH = pixSize.width() / targetRatio;
            srcRect = QRectF(0, (pixSize.height() - newH) / 2.0, pixSize.width(), newH);
        }
        painter->drawPixmap(target.toRect(), srcPix, srcRect.toRect());
    } else {
        painter->drawPixmap(target.toRect(), srcPix);
    }
}
