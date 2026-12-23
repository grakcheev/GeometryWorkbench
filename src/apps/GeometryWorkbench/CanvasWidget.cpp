#include "CanvasWidget.h"

#include <QMouseEvent>
#include <QPainter>
#include <QPainterPath>
#include <QPolygonF>
#include <QtGlobal>

#include <algorithm>
#include <cmath>

#include <geometry_qt/conversion.h>

namespace {

constexpr double kPickRadius = 8.0;

QPointF mousePos(QMouseEvent* event) {
#if QT_VERSION >= QT_VERSION_CHECK(6, 0, 0)
    return event->position();
#else
    return event->localPos();
#endif
}

bool isPolygonOperationMode(CanvasWidget::Mode mode) {
    return mode == CanvasWidget::Mode::Intersection ||
           mode == CanvasWidget::Mode::Union ||
           mode == CanvasWidget::Mode::Difference;
}

} // namespace

CanvasWidget::CanvasWidget(QWidget* parent)
    : QWidget(parent) {
    setMouseTracking(true);
}

void CanvasWidget::setMode(Mode mode) {
    mode_ = mode;
    clear();
}

void CanvasWidget::setOnline(bool value) {
    online_ = value;

    if (online_) {
        recompute();
    }

    update();
}

void CanvasWidget::setShowCircles(bool value) {
    showCircles_ = value;
    update();
}

void CanvasWidget::setT(double value) {
    if (value < 0.0) {
        value = 0.0;
    }

    if (value > 1.0) {
        value = 1.0;
    }

    t_ = value;
    update();
}

void CanvasWidget::addContour() {
    if (mode_ != Mode::PointInArbitrary) {
        return;
    }

    if (arbitraryStage_ != ArbitraryStage::InputContours) {
        return;
    }

    if (arbitraryContours_.empty()) {
        arbitraryContours_.push_back({});
        currentContour_ = 0;
        update();
        return;
    }

    if (currentContour_ >= 0 &&
        currentContour_ < static_cast<int>(arbitraryContours_.size()) &&
        arbitraryContours_[static_cast<size_t>(currentContour_)].size() >= 3) {
        arbitraryContours_.push_back({});
        currentContour_ = static_cast<int>(arbitraryContours_.size()) - 1;
    }

    update();
}

void CanvasWidget::calculate() {
    if (isPolygonOperationMode(mode_)) {
        advancePolygonStage();
    } else if (mode_ == Mode::PointInConvex) {
        advanceConvexStage();
    } else if (mode_ == Mode::PointInArbitrary) {
        if (arbitraryStage_ == ArbitraryStage::InputContours) {
            finishArbitraryInput();
        } else {
            recomputePointResults();
        }
    } else {
        recompute();
    }

    update();
}

void CanvasWidget::clear() {
    points_.clear();
    dragged_ = -1;

    hasOrientation_ = false;
    orientationValue_ = geometry::Orientation::Collinear;

    hasIntersection_ = false;

    hull_.clear();
    triangles_.clear();

    rawA_.clear();
    rawB_.clear();
    hullA_.clear();
    hullB_.clear();

    resultPieces_.clear();

    opStage_ = OpStage::InputA;
    opDragged_ = OpDrag();

    convexRaw_.clear();
    convexPoly_.clear();
    convexQuery_ = geometry::Point{};
    hasConvexQuery_ = false;
    convexResult_ = geometry::PointInConvexResult::Outside;
    hasConvexResult_ = false;
    convexStage_ = ConvexStage::InputVertices;
    convexDrag_ = -1;

    arbitraryContours_.clear();
    arbitraryContours_.push_back({});
    currentContour_ = 0;
    arbitraryStage_ = ArbitraryStage::InputContours;
    arbitraryQuery_ = geometry::Point{};
    hasArbitraryQuery_ = false;
    arbitraryResult_ = geometry::PointInPolygonResult::Outside;
    hasArbitraryResult_ = false;
    arbitraryDrag_ = ContourDrag();

    update();
}

geometry::Point CanvasWidget::toModel(QPointF screen) const {
    return geometry_qt::toModel(screen, height());
}

QPointF CanvasWidget::toScreen(geometry::Point model) const {
    return geometry_qt::toScreen(model, height());
}

