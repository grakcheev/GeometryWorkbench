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
