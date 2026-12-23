#include "conversion.h"

namespace geometry_qt {

geometry::Point toModel(QPointF screen, double widgetHeight) {
    return {
        screen.x(),
        widgetHeight - screen.y()
    };
}

QPointF toScreen(geometry::Point model, double widgetHeight) {
    return {
        model.x,
        widgetHeight - model.y
    };
}

} // namespace geometry_qt
