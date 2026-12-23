#include "point_in_convex.h"
#include "orientation.h"

#include <algorithm>
#include <cmath>

namespace geometry {

namespace {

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

double pointSegmentDistance(Point a, Point b, Point p, double eps) {
    const Point ab = b - a;
    const double len2 = norm2(ab);

    if (len2 <= eps * eps) {
        return std::sqrt(norm2(p - a));
    }

    double t = dot(p - a, ab) / len2;

    t = std::clamp(t, 0.0, 1.0);

    const Point closest = a + ab * t;

    return std::sqrt(norm2(p - closest));
}

} // namespace

PointInConvexResult classifyPointInConvexPolygon(
    const std::vector<Point>& polygon,
    Point p,
    double boundaryEps,
    double eps
) {
    if (polygon.size() < 3) {
        return PointInConvexResult::Outside;
    }

    for (size_t i = 0; i < polygon.size(); ++i) {
        const Point a = polygon[i];
        const Point b = polygon[(i + 1) % polygon.size()];

        if (pointSegmentDistance(a, b, p, eps) <= boundaryEps) {
            return PointInConvexResult::Boundary;
        }
    }

    const double area2 = signedArea2(polygon);
    const bool ccw = area2 >= 0.0;

    for (size_t i = 0; i < polygon.size(); ++i) {
        const Point a = polygon[i];
        const Point b = polygon[(i + 1) % polygon.size()];

        const Orientation o = orientation(a, b, p, eps);

        if (ccw) {
            if (o == Orientation::Right) {
                return PointInConvexResult::Outside;
            }
        } else {
            if (o == Orientation::Left) {
                return PointInConvexResult::Outside;
            }
        }
    }

    return PointInConvexResult::Inside;
}

} // namespace geometry
