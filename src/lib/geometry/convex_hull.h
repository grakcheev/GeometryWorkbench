#pragma once

#include "point.h"

#include <vector>

namespace geometry {

std::vector<Point> convexHull(std::vector<Point> points, double eps = 1e-12);

} // namespace geometry
