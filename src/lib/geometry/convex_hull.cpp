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
