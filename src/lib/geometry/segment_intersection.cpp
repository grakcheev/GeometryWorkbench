#include "segment_intersection.h"
#include "orientation.h"

#include <algorithm>
#include <cmath>

namespace geometry {

SegmentIntersectionResult SegmentIntersectionResult::none() {
    return {};
}

SegmentIntersectionResult SegmentIntersectionResult::point(Point p) {
    SegmentIntersectionResult result;
    result.type = Type::Point;
    result.first = p;
    result.second = p;
    return result;
}

SegmentIntersectionResult SegmentIntersectionResult::segment(Point a, Point b) {
    SegmentIntersectionResult result;
    result.type = Type::Segment;
    result.first = a;
    result.second = b;
    return result;
}

namespace {

bool between(double value, double a, double b, double eps) {
    return value >= std::min(a, b) - eps &&
           value <= std::max(a, b) + eps;
}

bool onSegmentCollinear(Point a, Point p, Point b, double eps) {
    return between(p.x, a.x, b.x, eps) &&
           between(p.y, a.y, b.y, eps);
}

Point lerp(Point a, Point b, double t) {
    return a + (b - a) * t;
}

} // namespace

SegmentIntersectionResult intersectSegments(
    Point a,
    Point b,
    Point c,
    Point d,
    double eps
) {
    const double eps2 = eps * eps;

    const bool abDegenerate = norm2(b - a) <= eps2;
    const bool cdDegenerate = norm2(d - c) <= eps2;

    if (abDegenerate && cdDegenerate) {
        if (approxEqual(a, c, eps)) {
            return SegmentIntersectionResult::point(a);
        }

        return SegmentIntersectionResult::none();
    }

    if (abDegenerate) {
        if (orientation(c, d, a, eps) == Orientation::Collinear &&
            onSegmentCollinear(c, a, d, eps)) {
            return SegmentIntersectionResult::point(a);
        }

        return SegmentIntersectionResult::none();
    }

    if (cdDegenerate) {
        if (orientation(a, b, c, eps) == Orientation::Collinear &&
            onSegmentCollinear(a, c, b, eps)) {
            return SegmentIntersectionResult::point(c);
        }

        return SegmentIntersectionResult::none();
    }

    const Orientation o1 = orientation(a, b, c, eps);
    const Orientation o2 = orientation(a, b, d, eps);
    const Orientation o3 = orientation(c, d, a, eps);
    const Orientation o4 = orientation(c, d, b, eps);

    if (o1 == Orientation::Collinear &&
        o2 == Orientation::Collinear &&
        o3 == Orientation::Collinear &&
        o4 == Orientation::Collinear) {

        const double ab2 = norm2(b - a);

        const double tc = dot(c - a, b - a) / ab2;
        const double td = dot(d - a, b - a) / ab2;

        double lo = std::max(0.0, std::min(tc, td));
        double hi = std::min(1.0, std::max(tc, td));

        if (lo > hi + eps) {
            return SegmentIntersectionResult::none();
        }

        if (hi - lo <= eps) {
            const double t = std::clamp((lo + hi) * 0.5, 0.0, 1.0);
            return SegmentIntersectionResult::point(lerp(a, b, t));
        }

        return SegmentIntersectionResult::segment(
            lerp(a, b, lo),
            lerp(a, b, hi)
        );
    }

    if (o1 == Orientation::Collinear && onSegmentCollinear(a, c, b, eps)) {
        return SegmentIntersectionResult::point(c);
    }

    if (o2 == Orientation::Collinear && onSegmentCollinear(a, d, b, eps)) {
        return SegmentIntersectionResult::point(d);
    }

    if (o3 == Orientation::Collinear && onSegmentCollinear(c, a, d, eps)) {
        return SegmentIntersectionResult::point(a);
    }

    if (o4 == Orientation::Collinear && onSegmentCollinear(c, b, d, eps)) {
        return SegmentIntersectionResult::point(b);
    }

    const int s1 = static_cast<int>(o1);
    const int s2 = static_cast<int>(o2);
    const int s3 = static_cast<int>(o3);
    const int s4 = static_cast<int>(o4);

    if (s1 * s2 < 0 && s3 * s4 < 0) {
        const Point r = b - a;
        const Point s = d - c;

        const double denominator = cross(r, s);

        const double denominatorScale =
            std::sqrt(norm2(r)) * std::sqrt(norm2(s));

        const double denominatorTolerance =
            eps * std::max(1.0, denominatorScale);

        if (std::abs(denominator) <= denominatorTolerance) {
            return SegmentIntersectionResult::none();
        }

        const double t = cross(c - a, s) / denominator;

        return SegmentIntersectionResult::point(lerp(a, b, t));
    }

    return SegmentIntersectionResult::none();
}

} // namespace geometry
