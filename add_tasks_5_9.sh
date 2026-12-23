#!/usr/bin/env bash

set -euo pipefail

echo "Adding tasks 5, 6, 7, 8, 9 to existing GeometryWorkbench..."

mkdir -p src/lib/geometry
mkdir -p src/lib/geometry_qt
mkdir -p src/apps/GeometryWorkbench

# -------------------------------------------------------------------
# convex_hull.h
# -------------------------------------------------------------------

cat > src/lib/geometry/convex_hull.h <<'EOF'
#pragma once

#include "point.h"

#include <vector>

namespace geometry {

std::vector<Point> convexHull(std::vector<Point> points, double eps = 1e-12);

} // namespace geometry
EOF

# -------------------------------------------------------------------
# convex_hull.cpp
# -------------------------------------------------------------------

cat > src/lib/geometry/convex_hull.cpp <<'EOF'
#include "convex_hull.h"
#include "orientation.h"

#include <algorithm>

namespace geometry {

std::vector<Point> convexHull(std::vector<Point> points, double eps) {
    if (points.empty()) {
        return {};
    }

    std::sort(
        points.begin(),
        points.end(),
        [](const Point& a, const Point& b) {
            if (a.x != b.x) {
                return a.x < b.x;
            }

            return a.y < b.y;
        }
    );

    std::vector<Point> uniquePoints;

    for (const Point& p : points) {
        if (uniquePoints.empty()) {
            uniquePoints.push_back(p);
            continue;
        }

        const Point& last = uniquePoints.back();

        if (std::abs(p.x - last.x) > eps ||
            std::abs(p.y - last.y) > eps) {
            uniquePoints.push_back(p);
        }
    }

    points.swap(uniquePoints);

    if (points.size() <= 2) {
        return points;
    }

    std::vector<Point> lower;
    std::vector<Point> upper;

    for (const Point& p : points) {
        while (lower.size() >= 2) {
            const Point a = lower[lower.size() - 2];
            const Point b = lower[lower.size() - 1];

            if (orientation(a, b, p, eps) != Orientation::Left) {
                lower.pop_back();
            } else {
                break;
            }
        }

        lower.push_back(p);
    }

    for (int i = static_cast<int>(points.size()) - 1; i >= 0; --i) {
        const Point p = points[static_cast<size_t>(i)];

        while (upper.size() >= 2) {
            const Point a = upper[upper.size() - 2];
            const Point b = upper[upper.size() - 1];

            if (orientation(a, b, p, eps) != Orientation::Left) {
                upper.pop_back();
            } else {
                break;
            }
        }

        upper.push_back(p);
    }

    if (!lower.empty()) {
        lower.pop_back();
    }

    if (!upper.empty()) {
        upper.pop_back();
    }

    lower.insert(lower.end(), upper.begin(), upper.end());

    if (lower.empty() && !points.empty()) {
        lower.push_back(points.front());
    }

    return lower;
}

} // namespace geometry
EOF

# -------------------------------------------------------------------
# delaunay.h
# -------------------------------------------------------------------

cat > src/lib/geometry/delaunay.h <<'EOF'
#pragma once

#include "point.h"

#include <array>
#include <vector>

namespace geometry {

bool circumcircle(
    Point a,
    Point b,
    Point c,
    Point& center,
    double& radius,
    double eps = 1e-12
);

std::vector<std::array<Point, 3>> delaunayTriangulate(
    const std::vector<Point>& points,
    double eps = 1e-12
);

} // namespace geometry
EOF

# -------------------------------------------------------------------
# delaunay.cpp
# -------------------------------------------------------------------

cat > src/lib/geometry/delaunay.cpp <<'EOF'
#include "delaunay.h"
#include "convex_hull.h"

#include <algorithm>
#include <cmath>
#include <limits>
#include <utility>

