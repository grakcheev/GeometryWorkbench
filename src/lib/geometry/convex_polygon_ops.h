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
