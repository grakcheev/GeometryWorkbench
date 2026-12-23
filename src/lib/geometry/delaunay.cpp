#include "delaunay.h"
#include "convex_hull.h"

#include <algorithm>
#include <cmath>
#include <limits>
#include <utility>

namespace geometry {

namespace {

struct Triangle {
    int a;
    int b;
    int c;
};

std::pair<int, int> undirectedEdge(int u, int v) {
    if (u < v) {
        return std::make_pair(u, v);
    }

    return std::make_pair(v, u);
}

bool triangleHasEdge(const Triangle& t, const std::pair<int, int>& e) {
    return undirectedEdge(t.a, t.b) == e ||
           undirectedEdge(t.b, t.c) == e ||
           undirectedEdge(t.c, t.a) == e;
}

bool circumcircleContains(Point a, Point b, Point c, Point p, double eps) {
    Point center;
    double radius;

    if (!circumcircle(a, b, c, center, radius, eps)) {
        return false;
    }

    const double r2 = radius * radius;
    const double d2 = norm2(p - center);

    const double tolerance = eps * std::max(1.0, r2);

    return d2 <= r2 + tolerance;
}

} // namespace

bool circumcircle(
    Point a,
    Point b,
    Point c,
    Point& center,
    double& radius,
    double eps
) {
    const double ax = a.x;
    const double ay = a.y;
    const double bx = b.x;
    const double by = b.y;
    const double cx = c.x;
    const double cy = c.y;

    const double d = 2.0 * (
        ax * (by - cy) +
        bx * (cy - ay) +
        cx * (ay - by)
    );

    if (std::abs(d) <= eps) {
        return false;
    }

    const double a2 = ax * ax + ay * ay;
    const double b2 = bx * bx + by * by;
    const double c2 = cx * cx + cy * cy;

    const double ux = (
        a2 * (by - cy) +
        b2 * (cy - ay) +
        c2 * (ay - by)
    ) / d;

    const double uy = (
        a2 * (cx - bx) +
        b2 * (ax - cx) +
        c2 * (bx - ax)
    ) / d;

    center = {ux, uy};
    radius = std::sqrt(norm2(a - center));

    return true;
}

std::vector<std::array<Point, 3>> delaunayTriangulate(
    const std::vector<Point>& points,
    double eps
) {
    std::vector<Point> pts;

    for (const Point& p : points) {
        bool duplicate = false;

        for (const Point& q : pts) {
            if (approxEqual(p, q, eps)) {
                duplicate = true;
                break;
            }
        }

        if (!duplicate) {
            pts.push_back(p);
        }
    }

    if (pts.size() < 3) {
        return {};
    }

    if (convexHull(pts, eps).size() < 3) {
        return {};
    }

    double minX = std::numeric_limits<double>::max();
    double minY = std::numeric_limits<double>::max();
    double maxX = std::numeric_limits<double>::lowest();
    double maxY = std::numeric_limits<double>::lowest();

    for (const Point& p : pts) {
        minX = std::min(minX, p.x);
        minY = std::min(minY, p.y);
        maxX = std::max(maxX, p.x);
        maxY = std::max(maxY, p.y);
    }

    const double dx = maxX - minX;
    const double dy = maxY - minY;

    double dmax = std::max(dx, dy);

    if (dmax <= eps) {
        dmax = 1.0;
    }

    const Point mid{
        (minX + maxX) * 0.5,
        (minY + maxY) * 0.5
    };

    const Point superA{
        mid.x - 20.0 * dmax,
        mid.y - dmax
    };

    const Point superB{
        mid.x,
        mid.y + 20.0 * dmax
    };

    const Point superC{
        mid.x + 20.0 * dmax,
        mid.y - dmax
    };

    std::vector<Point> all = pts;

    all.push_back(superA);
    all.push_back(superB);
    all.push_back(superC);

    const int n = static_cast<int>(pts.size());

    std::vector<Triangle> triangles;
    triangles.push_back({n, n + 1, n + 2});

    for (int pIndex = 0; pIndex < n; ++pIndex) {
        const Point p = all[static_cast<size_t>(pIndex)];

        std::vector<char> bad(triangles.size(), 0);

        for (size_t i = 0; i < triangles.size(); ++i) {
            const Triangle& t = triangles[i];

            if (circumcircleContains(
                    all[static_cast<size_t>(t.a)],
                    all[static_cast<size_t>(t.b)],
                    all[static_cast<size_t>(t.c)],
                    p,
                    eps
                )) {
                bad[i] = 1;
            }
        }

        std::vector<std::pair<int, int>> boundary;

        for (size_t i = 0; i < triangles.size(); ++i) {
            if (!bad[i]) {
                continue;
            }

            const Triangle& t = triangles[i];

            const std::pair<int, int> edges[3] = {
                {t.a, t.b},
                {t.b, t.c},
                {t.c, t.a}
            };

            for (const auto& edge : edges) {
                const auto ue = undirectedEdge(edge.first, edge.second);

                bool shared = false;

                for (size_t j = 0; j < triangles.size(); ++j) {
                    if (i == j || !bad[j]) {
                        continue;
                    }

                    if (triangleHasEdge(triangles[j], ue)) {
                        shared = true;
                        break;
                    }
                }

                if (!shared) {
                    boundary.push_back(edge);
                }
            }
        }

        std::vector<Triangle> nextTriangles;

        for (size_t i = 0; i < triangles.size(); ++i) {
            if (!bad[i]) {
                nextTriangles.push_back(triangles[i]);
            }
        }

        for (const auto& edge : boundary) {
            nextTriangles.push_back({edge.first, edge.second, pIndex});
        }

        triangles.swap(nextTriangles);
    }

    std::vector<std::array<Point, 3>> result;

    for (const Triangle& t : triangles) {
        if (t.a >= n || t.b >= n || t.c >= n) {
            continue;
        }

        const Point a = pts[static_cast<size_t>(t.a)];
        const Point b = pts[static_cast<size_t>(t.b)];
        const Point c = pts[static_cast<size_t>(t.c)];

        const double area2 = std::abs(cross(b - a, c - a));

        if (area2 <= eps) {
            continue;
        }

        result.push_back({a, b, c});
    }

    return result;
}

} // namespace geometry
