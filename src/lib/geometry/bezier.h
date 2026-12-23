#pragma once

#include "point.h"

#include <vector>

namespace geometry {

Point bezierPoint(
    const std::vector<Point>& controls,
    double t
);

std::vector<std::vector<Point>> deCasteljauLevels(
    const std::vector<Point>& controls,
    double t
);

std::vector<Point> sampleBezier(
    const std::vector<Point>& controls,
    int segments = 64
);

} // namespace geometry
