#include "orientation.h"

#include <algorithm>
#include <cmath>

namespace geometry {

Orientation orientation(Point a, Point b, Point p, double eps) {
    const Point ab = b - a;
    const Point ap = p - a;

    const double cr = cross(ab, ap);

    const double scale = std::sqrt(norm2(ab)) * std::sqrt(norm2(ap));
    const double tolerance = eps * std::max(1.0, scale);

    if (cr > tolerance) {
        return Orientation::Left;
    }

    if (cr < -tolerance) {
        return Orientation::Right;
    }

    return Orientation::Collinear;
}

int orientationSign(Point a, Point b, Point p, double eps) {
    return static_cast<int>(orientation(a, b, p, eps));
}

double distanceToLine(Point a, Point b, Point p, double eps) {
    const Point ab = b - a;
    const Point ap = p - a;

    const double len = std::sqrt(norm2(ab));

    if (len <= eps) {
        return std::sqrt(norm2(ap));
    }

    return std::abs(cross(ab, ap)) / len;
}

Orientation orientationWithDistanceTolerance(
    Point a,
    Point b,
    Point p,
    double distanceTolerance,
    double eps
    ) {
    const Point ab = b - a;
    const Point ap = p - a;

    const double abLen = std::sqrt(norm2(ab));

    // Если A и B совпадают, прямая не определена.
    // В интерактивном режиме считаем такой случай коллинеарным.
    if (abLen <= eps) {
        return Orientation::Collinear;
    }

    const double cr = cross(ab, ap);

    // Расстояние от точки до прямой:
    //
    //     |cross(AB, AP)|
    //     ----------------
    //          |AB|
    //
    const double distance = std::abs(cr) / abLen;

    if (distanceTolerance > 0.0 && distance <= distanceTolerance) {
        return Orientation::Collinear;
    }

    // Числовой допуск на случай очень мелких погрешностей.
    const double apLen = std::sqrt(norm2(ap));
    const double numericTolerance = eps * std::max(1.0, abLen * apLen);

    if (cr > numericTolerance) {
        return Orientation::Left;
    }

    if (cr < -numericTolerance) {
        return Orientation::Right;
    }

    return Orientation::Collinear;
}

} // namespace geometry