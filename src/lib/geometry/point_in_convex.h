#pragma once

#include "point.h"

#include <vector>

namespace geometry {

enum class PointInConvexResult {
    Outside,
    Inside,
    Boundary
};

PointInConvexResult classifyPointInConvexPolygon(
    const std::vector<Point>& polygon,
    Point p,
    double boundaryEps = 5.0,
    double eps = 1e-12
);

} // namespace geometry
