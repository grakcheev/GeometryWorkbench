#include "convex_polygon_ops.h"
#include "orientation.h"

#include <algorithm>
#include <cmath>

namespace geometry {

namespace {

bool validPolygon(const std::vector<Point>& polygon, double eps) {
    if (polygon.size() < 3) {
        return false;
    }

    return std::abs(signedArea2(polygon)) > eps;
}

bool lineIntersection(
    Point a,
    Point b,
    Point c,
    Point d,
    Point& out,
    double eps
) {
    const Point r = b - a;
    const Point s = d - c;

    const double denominator = cross(r, s);

    if (std::abs(denominator) <= eps) {
        return false;
    }

    const double t = cross(c - a, s) / denominator;

    out = a + r * t;

    return true;
}

std::vector<Point> cleanupPolygon(const std::vector<Point>& polygon, double eps) {
    std::vector<Point> result;

    for (const Point& p : polygon) {
        if (result.empty() || !approxEqual(p, result.back(), eps)) {
            result.push_back(p);
        }
    }

    if (result.size() > 1 &&
        approxEqual(result.front(), result.back(), eps)) {
        result.pop_back();
    }

    if (!validPolygon(result, eps)) {
        return {};
    }

    return makeCCW(result);
}

} // namespace

double signedArea2(const std::vector<Point>& polygon) {
    double area = 0.0;

    if (polygon.size() < 3) {
        return 0.0;
    }

    for (size_t i = 0; i < polygon.size(); ++i) {
        const Point& p = polygon[i];
        const Point& q = polygon[(i + 1) % polygon.size()];

        area += cross(p, q);
    }

    return area;
}

std::vector<Point> makeCCW(std::vector<Point> polygon) {
    if (polygon.size() < 3) {
        return polygon;
    }

    if (signedArea2(polygon) < 0.0) {
        std::reverse(polygon.begin(), polygon.end());
    }

    return polygon;
}

std::vector<Point> clipConvexPolygonByHalfPlane(
    const std::vector<Point>& subject,
    Point edgeA,
    Point edgeB,
    bool keepLeft,
    double eps
) {
    if (subject.size() < 3) {
        return {};
    }

    std::vector<Point> output;

    auto inside = [&](Point p) {
        const Orientation o = orientation(edgeA, edgeB, p, eps);

        if (keepLeft) {
            return o != Orientation::Right;
        }

        return o != Orientation::Left;
    };

    for (size_t i = 0; i < subject.size(); ++i) {
        const Point s = subject[i];
        const Point e = subject[(i + 1) % subject.size()];

        const bool inS = inside(s);
        const bool inE = inside(e);

        if (inS && inE) {
            output.push_back(e);
        } else if (inS && !inE) {
            Point intersection;

            if (lineIntersection(edgeA, edgeB, s, e, intersection, eps)) {
                output.push_back(intersection);
            }
        } else if (!inS && inE) {
            Point intersection;

            if (lineIntersection(edgeA, edgeB, s, e, intersection, eps)) {
                output.push_back(intersection);
            }

            output.push_back(e);
        }
    }

    return cleanupPolygon(output, eps);
}

std::vector<Point> clipConvexPolygon(
    const std::vector<Point>& subject,
    const std::vector<Point>& clip,
    double eps
) {
    if (!validPolygon(subject, eps) || !validPolygon(clip, eps)) {
        return {};
    }

    std::vector<Point> result = makeCCW(subject);
    std::vector<Point> clipPolygon = makeCCW(clip);

    for (size_t i = 0; i < clipPolygon.size(); ++i) {
        const Point a = clipPolygon[i];
        const Point b = clipPolygon[(i + 1) % clipPolygon.size()];

        result = clipConvexPolygonByHalfPlane(result, a, b, true, eps);

        if (result.empty()) {
            break;
        }
    }

    return result;
}

std::vector<std::vector<Point>> convexBooleanOp(
    const std::vector<Point>& a,
    const std::vector<Point>& b,
    ConvexBooleanOp op,
    double eps
) {
    std::vector<Point> A = makeCCW(a);
    std::vector<Point> B = makeCCW(b);

    const bool validA = validPolygon(A, eps);
    const bool validB = validPolygon(B, eps);

    if (op == ConvexBooleanOp::Intersection) {
        if (!validA || !validB) {
            return {};
        }

        std::vector<Point> intersection = clipConvexPolygon(A, B, eps);

        if (validPolygon(intersection, eps)) {
            return {intersection};
        }

        return {};
    }

    if (op == ConvexBooleanOp::Difference) {
        if (!validA) {
            return {};
        }

        if (!validB) {
            return {A};
        }

        std::vector<std::vector<Point>> pieces;

        for (size_t i = 0; i < B.size(); ++i) {
            const Point edgeA = B[i];
            const Point edgeB = B[(i + 1) % B.size()];

            std::vector<Point> piece =
                clipConvexPolygonByHalfPlane(A, edgeA, edgeB, false, eps);

            if (validPolygon(piece, eps)) {
                pieces.push_back(piece);
            }
        }

        return pieces;
    }

    // Union:
    //
    // A ∪ B = B ∪ (A \ B)
    //
    // Разность мы возвращаем как набор выпуклых кусков.
    // Для визуализации этого достаточно.

    std::vector<std::vector<Point>> result;

    if (validB) {
        result.push_back(B);
    }

    std::vector<std::vector<Point>> difference =
        convexBooleanOp(A, B, ConvexBooleanOp::Difference, eps);

    for (auto& piece : difference) {
        result.push_back(std::move(piece));
    }

    return result;
}

} // namespace geometry
