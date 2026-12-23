#pragma once

#include <cmath>

namespace geometry {

struct Point {
    double x = 0.0;
    double y = 0.0;
};

inline Point operator+(Point a, Point b) {
    return {a.x + b.x, a.y + b.y};
}

inline Point operator-(Point a, Point b) {
    return {a.x - b.x, a.y - b.y};
}

inline Point operator*(Point a, double k) {
    return {a.x * k, a.y * k};
}

inline Point operator*(double k, Point a) {
    return a * k;
}

inline double cross(Point a, Point b) {
    return a.x * b.y - a.y * b.x;
}

inline double dot(Point a, Point b) {
    return a.x * b.x + a.y * b.y;
}

inline double norm2(Point a) {
    return dot(a, a);
}

inline bool approxEqual(Point a, Point b, double eps = 1e-12) {
    return std::abs(a.x - b.x) <= eps &&
           std::abs(a.y - b.y) <= eps;
}

} // namespace geometry