namespace geometry {

namespace {

struct Triangle {
    int a;
    int b;
    int c;
};

std::pair<int, int> undirectedEdge(int u, int v) {
    if (u < v) {
        return std::make_pair(u, v);
    }

    return std::make_pair(v, u);
}

bool triangleHasEdge(const Triangle& t, const std::pair<int, int>& e) {
    return undirectedEdge(t.a, t.b) == e ||
           undirectedEdge(t.b, t.c) == e ||
           undirectedEdge(t.c, t.a) == e;
}

bool circumcircleContains(Point a, Point b, Point c, Point p, double eps) {
    Point center;
    double radius;

    if (!circumcircle(a, b, c, center, radius, eps)) {
        return false;
    }

    const double r2 = radius * radius;
    const double d2 = norm2(p - center);

    const double tolerance = eps * std::max(1.0, r2);

    return d2 <= r2 + tolerance;
}

} // namespace

bool circumcircle(
    Point a,
    Point b,
    Point c,
    Point& center,
    double& radius,
    double eps
) {
    const double ax = a.x;
    const double ay = a.y;
    const double bx = b.x;
    const double by = b.y;
    const double cx = c.x;
    const double cy = c.y;

    const double d = 2.0 * (
        ax * (by - cy) +
        bx * (cy - ay) +
        cx * (ay - by)
    );

    if (std::abs(d) <= eps) {
        return false;
    }

    const double a2 = ax * ax + ay * ay;
    const double b2 = bx * bx + by * by;
    const double c2 = cx * cx + cy * cy;

    const double ux = (
        a2 * (by - cy) +
        b2 * (cy - ay) +
        c2 * (ay - by)
    ) / d;

    const double uy = (
        a2 * (cx - bx) +
        b2 * (ax - cx) +
        c2 * (bx - ax)
    ) / d;

    center = {ux, uy};
    radius = std::sqrt(norm2(a - center));

    return true;
}

std::vector<std::array<Point, 3>> delaunayTriangulate(
    const std::vector<Point>& points,
    double eps
) {
    std::vector<Point> pts;

    for (const Point& p : points) {
        bool duplicate = false;

        for (const Point& q : pts) {
            if (approxEqual(p, q, eps)) {
                duplicate = true;
                break;
            }
        }

        if (!duplicate) {
            pts.push_back(p);
        }
    }

    if (pts.size() < 3) {
        return {};
    }

    if (convexHull(pts, eps).size() < 3) {
        return {};
    }

    double minX = std::numeric_limits<double>::max();
    double minY = std::numeric_limits<double>::max();
    double maxX = std::numeric_limits<double>::lowest();
    double maxY = std::numeric_limits<double>::lowest();

    for (const Point& p : pts) {
        minX = std::min(minX, p.x);
        minY = std::min(minY, p.y);
        maxX = std::max(maxX, p.x);
        maxY = std::max(maxY, p.y);
    }

    const double dx = maxX - minX;
    const double dy = maxY - minY;

    double dmax = std::max(dx, dy);

    if (dmax <= eps) {
        dmax = 1.0;
    }

    const Point mid{
        (minX + maxX) * 0.5,
        (minY + maxY) * 0.5
    };

    const Point superA{
        mid.x - 20.0 * dmax,
        mid.y - dmax
    };

    const Point superB{
        mid.x,
        mid.y + 20.0 * dmax
    };

    const Point superC{
        mid.x + 20.0 * dmax,
        mid.y - dmax
    };

    std::vector<Point> all = pts;

    all.push_back(superA);
    all.push_back(superB);
    all.push_back(superC);

    const int n = static_cast<int>(pts.size());

    std::vector<Triangle> triangles;
    triangles.push_back({n, n + 1, n + 2});

    for (int pIndex = 0; pIndex < n; ++pIndex) {
        const Point p = all[static_cast<size_t>(pIndex)];

        std::vector<char> bad(triangles.size(), 0);

        for (size_t i = 0; i < triangles.size(); ++i) {
            const Triangle& t = triangles[i];

            if (circumcircleContains(
                    all[static_cast<size_t>(t.a)],
                    all[static_cast<size_t>(t.b)],
                    all[static_cast<size_t>(t.c)],
                    p,
                    eps
                )) {
                bad[i] = 1;
            }
        }

        std::vector<std::pair<int, int>> boundary;

        for (size_t i = 0; i < triangles.size(); ++i) {
            if (!bad[i]) {
                continue;
            }

            const Triangle& t = triangles[i];

            const std::pair<int, int> edges[3] = {
                {t.a, t.b},
                {t.b, t.c},
                {t.c, t.a}
            };

            for (const auto& edge : edges) {
                const auto ue = undirectedEdge(edge.first, edge.second);

                bool shared = false;

                for (size_t j = 0; j < triangles.size(); ++j) {
                    if (i == j || !bad[j]) {
                        continue;
                    }

                    if (triangleHasEdge(triangles[j], ue)) {
                        shared = true;
                        break;
                    }
                }

                if (!shared) {
                    boundary.push_back(edge);
                }
            }
        }

        std::vector<Triangle> nextTriangles;

        for (size_t i = 0; i < triangles.size(); ++i) {
            if (!bad[i]) {
                nextTriangles.push_back(triangles[i]);
            }
        }

        for (const auto& edge : boundary) {
            nextTriangles.push_back({edge.first, edge.second, pIndex});
        }

        triangles.swap(nextTriangles);
    }

    std::vector<std::array<Point, 3>> result;

    for (const Triangle& t : triangles) {
        if (t.a >= n || t.b >= n || t.c >= n) {
            continue;
        }

        const Point a = pts[static_cast<size_t>(t.a)];
        const Point b = pts[static_cast<size_t>(t.b)];
        const Point c = pts[static_cast<size_t>(t.c)];

        const double area2 = std::abs(cross(b - a, c - a));

        if (area2 <= eps) {
            continue;
        }

        result.push_back({a, b, c});
    }

    return result;
}

} // namespace geometry
EOF

