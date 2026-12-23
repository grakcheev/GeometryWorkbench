#include "point_in_polygon.h"

#include <cmath>

namespace geometry {

namespace {

double pointSegmentDistance(Point a, Point b, Point p, double eps) {
    const Point ab = b - a;
    const double len2 = norm2(ab);

    if (len2 <= eps * eps) {
        return std::sqrt(norm2(p - a));
    }

    double t = dot(p - a, ab) / len2;

    if (t < 0.0) {
        t = 0.0;
    }

    if (t > 1.0) {
        t = 1.0;
    }

    const Point closest = a + ab * t;

    return std::sqrt(norm2(p - closest));
}

} // namespace

PointInPolygonResult classifyPointInPolygon(
    const std::vector<std::vector<Point>>& contours,
    Point p,
    double boundaryEps,
    double eps
) {
    // Сначала проверяем границу с допуском.
    for (const auto& contour : contours) {
        if (contour.size() < 2) {
            continue;
        }

        for (size_t i = 0; i < contour.size(); ++i) {
            const Point a = contour[i];
            const Point b = contour[(i + 1) % contour.size()];

            if (pointSegmentDistance(a, b, p, eps) <= boundaryEps) {
                return PointInPolygonResult::Boundary;
            }
        }
    }

    // Even-odd rule: пускаем луч вправо.
    bool inside = false;

    for (const auto& contour : contours) {
        if (contour.size() < 2) {
            continue;
        }

        for (size_t i = 0; i < contour.size(); ++i) {
            const Point a = contour[i];
            const Point b = contour[(i + 1) % contour.size()];

            if ((a.y > p.y) != (b.y > p.y)) {
                const double xIntersection =
                    a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y);

                if (xIntersection > p.x + eps) {
                    inside = !inside;
                }
            }
        }
    }

    if (inside) {
        return PointInPolygonResult::Inside;
    }

    return PointInPolygonResult::Outside;
}

} // namespace geometry