int CanvasWidget::findPoint(QPointF screen) const {
    int result = -1;
    double bestDistance = kPickRadius;

    for (size_t i = 0; i < points_.size(); ++i) {
        const QPointF p = toScreen(points_[i]);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            bestDistance = distance;
            result = static_cast<int>(i);
        }
    }

    return result;
}

CanvasWidget::OpDrag CanvasWidget::findOpPoint(QPointF screen) const {
    OpDrag result;
    double bestDistance = kPickRadius;

    for (size_t i = 0; i < rawA_.size(); ++i) {
        const QPointF p = toScreen(rawA_[i]);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            bestDistance = distance;
            result.list = 0;
            result.index = static_cast<int>(i);
        }
    }

    for (size_t i = 0; i < rawB_.size(); ++i) {
        const QPointF p = toScreen(rawB_[i]);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            result.list = 1;
            result.index = static_cast<int>(i);
        }
    }

    return result;
}

int CanvasWidget::findConvexPoint(QPointF screen) const {
    double bestDistance = kPickRadius;

    if (convexStage_ == ConvexStage::PointMode && hasConvexQuery_) {
        const QPointF p = toScreen(convexQuery_);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            return -2;
        }
    }

    int result = -1;

    for (size_t i = 0; i < convexRaw_.size(); ++i) {
        const QPointF p = toScreen(convexRaw_[i]);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            bestDistance = distance;
            result = static_cast<int>(i);
        }
    }

    return result;
}

CanvasWidget::ContourDrag CanvasWidget::findArbitraryPoint(QPointF screen) const {
    ContourDrag result;
    double bestDistance = kPickRadius;

    if (arbitraryStage_ == ArbitraryStage::PointMode && hasArbitraryQuery_) {
        const QPointF p = toScreen(arbitraryQuery_);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            result.query = true;
            return result;
        }
    }

    for (size_t c = 0; c < arbitraryContours_.size(); ++c) {
        const auto& contour = arbitraryContours_[c];

        for (size_t i = 0; i < contour.size(); ++i) {
            const QPointF p = toScreen(contour[i]);

            const double dx = p.x() - screen.x();
            const double dy = p.y() - screen.y();
            const double distance = std::sqrt(dx * dx + dy * dy);

            if (distance <= bestDistance) {
                bestDistance = distance;
                result.contour = static_cast<int>(c);
                result.index = static_cast<int>(i);
                result.query = false;
                return result;
            }
        }
    }

    return result;
}

void CanvasWidget::recompute() {
    hasOrientation_ = false;
    hasIntersection_ = false;

    if (mode_ == Mode::Orientation) {
        if (points_.size() == 3) {
            orientationValue_ = geometry::orientation(
                points_[0],
                points_[1],
                points_[2]
            );

            hasOrientation_ = true;
        }
    } else if (mode_ == Mode::SegmentIntersection) {
        if (points_.size() == 4) {
            intersection_ = geometry::intersectSegments(
                points_[0],
                points_[1],
                points_[2],
                points_[3]
            );

            hasIntersection_ = true;
        }
    } else if (mode_ == Mode::ConvexHull) {
        hull_ = geometry::convexHull(points_);
    } else if (mode_ == Mode::Delaunay) {
        triangles_ = geometry::delaunayTriangulate(points_);
    } else if (isPolygonOperationMode(mode_)) {
        recomputePolygons();
    } else if (mode_ == Mode::PointInConvex ||
               mode_ == Mode::PointInArbitrary) {
        recomputePointResults();
    }
}

void CanvasWidget::recomputePolygons() {
    if (rawA_.size() >= 3) {
        hullA_ = geometry::convexHull(rawA_);
    } else {
        hullA_.clear();
    }

    if (rawB_.size() >= 3) {
        hullB_ = geometry::convexHull(rawB_);
    } else {
        hullB_.clear();
    }

    if (opStage_ == OpStage::Ready &&
        hullA_.size() >= 3 &&
        hullB_.size() >= 3) {
        resultPieces_ = geometry::convexBooleanOp(
            hullA_,
            hullB_,
            currentOp()
        );
    } else {
        resultPieces_.clear();
    }
}