# -------------------------------------------------------------------
# convex_polygon_ops.h
# -------------------------------------------------------------------

cat > src/lib/geometry/convex_polygon_ops.h <<'EOF'
#pragma once

#include "point.h"

#include <vector>

namespace geometry {

enum class ConvexBooleanOp {
    Intersection,
    Union,
    Difference
};

std::vector<Point> makeCCW(std::vector<Point> polygon);

double signedArea2(const std::vector<Point>& polygon);

std::vector<Point> clipConvexPolygon(
    const std::vector<Point>& subject,
    const std::vector<Point>& clip,
    double eps = 1e-12
);

std::vector<Point> clipConvexPolygonByHalfPlane(
    const std::vector<Point>& subject,
    Point edgeA,
    Point edgeB,
    bool keepLeft,
    double eps = 1e-12
);

std::vector<std::vector<Point>> convexBooleanOp(
    const std::vector<Point>& a,
    const std::vector<Point>& b,
    ConvexBooleanOp op,
    double eps = 1e-12
);

} // namespace geometry
EOF

# -------------------------------------------------------------------
# convex_polygon_ops.cpp
# -------------------------------------------------------------------

cat > src/lib/geometry/convex_polygon_ops.cpp <<'EOF'
#include "convex_polygon_ops.h"
#include "orientation.h"

#include <algorithm>
#include <cmath>

