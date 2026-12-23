cmake_minimum_required(VERSION 3.16)

project(GeometryWorkbench CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CMAKE_AUTOMOC ON)

find_package(Qt6 COMPONENTS Widgets QUIET)

if(NOT Qt6_FOUND)
    find_package(Qt5 COMPONENTS Widgets REQUIRED)
endif()

add_library(geometry STATIC
    src/lib/geometry/point.h
    src/lib/geometry/orientation.h
    src/lib/geometry/orientation.cpp
    src/lib/geometry/segment_intersection.h
    src/lib/geometry/segment_intersection.cpp
    src/lib/geometry/convex_hull.h
    src/lib/geometry/convex_hull.cpp
    src/lib/geometry/delaunay.h
    src/lib/geometry/delaunay.cpp
    src/lib/geometry/convex_polygon_ops.h
    src/lib/geometry/convex_polygon_ops.cpp
    src/lib/geometry/big_integer.h
    src/lib/geometry/big_integer.cpp
    src/lib/geometry/exact_orientation.h
    src/lib/geometry/exact_orientation.cpp
    src/lib/geometry/point_in_convex.h
    src/lib/geometry/point_in_convex.cpp
    src/lib/geometry/point_in_polygon.h
    src/lib/geometry/point_in_polygon.cpp
    src/lib/geometry/bezier.h
    src/lib/geometry/bezier.cpp
)

target_include_directories(geometry PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/src/lib
)

add_library(geometry_qt STATIC
    src/lib/geometry_qt/conversion.h
    src/lib/geometry_qt/conversion.cpp
)

target_include_directories(geometry_qt PUBLIC
    ${CMAKE_CURRENT_SOURCE_DIR}/src/lib
)

target_link_libraries(geometry_qt PUBLIC
    geometry
)

if(Qt6_FOUND)
    target_link_libraries(geometry_qt PUBLIC Qt6::Widgets)
else()
    target_link_libraries(geometry_qt PUBLIC Qt5::Widgets)
endif()

add_executable(GeometryWorkbench
    src/apps/GeometryWorkbench/main.cpp
    src/apps/GeometryWorkbench/MainWindow.h
    src/apps/GeometryWorkbench/MainWindow.cpp
    src/apps/GeometryWorkbench/CanvasWidget.h
    src/apps/GeometryWorkbench/CanvasWidget.cpp
    src/apps/GeometryWorkbench/ExactOrientationWidget.h
    src/apps/GeometryWorkbench/ExactOrientationWidget.cpp
)

target_link_libraries(GeometryWorkbench PRIVATE
    geometry
    geometry_qt
)

if(Qt6_FOUND)
    target_link_libraries(GeometryWorkbench PRIVATE Qt6::Widgets)
else()
    target_link_libraries(GeometryWorkbench PRIVATE Qt5::Widgets)
endif()