void CanvasWidget::recomputePointResults() {
    if (mode_ == Mode::PointInConvex) {
        if (convexRaw_.size() >= 3) {
            convexPoly_ = geometry::convexHull(convexRaw_);
        } else {
            convexPoly_.clear();
        }

        if (convexStage_ == ConvexStage::PointMode &&
            hasConvexQuery_ &&
            convexPoly_.size() >= 3) {
            convexResult_ = geometry::classifyPointInConvexPolygon(
                convexPoly_,
                convexQuery_,
                5.0
            );

            hasConvexResult_ = true;
        } else {
            hasConvexResult_ = false;
        }
    } else if (mode_ == Mode::PointInArbitrary) {
        if (arbitraryStage_ == ArbitraryStage::PointMode &&
            hasArbitraryQuery_) {
            arbitraryResult_ = geometry::classifyPointInPolygon(
                arbitraryContours_,
                arbitraryQuery_,
                5.0
            );

            hasArbitraryResult_ = true;
        } else {
            hasArbitraryResult_ = false;
        }
    }
}

void CanvasWidget::advancePolygonStage() {
    if (!isPolygonOperationMode(mode_)) {
        return;
    }

    if (opStage_ == OpStage::InputA) {
        if (rawA_.size() >= 3) {
            hullA_ = geometry::convexHull(rawA_);
            opStage_ = OpStage::InputB;
        }
    } else if (opStage_ == OpStage::InputB) {
        if (rawB_.size() >= 3) {
            hullB_ = geometry::convexHull(rawB_);
            opStage_ = OpStage::Ready;
            recomputePolygons();
        }
    } else {
        recomputePolygons();
    }
}

void CanvasWidget::advanceConvexStage() {
    if (mode_ != Mode::PointInConvex) {
        return;
    }

    if (convexStage_ == ConvexStage::InputVertices) {
        if (convexRaw_.size() >= 3) {
            convexPoly_ = geometry::convexHull(convexRaw_);
            convexStage_ = ConvexStage::PointMode;
        }
    } else {
        recomputePointResults();
    }
}

void CanvasWidget::finishArbitraryInput() {
    if (mode_ != Mode::PointInArbitrary) {
        return;
    }

    if (arbitraryStage_ != ArbitraryStage::InputContours) {
        recomputePointResults();
        return;
    }

    std::vector<std::vector<geometry::Point>> validContours;

    for (const auto& contour : arbitraryContours_) {
        if (contour.size() >= 3) {
            validContours.push_back(contour);
        }
    }

    if (validContours.empty()) {
        return;
    }

    arbitraryContours_ = std::move(validContours);
    currentContour_ = -1;
    arbitraryStage_ = ArbitraryStage::PointMode;

    recomputePointResults();
}

void CanvasWidget::markStaleIfOffline() {
    if (!online_) {
        hasOrientation_ = false;
        hasIntersection_ = false;
        resultPieces_.clear();
        hasConvexResult_ = false;
        hasArbitraryResult_ = false;
    }
}

geometry::ConvexBooleanOp CanvasWidget::currentOp() const {
    if (mode_ == Mode::Intersection) {
        return geometry::ConvexBooleanOp::Intersection;
    }

    if (mode_ == Mode::Union) {
        return geometry::ConvexBooleanOp::Union;
    }

    return geometry::ConvexBooleanOp::Difference;
}