namespace geometry {

namespace {

bool validPolygon(const std::vector<Point>& polygon, double eps) {
    if (polygon.size() < 3) {
        return false;
    }

    return std::abs(signedArea2(polygon)) > eps;
}

bool lineIntersection(
    Point a,
    Point b,
    Point c,
    Point d,
    Point& out,
    double eps
) {
    const Point r = b - a;
    const Point s = d - c;

    const double denominator = cross(r, s);

    if (std::abs(denominator) <= eps) {
        return false;
    }

    const double t = cross(c - a, s) / denominator;

    out = a + r * t;

    return true;
}

std::vector<Point> cleanupPolygon(const std::vector<Point>& polygon, double eps) {
    std::vector<Point> result;

    for (const Point& p : polygon) {
        if (result.empty() || !approxEqual(p, result.back(), eps)) {
            result.push_back(p);
        }
    }

    if (result.size() > 1 &&
        approxEqual(result.front(), result.back(), eps)) {
        result.pop_back();
    }

    if (!validPolygon(result, eps)) {
        return {};
    }

    return makeCCW(result);
}

} // namespace

double signedArea2(const std::vector<Point>& polygon) {
    double area = 0.0;

    if (polygon.size() < 3) {
        return 0.0;
    }

    for (size_t i = 0; i < polygon.size(); ++i) {
        const Point& p = polygon[i];
        const Point& q = polygon[(i + 1) % polygon.size()];

        area += cross(p, q);
    }

    return area;
}

std::vector<Point> makeCCW(std::vector<Point> polygon) {
    if (polygon.size() < 3) {
        return polygon;
    }

    if (signedArea2(polygon) < 0.0) {
        std::reverse(polygon.begin(), polygon.end());
    }

    return polygon;
}

std::vector<Point> clipConvexPolygonByHalfPlane(
    const std::vector<Point>& subject,
    Point edgeA,
    Point edgeB,
    bool keepLeft,
    double eps
) {
    if (subject.size() < 3) {
        return {};
    }

    std::vector<Point> output;

    auto inside = [&](Point p) {
        const Orientation o = orientation(edgeA, edgeB, p, eps);

        if (keepLeft) {
            return o != Orientation::Right;
        }

        return o != Orientation::Left;
    };

    for (size_t i = 0; i < subject.size(); ++i) {
        const Point s = subject[i];
        const Point e = subject[(i + 1) % subject.size()];

        const bool inS = inside(s);
        const bool inE = inside(e);

        if (inS && inE) {
            output.push_back(e);
        } else if (inS && !inE) {
            Point intersection;

            if (lineIntersection(edgeA, edgeB, s, e, intersection, eps)) {
                output.push_back(intersection);
            }
        } else if (!inS && inE) {
            Point intersection;

            if (lineIntersection(edgeA, edgeB, s, e, intersection, eps)) {
                output.push_back(intersection);
            }

            output.push_back(e);
        }
    }

    return cleanupPolygon(output, eps);
}

std::vector<Point> clipConvexPolygon(
    const std::vector<Point>& subject,
    const std::vector<Point>& clip,
    double eps
) {
    if (!validPolygon(subject, eps) || !validPolygon(clip, eps)) {
        return {};
    }

    std::vector<Point> result = makeCCW(subject);
    std::vector<Point> clipPolygon = makeCCW(clip);

    for (size_t i = 0; i < clipPolygon.size(); ++i) {
        const Point a = clipPolygon[i];
        const Point b = clipPolygon[(i + 1) % clipPolygon.size()];

        result = clipConvexPolygonByHalfPlane(result, a, b, true, eps);

        if (result.empty()) {
            break;
        }
    }

    return result;
}

std::vector<std::vector<Point>> convexBooleanOp(
    const std::vector<Point>& a,
    const std::vector<Point>& b,
    ConvexBooleanOp op,
    double eps
) {
    std::vector<Point> A = makeCCW(a);
    std::vector<Point> B = makeCCW(b);

    const bool validA = validPolygon(A, eps);
    const bool validB = validPolygon(B, eps);

    if (op == ConvexBooleanOp::Intersection) {
        if (!validA || !validB) {
            return {};
        }

        std::vector<Point> intersection = clipConvexPolygon(A, B, eps);

        if (validPolygon(intersection, eps)) {
            return {intersection};
        }

        return {};
    }

    if (op == ConvexBooleanOp::Difference) {
        if (!validA) {
            return {};
        }

        if (!validB) {
            return {A};
        }

        std::vector<std::vector<Point>> pieces;

        for (size_t i = 0; i < B.size(); ++i) {
            const Point edgeA = B[i];
            const Point edgeB = B[(i + 1) % B.size()];

            std::vector<Point> piece =
                clipConvexPolygonByHalfPlane(A, edgeA, edgeB, false, eps);

            if (validPolygon(piece, eps)) {
                pieces.push_back(piece);
            }
        }

        return pieces;
    }

    // Union:
    //
    // A ∪ B = B ∪ (A \ B)
    //
    // Разность мы возвращаем как набор выпуклых кусков.
    // Для визуализации этого достаточно.

    std::vector<std::vector<Point>> result;

    if (validB) {
        result.push_back(B);
    }

    std::vector<std::vector<Point>> difference =
        convexBooleanOp(A, B, ConvexBooleanOp::Difference, eps);

    for (auto& piece : difference) {
        result.push_back(std::move(piece));
    }

    return result;
}

} // namespace geometry
EOF

# -------------------------------------------------------------------
# CanvasWidget.h
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/CanvasWidget.h <<'EOF'
#pragma once

#include <QWidget>

#include <array>
#include <vector>

#include <geometry/point.h>
#include <geometry/orientation.h>
#include <geometry/segment_intersection.h>
#include <geometry/convex_hull.h>
#include <geometry/delaunay.h>
#include <geometry/convex_polygon_ops.h>

class CanvasWidget : public QWidget {
    Q_OBJECT

public:
    enum class Mode {
        Orientation,
        SegmentIntersection,
        ConvexHull,
        Delaunay,
        Intersection,
        Union,
        Difference
    };

    explicit CanvasWidget(QWidget* parent = nullptr);

