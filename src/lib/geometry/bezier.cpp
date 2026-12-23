#include "bezier.h"

#include <algorithm>

namespace geometry {

Point bezierPoint(
    const std::vector<Point>& controls,
    double t
) {
    if (controls.empty()) {
        return {};
    }

    std::vector<Point> points = controls;

    while (points.size() > 1) {
        std::vector<Point> next;

        for (size_t i = 0; i + 1 < points.size(); ++i) {
            next.push_back(points[i] * (1.0 - t) + points[i + 1] * t);
        }

        points.swap(next);
    }

    return points.front();
}

std::vector<std::vector<Point>> deCasteljauLevels(
    const std::vector<Point>& controls,
    double t
) {
    std::vector<std::vector<Point>> levels;

    if (controls.empty()) {
        return levels;
    }

    std::vector<Point> points = controls;
    levels.push_back(points);

    while (points.size() > 1) {
        std::vector<Point> next;

        for (size_t i = 0; i + 1 < points.size(); ++i) {
            next.push_back(points[i] * (1.0 - t) + points[i + 1] * t);
        }

        levels.push_back(next);
        points.swap(next);
    }

    return levels;
}

std::vector<Point> sampleBezier(
    const std::vector<Point>& controls,
    int segments
) {
    std::vector<Point> result;

    if (controls.empty()) {
        return result;
    }

    if (segments < 1) {
        segments = 1;
    }

    for (int i = 0; i <= segments; ++i) {
        const double t = static_cast<double>(i) / static_cast<double>(segments);
        result.push_back(bezierPoint(controls, t));
    }

    return result;
}

} // namespace geometry