void CanvasWidget::mousePressEvent(QMouseEvent* event) {
    if (event->button() != Qt::LeftButton) {
        return;
    }

    const QPointF pos = mousePos(event);

    if (isPolygonOperationMode(mode_)) {
        const OpDrag existing = findOpPoint(pos);

        if (existing.list >= 0) {
            opDragged_ = existing;
            return;
        }

        if (opStage_ == OpStage::InputA) {
            rawA_.push_back(toModel(pos));
            opDragged_.list = 0;
            opDragged_.index = static_cast<int>(rawA_.size() - 1);

            if (online_) {
                recompute();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (opStage_ == OpStage::InputB) {
            rawB_.push_back(toModel(pos));
            opDragged_.list = 1;
            opDragged_.index = static_cast<int>(rawB_.size() - 1);

            if (online_) {
                recompute();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInConvex) {
        const int hit = findConvexPoint(pos);

        if (hit == -2) {
            convexDrag_ = -2;
            return;
        }

        if (hit >= 0) {
            convexDrag_ = hit;
            return;
        }

        if (convexStage_ == ConvexStage::InputVertices) {
            convexRaw_.push_back(toModel(pos));
            convexDrag_ = static_cast<int>(convexRaw_.size()) - 1;

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (convexStage_ == ConvexStage::PointMode) {
            convexQuery_ = toModel(pos);
            hasConvexQuery_ = true;
            convexDrag_ = -2;

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInArbitrary) {
        const ContourDrag hit = findArbitraryPoint(pos);

        if (hit.query) {
            arbitraryDrag_ = hit;
            return;
        }

        if (hit.contour >= 0) {
            arbitraryDrag_ = hit;
            return;
        }

        if (arbitraryStage_ == ArbitraryStage::InputContours) {
            if (arbitraryContours_.empty() ||
                currentContour_ < 0 ||
                currentContour_ >= static_cast<int>(arbitraryContours_.size())) {
                arbitraryContours_.push_back({});
                currentContour_ = static_cast<int>(arbitraryContours_.size()) - 1;
            }

            arbitraryContours_[static_cast<size_t>(currentContour_)].push_back(toModel(pos));

            arbitraryDrag_.contour = currentContour_;
            arbitraryDrag_.index =
                static_cast<int>(
                    arbitraryContours_[static_cast<size_t>(currentContour_)].size() - 1
                );

            arbitraryDrag_.query = false;

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (arbitraryStage_ == ArbitraryStage::PointMode) {
            arbitraryQuery_ = toModel(pos);
            hasArbitraryQuery_ = true;

            arbitraryDrag_ = ContourDrag();
            arbitraryDrag_.query = true;

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    const int index = findPoint(pos);

    if (index >= 0) {
        dragged_ = index;
        return;
    }

    size_t maxPoints = points_.size();

    if (mode_ == Mode::Orientation) {
        maxPoints = 3;
    } else if (mode_ == Mode::SegmentIntersection) {
        maxPoints = 4;
    } else {
        maxPoints = 100000;
    }

    if (points_.size() < maxPoints) {
        points_.push_back(toModel(pos));
        dragged_ = static_cast<int>(points_.size() - 1);

        if (online_) {
            recompute();
        } else {
            markStaleIfOffline();
        }

        update();
    }
}

void CanvasWidget::mouseMoveEvent(QMouseEvent* event) {
    if (isPolygonOperationMode(mode_)) {
        if (opDragged_.list == 0 &&
            opDragged_.index >= 0 &&
            opDragged_.index < static_cast<int>(rawA_.size())) {
            rawA_[static_cast<size_t>(opDragged_.index)] =
                toModel(mousePos(event));

            if (online_) {
                recompute();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (opDragged_.list == 1 &&
                   opDragged_.index >= 0 &&
                   opDragged_.index < static_cast<int>(rawB_.size())) {
            rawB_[static_cast<size_t>(opDragged_.index)] =
                toModel(mousePos(event));

            if (online_) {
                recompute();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInConvex) {
        if (convexDrag_ == -2 && hasConvexQuery_) {
            convexQuery_ = toModel(mousePos(event));

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (convexDrag_ >= 0 &&
                   convexDrag_ < static_cast<int>(convexRaw_.size())) {
            convexRaw_[static_cast<size_t>(convexDrag_)] =
                toModel(mousePos(event));

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInArbitrary) {
        if (arbitraryDrag_.query && hasArbitraryQuery_) {
            arbitraryQuery_ = toModel(mousePos(event));

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (!arbitraryDrag_.query &&
                   arbitraryDrag_.contour >= 0 &&
                   arbitraryDrag_.contour < static_cast<int>(arbitraryContours_.size()) &&
                   arbitraryDrag_.index >= 0 &&
                   arbitraryDrag_.index <
                       static_cast<int>(
                           arbitraryContours_[static_cast<size_t>(arbitraryDrag_.contour)].size()
                       )) {
            arbitraryContours_[static_cast<size_t>(arbitraryDrag_.contour)]
                              [static_cast<size_t>(arbitraryDrag_.index)] =
                toModel(mousePos(event));

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (dragged_ >= 0 &&
        dragged_ < static_cast<int>(points_.size())) {
        points_[static_cast<size_t>(dragged_)] =
            toModel(mousePos(event));

        if (online_) {
            recompute();
        } else {
            markStaleIfOffline();
        }

        update();
    }
}

void CanvasWidget::mouseReleaseEvent(QMouseEvent* event) {
    Q_UNUSED(event);

    if (isPolygonOperationMode(mode_)) {
        if (opDragged_.list >= 0) {
            opDragged_ = OpDrag();

            if (online_) {
                recompute();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInConvex) {
        if (convexDrag_ != -1) {
            convexDrag_ = -1;

            if (online_) {
                recomputePointResults();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInArbitrary) {
        if (arbitraryDrag_.contour >= 0 || arbitraryDrag_.query) {
            arbitraryDrag_ = ContourDrag();

            if (online_) {
                recomputePointResults();
            }

            update();
        }

        return;
    }

    if (dragged_ >= 0) {
        dragged_ = -1;

        if (online_) {
            recompute();
        }

        update();
    }
}

void CanvasWidget::paintEvent(QPaintEvent*) {
    QPainter painter(this);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.fillRect(rect(), Qt::white);

    auto makeScreenPolygon = [&](const std::vector<geometry::Point>& polygon) {
        QPolygonF result;

        for (const geometry::Point& p : polygon) {
            result << toScreen(p);
        }

        return result;
    };

    if (mode_ == Mode::Orientation) {
        if (points_.size() >= 2) {
            painter.setPen(QPen(Qt::black, 2));
            painter.drawLine(
                toScreen(points_[0]),
                toScreen(points_[1])
            );
        }

        for (size_t i = 0; i < points_.size(); ++i) {
            QColor color = Qt::black;
            QString label = QString::number(static_cast<int>(i));

            if (i == 0) {
                label = "A";
            } else if (i == 1) {
                label = "B";
            } else if (i == 2) {
                label = "P";

                if (hasOrientation_) {
                    if (orientationValue_ == geometry::Orientation::Left) {
                        color = Qt::green;
                    } else if (orientationValue_ == geometry::Orientation::Right) {
                        color = Qt::red;
                    } else {
                        color = Qt::gray;
                    }
                }
            }

            const QPointF p = toScreen(points_[i]);

            painter.setPen(Qt::black);
            painter.setBrush(color);
            painter.drawEllipse(p, 6, 6);
            painter.drawText(p + QPointF(8, -8), label);
        }

        if (hasOrientation_) {
            QString answer;

            if (orientationValue_ == geometry::Orientation::Left) {
                answer = "1 (слева)";
            } else if (orientationValue_ == geometry::Orientation::Right) {
                answer = "-1 (справа)";
            } else {
                answer = "0 (на прямой)";
            }

            painter.setPen(Qt::black);
            painter.drawText(10, 20, "Ответ: " + answer);
        }
    } else if (mode_ == Mode::SegmentIntersection) {
        if (points_.size() >= 2) {
            painter.setPen(QPen(QColor(0, 120, 255), 2));
            painter.drawLine(
                toScreen(points_[0]),
                toScreen(points_[1])
            );
        }

        if (points_.size() >= 4) {
            painter.setPen(QPen(QColor(0, 120, 255), 2));
            painter.drawLine(
                toScreen(points_[2]),
                toScreen(points_[3])
            );
        }

        if (hasIntersection_) {
            if (intersection_.type ==
                geometry::SegmentIntersectionResult::Type::Segment) {
                painter.setPen(
                    QPen(Qt::green, 6, Qt::SolidLine, Qt::RoundCap)
                );

                painter.drawLine(
                    toScreen(intersection_.first),
                    toScreen(intersection_.second)
                );
            } else if (intersection_.type ==
                       geometry::SegmentIntersectionResult::Type::Point) {
                painter.setPen(QPen(Qt::black, 1));
                painter.setBrush(QColor(255, 165, 0));

                painter.drawEllipse(
                    toScreen(intersection_.first),
                    7,
                    7
                );
            }
        }

        for (size_t i = 0; i < points_.size(); ++i) {
            QString label = QString::number(static_cast<int>(i));

            if (i == 0) {
                label = "A";
            } else if (i == 1) {
                label = "B";
            } else if (i == 2) {
                label = "C";
            } else if (i == 3) {
                label = "D";
            }

            const QPointF p = toScreen(points_[i]);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(p, 6, 6);
            painter.drawText(p + QPointF(8, -8), label);
        }

        if (hasIntersection_) {
            QString answer;

            if (intersection_.type ==
                geometry::SegmentIntersectionResult::Type::None) {
                answer = "Пересечения нет";
            } else if (intersection_.type ==
                       geometry::SegmentIntersectionResult::Type::Point) {
                answer = QString("Точка: (%1, %2)")
                             .arg(intersection_.first.x)
                             .arg(intersection_.first.y);
            } else {
                answer = QString("Отрезок: (%1, %2) - (%3, %4)")
                             .arg(intersection_.first.x)
                             .arg(intersection_.first.y)
                             .arg(intersection_.second.x)
                             .arg(intersection_.second.y);
            }

            painter.setPen(Qt::black);
            painter.drawText(10, 20, answer);
        }
    } else if (mode_ == Mode::ConvexHull) {
        if (hull_.size() >= 3) {
            painter.setPen(QPen(Qt::darkGreen, 2));
            painter.setBrush(QColor(144, 238, 144, 90));
            painter.drawPolygon(makeScreenPolygon(hull_));
        } else if (hull_.size() == 2) {
            painter.setPen(QPen(Qt::darkGreen, 2));
            painter.drawLine(
                toScreen(hull_[0]),
                toScreen(hull_[1])
            );
        }

        for (const geometry::Point& point : points_) {
            const QPointF p = toScreen(point);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(p, 5, 5);
        }

        painter.setPen(Qt::black);
        painter.drawText(
            10,
            20,
            QString("Точек: %1. Вершин оболочки: %2.")
                .arg(points_.size())
                .arg(hull_.size())
        );
    } else if (mode_ == Mode::Delaunay) {
        for (size_t i = 0; i < triangles_.size(); ++i) {
            const auto& triangle = triangles_[i];

            QPolygonF screenTriangle;
            screenTriangle << toScreen(triangle[0])
                           << toScreen(triangle[1])
                           << toScreen(triangle[2]);

            const int hue = static_cast<int>((i * 47) % 360);

            painter.setBrush(QColor::fromHsv(hue, 180, 255, 70));
            painter.setPen(QPen(Qt::black, 1));
            painter.drawPolygon(screenTriangle);
        }

        if (showCircles_) {
            painter.setPen(QPen(QColor(150, 150, 150), 1, Qt::DashLine));
            painter.setBrush(Qt::NoBrush);

            for (const auto& triangle : triangles_) {
                geometry::Point center;
                double radius = 0.0;

                if (geometry::circumcircle(
                        triangle[0],
                        triangle[1],
                        triangle[2],
                        center,
                        radius
                    )) {
                    painter.drawEllipse(toScreen(center), radius, radius);
                }
            }
        }

        for (const geometry::Point& point : points_) {
            const QPointF p = toScreen(point);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(p, 5, 5);
        }

        painter.setPen(Qt::black);
        painter.drawText(
            10,
            20,
            QString("Точек: %1. Треугольников: %2.")
                .arg(points_.size())
                .arg(triangles_.size())
        );
    } else if (isPolygonOperationMode(mode_)) {
        if (!resultPieces_.empty()) {
            QPainterPath path;
            path.setFillRule(Qt::WindingFill);

            for (const auto& piece : resultPieces_) {
                QPolygonF polygon = makeScreenPolygon(piece);
                path.addPolygon(polygon);
                path.closeSubpath();
            }

            QColor fillColor;

            if (mode_ == Mode::Intersection) {
                fillColor = QColor(255, 165, 0);
            } else if (mode_ == Mode::Union) {
                fillColor = QColor(120, 220, 120);
            } else {
                fillColor = QColor(255, 140, 140);
            }

            painter.setPen(Qt::NoPen);
            painter.fillPath(path, fillColor);
        }

        auto drawPolygonOutline = [&](
            const std::vector<geometry::Point>& polygon,
            QColor color
        ) {
            if (polygon.size() >= 3) {
                painter.setPen(QPen(color, 2));
                painter.setBrush(Qt::NoBrush);
                painter.drawPolygon(makeScreenPolygon(polygon));
            } else if (polygon.size() == 2) {
                painter.setPen(QPen(color, 2));
                painter.drawLine(
                    toScreen(polygon[0]),
                    toScreen(polygon[1])
                );
            }
        };

        drawPolygonOutline(hullA_, QColor(0, 120, 255));
        drawPolygonOutline(hullB_, QColor(220, 60, 60));

        for (const geometry::Point& p : rawA_) {
            const QPointF sp = toScreen(p);

            painter.setPen(Qt::black);
            painter.setBrush(QColor(0, 120, 255));
            painter.drawEllipse(sp, 5, 5);
        }

        for (const geometry::Point& p : rawB_) {
            const QPointF sp = toScreen(p);

            painter.setPen(Qt::black);
            painter.setBrush(QColor(220, 60, 60));
            painter.drawEllipse(sp, 5, 5);
        }

        QString opName;

        if (mode_ == Mode::Intersection) {
            opName = "Пересечение";
        } else if (mode_ == Mode::Union) {
            opName = "Объединение";
        } else {
            opName = "Разность";
        }

        QString status;

        if (opStage_ == OpStage::InputA) {
            status = opName +
                     ": кликайте точки многоугольника A, затем нажмите «Рассчитать».";
        } else if (opStage_ == OpStage::InputB) {
            status = opName +
                     ": A задан. Кликайте точки B, затем нажмите «Рассчитать».";
        } else {
            if (resultPieces_.empty()) {
                status = opName + ": результат пуст.";
            } else {
                status = opName +
                         ": результат готов. Кусков результата: " +
                         QString::number(resultPieces_.size()) + ".";
            }
        }

        painter.setPen(Qt::black);
        painter.drawText(10, 20, status);
    } else if (mode_ == Mode::PointInConvex) {
        if (convexPoly_.size() >= 3) {
            painter.setPen(QPen(QColor(0, 120, 255), 2));
            painter.setBrush(QColor(0, 120, 255, 50));
            painter.drawPolygon(makeScreenPolygon(convexPoly_));
        }

        for (const geometry::Point& p : convexRaw_) {
            const QPointF sp = toScreen(p);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(sp, 5, 5);
        }

        if (hasConvexQuery_) {
            QColor color = Qt::black;

            if (hasConvexResult_) {
                if (convexResult_ == geometry::PointInConvexResult::Inside) {
                    color = Qt::green;
                } else if (convexResult_ == geometry::PointInConvexResult::Outside) {
                    color = Qt::red;
                } else {
                    color = QColor(255, 140, 0);
                }
            }

            const QPointF sp = toScreen(convexQuery_);

            painter.setPen(Qt::black);
            painter.setBrush(color);
            painter.drawEllipse(sp, 7, 7);
        }

        QString status;

        if (convexStage_ == ConvexStage::InputVertices) {
            status = "Кликайте вершины выпуклого многоугольника, затем нажмите «Рассчитать».";
        } else {
            if (!hasConvexResult_) {
                status = "Кликните, чтобы поставить точку P.";
            } else {
                if (convexResult_ == geometry::PointInConvexResult::Inside) {
                    status = "P внутри многоугольника.";
                } else if (convexResult_ == geometry::PointInConvexResult::Outside) {
                    status = "P снаружи многоугольника.";
                } else {
                    status = "P на границе многоугольника.";
                }
            }
        }

        painter.setPen(Qt::black);
        painter.drawText(10, 20, status);
    } else if (mode_ == Mode::PointInArbitrary) {
        QPainterPath path;
        path.setFillRule(Qt::OddEvenFill);

        for (const auto& contour : arbitraryContours_) {
            if (contour.size() >= 3) {
                QPolygonF polygon = makeScreenPolygon(contour);
                path.addPolygon(polygon);
                path.closeSubpath();
            }
        }

        painter.setPen(Qt::NoPen);
        painter.fillPath(path, QColor(180, 120, 255, 70));

        for (const auto& contour : arbitraryContours_) {
            if (contour.size() >= 3) {
                painter.setPen(QPen(QColor(120, 60, 220), 2));
                painter.setBrush(Qt::NoBrush);
                painter.drawPolygon(makeScreenPolygon(contour));
            } else if (contour.size() == 2) {
                painter.setPen(QPen(QColor(120, 60, 220), 2));
                painter.drawLine(
                    toScreen(contour[0]),
                    toScreen(contour[1])
                );
            }

            for (const geometry::Point& p : contour) {
                const QPointF sp = toScreen(p);

                painter.setPen(Qt::black);
                painter.setBrush(QColor(120, 60, 220));
                painter.drawEllipse(sp, 5, 5);
            }
        }

        if (hasArbitraryQuery_) {
            QColor color = Qt::black;

            if (hasArbitraryResult_) {
                if (arbitraryResult_ == geometry::PointInPolygonResult::Inside) {
                    color = Qt::green;
                } else if (arbitraryResult_ == geometry::PointInPolygonResult::Outside) {
                    color = Qt::red;
                } else {
                    color = QColor(255, 140, 0);
                }
            }

            const QPointF sp = toScreen(arbitraryQuery_);

            painter.setPen(Qt::black);
            painter.setBrush(color);
            painter.drawEllipse(sp, 7, 7);
        }

        QString status;

        if (arbitraryStage_ == ArbitraryStage::InputContours) {
            status =
                "Кликайте точки контура. «+ контур» добавляет дырку. "
                "«Рассчитать» завершает ввод и ставит точку P.";
        } else {
            if (!hasArbitraryResult_) {
                status = "Кликните, чтобы поставить точку P.";
            } else {
                if (arbitraryResult_ == geometry::PointInPolygonResult::Inside) {
                    status = "P внутри многоугольника.";
                } else if (arbitraryResult_ == geometry::PointInPolygonResult::Outside) {
                    status = "P снаружи многоугольника.";
                } else {
                    status = "P на границе многоугольника.";
                }
            }
        }

        painter.setPen(Qt::black);
        painter.drawText(10, 20, status);
    } else if (mode_ == Mode::Bezier) {
        if (points_.size() >= 2) {
            QPolygonF controlPolygon;

            for (const geometry::Point& p : points_) {
                controlPolygon << toScreen(p);
            }

            painter.setPen(QPen(Qt::gray, 1, Qt::DashLine));
            painter.setBrush(Qt::NoBrush);
            painter.drawPolyline(controlPolygon);
        }

        auto drawCurve = [&](
            const std::vector<geometry::Point>& controls,
            QColor color
        ) {
            if (controls.size() < 2) {
                return;
            }

            const std::vector<geometry::Point> samples =
                geometry::sampleBezier(controls, 80);

            QPolygonF screenCurve;

            for (const geometry::Point& p : samples) {
                screenCurve << toScreen(p);
            }

            painter.setPen(QPen(color, 3));
            painter.setBrush(Qt::NoBrush);
            painter.drawPolyline(screenCurve);
        };

        if (points_.size() >= 3) {
            std::vector<geometry::Point> quadratic(
                points_.begin(),
                points_.begin() + 3
            );

            drawCurve(quadratic, QColor(220, 0, 0));
        }

        if (points_.size() >= 4) {
            std::vector<geometry::Point> cubic(
                points_.begin(),
                points_.begin() + 4
            );

            drawCurve(cubic, QColor(0, 0, 220));
        }

        if (points_.size() >= 2) {
            drawCurve(points_, QColor(0, 140, 0));
        }

        if (points_.size() >= 2) {
            const auto levels = geometry::deCasteljauLevels(points_, t_);

            painter.setPen(QPen(QColor(120, 120, 120), 1));
            painter.setBrush(Qt::NoBrush);

            for (const auto& level : levels) {
                if (level.size() >= 2) {
                    QPolygonF line;

                    for (const geometry::Point& p : level) {
                        line << toScreen(p);
                    }

                    painter.drawPolyline(line);
                }

                for (const geometry::Point& p : level) {
                    painter.drawEllipse(toScreen(p), 3, 3);
                }
            }

            if (!levels.empty() && !levels.back().empty()) {
                const QPointF curvePoint = toScreen(levels.back().front());

                painter.setPen(Qt::black);
                painter.setBrush(Qt::black);
                painter.drawEllipse(curvePoint, 6, 6);
            }
        }

        for (const geometry::Point& p : points_) {
            const QPointF sp = toScreen(p);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(sp, 5, 5);
        }

        painter.setPen(Qt::black);
        painter.drawText(
            10,
            20,
            QString("Точек: %1. t = %2.")
                .arg(points_.size())
                .arg(t_, 0, 'f', 3)
        );
    }
}