    void setMode(Mode mode);
    void setOnline(bool value);
    void setShowCircles(bool value);
    void calculate();
    void clear();

protected:
    void paintEvent(QPaintEvent* event) override;
    void mousePressEvent(QMouseEvent* event) override;
    void mouseMoveEvent(QMouseEvent* event) override;
    void mouseReleaseEvent(QMouseEvent* event) override;

private:
    enum class OpStage {
        InputA,
        InputB,
        Ready
    };

    struct OpDrag {
        int list = -1;
        int index = -1;
    };

    geometry::Point toModel(QPointF screen) const;
    QPointF toScreen(geometry::Point model) const;

    int findPoint(QPointF screen) const;
    OpDrag findOpPoint(QPointF screen) const;

    void recompute();
    void recomputePolygons();
    void advancePolygonStage();
    void markStaleIfOffline();

    geometry::ConvexBooleanOp currentOp() const;

    Mode mode_ = Mode::Orientation;
    bool online_ = true;
    bool showCircles_ = true;

    std::vector<geometry::Point> points_;
    int dragged_ = -1;

    bool hasOrientation_ = false;
    geometry::Orientation orientationValue_ = geometry::Orientation::Collinear;

    bool hasIntersection_ = false;
    geometry::SegmentIntersectionResult intersection_;

    std::vector<geometry::Point> hull_;

    std::vector<std::array<geometry::Point, 3>> triangles_;

    std::vector<geometry::Point> rawA_;
    std::vector<geometry::Point> rawB_;

    std::vector<geometry::Point> hullA_;
    std::vector<geometry::Point> hullB_;

    std::vector<std::vector<geometry::Point>> resultPieces_;

    OpStage opStage_ = OpStage::InputA;
    OpDrag opDragged_;
};
EOF

# -------------------------------------------------------------------
# CanvasWidget.cpp
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/CanvasWidget.cpp <<'EOF'
#include "CanvasWidget.h"

#include <QMouseEvent>
#include <QPainter>
#include <QPainterPath>
#include <QPolygonF>
#include <QtGlobal>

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

