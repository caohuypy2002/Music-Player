#ifndef CUSTOMIMAGE_H
#define CUSTOMIMAGE_H
#include <QPixmap>
#include <QPainter>
#include <QPixmapCache>
#include <QPointF>
#include <QQuickPaintedItem>
#include <QTimer>

class CircleHitMask : public QObject
{
    Q_OBJECT
    Q_PROPERTY(qreal diameter READ diameter WRITE setDiameter NOTIFY diameterChanged)
public:
    explicit CircleHitMask(QObject *parent = nullptr) : QObject(parent) {}
    qreal diameter() const { return m_diameter; }
    void setDiameter(qreal d) {
        if (qAbs(m_diameter - d) > 0.01) {
            m_diameter = d;
            emit diameterChanged();
        }
    }
    Q_INVOKABLE bool contains(const QPointF &point) const {
        if (m_diameter <= 0.0) return false;
        const qreal r = m_diameter * 0.5;
        const qreal dx = point.x() - r;
        const qreal dy = point.y() - r;
        return (dx * dx + dy * dy) <= (r * r);
    }
signals:
    void diameterChanged();
private:
    qreal m_diameter = 0.0;
};

class CustomImage: public QQuickPaintedItem
{
    Q_OBJECT
    Q_PROPERTY(QPixmap pixmap READ pixmap WRITE setPixmap NOTIFY pixmapChanged)
    Q_PROPERTY(qreal radius READ radius WRITE setRadius NOTIFY radiusChanged)
    Q_PROPERTY(bool circular READ isCircular WRITE setCircular NOTIFY circularChanged)
public:
    CustomImage(QQuickItem *parent = nullptr);
    void paint(QPainter *painter) override;
    QPixmap pixmap() const { return m_pixmap; }
    void setPixmap(const QPixmap &pix) {
        const bool diff = (m_pixmap.cacheKey() != pix.cacheKey())
                          || (m_pixmap.size() != pix.size())
                          || (m_pixmap.isNull() != pix.isNull());
        if (diff) {
            m_pixmap = pix;
            update();
            emit pixmapChanged();
        }
    }
    qreal radius() const { return m_radius; }
    void setRadius(qreal r) {
        if (qAbs(m_radius - r) > 0.001) {
            m_radius = r;
            update();
            emit radiusChanged();
        }
    }
    bool isCircular() const { return m_isCircular; }
    void setCircular(bool c) {
        if (m_isCircular != c) {
            m_isCircular = c;
            update();
            emit circularChanged();
        }
    }
signals:
    void pixmapChanged();
    void radiusChanged();
    void circularChanged();
protected:
    void geometryChange(const QRectF &newGeometry, const QRectF &oldGeometry) override;
    void itemChange(ItemChange change, const ItemChangeData &value) override;
private:
    QPixmap m_pixmap;
    qreal m_radius = 20.0;
    bool m_isCircular = false;
    QTimer m_resizeTimer;
};

#endif // CUSTOMIMAGE_H
