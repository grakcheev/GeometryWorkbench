#pragma once

#include "point.h"

#include <vector>

namespace geometry {

enum class PointInPolygonResult {
    Outside,
    Inside,
    Boundary
};

PointInPolygonResult classifyPointInPolygon(
    const std::vector<std::vector<Point>>& contours,
    Point p,
    double boundaryEps = 5.0,
    double eps = 1e-12
);

} // namespace geometry