void CanvasWidget::calculate() {
    if (isPolygonOperationMode(mode_)) {
        advancePolygonStage();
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

void CanvasWidget::markStaleIfOffline() {
    if (!online_) {
        hasOrientation_ = false;
        hasIntersection_ = false;
        resultPieces_.clear();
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
    } else {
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
    }
}
EOF

# -------------------------------------------------------------------
# MainWindow.h
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/MainWindow.h <<'EOF'
#pragma once

#include <QMainWindow>

class CanvasWidget;

class MainWindow : public QMainWindow {
    Q_OBJECT

public:
    MainWindow();

private:
    CanvasWidget* canvas_ = nullptr;
};
EOF

# -------------------------------------------------------------------
# MainWindow.cpp
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/MainWindow.cpp <<'EOF'
#include "MainWindow.h"
#include "CanvasWidget.h"

#include <QCheckBox>
#include <QComboBox>
#include <QHBoxLayout>
#include <QPushButton>
#include <QVBoxLayout>
#include <QWidget>

MainWindow::MainWindow() {
    canvas_ = new CanvasWidget(this);

    auto modeBox = new QComboBox;

    modeBox->addItem("Предикат поворота");
    modeBox->addItem("Пересечение отрезков");
    modeBox->addItem("Выпуклая оболочка");
    modeBox->addItem("Триангуляция Делоне");
    modeBox->addItem("Пересечение выпуклых");
    modeBox->addItem("Объединение выпуклых");
    modeBox->addItem("Разность выпуклых");

    auto onlineCheckBox = new QCheckBox("Онлайн-пересчет");
    onlineCheckBox->setChecked(true);

    auto circlesCheckBox = new QCheckBox("Окружности");
    circlesCheckBox->setChecked(true);
    circlesCheckBox->setVisible(false);

    auto calculateButton = new QPushButton("Рассчитать");
    auto clearButton = new QPushButton("Очистить");

    auto toolbarLayout = new QHBoxLayout;

    toolbarLayout->addWidget(modeBox);
    toolbarLayout->addWidget(onlineCheckBox);
    toolbarLayout->addWidget(circlesCheckBox);
    toolbarLayout->addWidget(calculateButton);
    toolbarLayout->addWidget(clearButton);
    toolbarLayout->addStretch();

    auto centralWidget = new QWidget;
    auto mainLayout = new QVBoxLayout(centralWidget);

    mainLayout->addLayout(toolbarLayout);
    mainLayout->addWidget(canvas_);

    setCentralWidget(centralWidget);

    connect(
        modeBox,
        QOverload<int>::of(&QComboBox::currentIndexChanged),
        this,
        [this, circlesCheckBox](int index) {
            CanvasWidget::Mode mode = CanvasWidget::Mode::Orientation;

            if (index == 0) {
                mode = CanvasWidget::Mode::Orientation;
            } else if (index == 1) {
                mode = CanvasWidget::Mode::SegmentIntersection;
            } else if (index == 2) {
                mode = CanvasWidget::Mode::ConvexHull;
            } else if (index == 3) {
                mode = CanvasWidget::Mode::Delaunay;
            } else if (index == 4) {
                mode = CanvasWidget::Mode::Intersection;
            } else if (index == 5) {
                mode = CanvasWidget::Mode::Union;
            } else if (index == 6) {
                mode = CanvasWidget::Mode::Difference;
            }

            circlesCheckBox->setVisible(index == 3);

            canvas_->setMode(mode);
        }
    );

    connect(
        onlineCheckBox,
        &QCheckBox::toggled,
        canvas_,
        &CanvasWidget::setOnline
    );

    connect(
        circlesCheckBox,
        &QCheckBox::toggled,
        canvas_,
        &CanvasWidget::setShowCircles
    );

    connect(
        calculateButton,
        &QPushButton::clicked,
        canvas_,
        &CanvasWidget::calculate
    );

    connect(
        clearButton,
        &QPushButton::clicked,
        canvas_,
        &CanvasWidget::clear
    );

    resize(1100, 750);
}
EOF

# -------------------------------------------------------------------
# CMakeLists.txt
# -------------------------------------------------------------------

cat > CMakeLists.txt <<'EOF'
cmake_minimum_required(VERSION 3.16)

project(GeometryWorkbench CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CMAKE_AUTOMOC ON)

find_package(Qt6 COMPONENTS Widgets QUIET)

if(NOT Qt6_FOUND)
    find_package(Qt5 COMPONENTS Widgets REQUIRED)
endif()

add_library(geometry STATIC
    src/lib/geometry/point.h
    src/lib/geometry/orientation.h
    src/lib/geometry/orientation.cpp
    src/lib/geometry/segment_intersection.h
    src/lib/geometry/segment_intersection.cpp
    src/lib/geometry/convex_hull.h
    src/lib/geometry/convex_hull.cpp
    src/lib/geometry/delaunay.h
    src/lib/geometry/delaunay.cpp
    src/lib/geometry/convex_polygon_ops.h
    src/lib/geometry/convex_polygon_ops.cpp
)

target_include_directories(geometry PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/src/lib
)

add_library(geometry_qt STATIC
    src/lib/geometry_qt/conversion.h
    src/lib/geometry_qt/conversion.cpp
)

target_include_directories(geometry_qt PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/src/lib
)

target_link_libraries(geometry_qt PUBLIC
    geometry
)

if(Qt6_FOUND)
    target_link_libraries(geometry_qt PUBLIC Qt6::Widgets)
else()
    target_link_libraries(geometry_qt PUBLIC Qt5::Widgets)
endif()

add_executable(GeometryWorkbench
    src/apps/GeometryWorkbench/main.cpp
    src/apps/GeometryWorkbench/MainWindow.h
    src/apps/GeometryWorkbench/MainWindow.cpp
    src/apps/GeometryWorkbench/CanvasWidget.h
    src/apps/GeometryWorkbench/CanvasWidget.cpp
)

target_link_libraries(GeometryWorkbench PRIVATE
    geometry
    geometry_qt
)

if(Qt6_FOUND)
    target_link_libraries(GeometryWorkbench PRIVATE Qt6::Widgets)
else()
    target_link_libraries(GeometryWorkbench PRIVATE Qt5::Widgets)
endif()
EOF

echo "Done."
echo ""
echo "Next steps:"
echo "  1. Open CMakeLists.txt in Qt Creator or run:"
echo "       cmake -B build"
echo "       cmake --build build"
echo "  2. In Qt Creator: Build -> Run CMake, then Build -> Rebuild All."x

