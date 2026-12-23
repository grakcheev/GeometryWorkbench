#pragma once

#include <QPointF>

#include <geometry/point.h>

namespace geometry_qt {

geometry::Point toModel(QPointF screen, double widgetHeight);
QPointF toScreen(geometry::Point model, double widgetHeight);

} // namespace geometry_qt
