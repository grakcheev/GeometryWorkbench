#pragma once

#include "point.h"

namespace geometry {

enum class Orientation {
    Right = -1,
    Collinear = 0,
    Left = 1
};

// Обычный предикат с числовым допуском.
Orientation orientation(Point a, Point b, Point p, double eps = 1e-12);

int orientationSign(Point a, Point b, Point p, double eps = 1e-12);

// Расстояние от точки до прямой, содержащей отрезок AB.
double distanceToLine(Point a, Point b, Point p, double eps = 1e-12);

// Предикат с пользовательским допуском по расстоянию до прямой.
// Если точка находится не дальше чем distanceTolerance от прямой,
// возвращается Orientation::Collinear.
Orientation orientationWithDistanceTolerance(
    Point a,
    Point b,
    Point p,
    double distanceTolerance = 0.0,
    double eps = 1e-12
    );

} // namespace geometry