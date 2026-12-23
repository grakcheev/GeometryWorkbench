#pragma once

#include "point.h"

namespace geometry {

struct SegmentIntersectionResult {
    enum class Type {
        None,
        Point,
        Segment
    };

    Type type = Type::None;

    Point first;
    Point second;

    static SegmentIntersectionResult none();
    static SegmentIntersectionResult point(Point p);
    static SegmentIntersectionResult segment(Point a, Point b);
};

SegmentIntersectionResult intersectSegments(
    Point a,
    Point b,
    Point c,
    Point d,
    double eps = 1e-12
);

} // namespace geometry
