#pragma once

#include <QWidget>

#include <array>
#include <vector>

#include <geometry/point.h>
#include <geometry/orientation.h>
#include <geometry/segment_intersection.h>
#include <geometry/convex_hull.h>
#include <geometry/delaunay.h>
#include <geometry/convex_polygon_ops.h>
#include <geometry/point_in_convex.h>
#include <geometry/point_in_polygon.h>
#include <geometry/bezier.h>

class CanvasWidget : public QWidget {
    Q_OBJECT

public:
    enum class Mode {
        Orientation,
        SegmentIntersection,
        ConvexHull,
        Delaunay,
        Intersection,
        Union,
        Difference,
        PointInConvex,
        PointInArbitrary,
        Bezier
    };

    explicit CanvasWidget(QWidget* parent = nullptr);

    void setMode(Mode mode);
    void setOnline(bool value);
    void setShowCircles(bool value);
    void setT(double value);
    void addContour();
    void calculate();
    void clear();

protected:
    void paintEvent(QPaintEvent* event) override;
    void mousePressEvent(QMouseEvent* event) override;
    void mouseMoveEvent(QMouseEvent* event) override;
    void mouseReleaseEvent(QMouseEvent* event) override;

private:
    enum class OpStage {
        InputA,
        InputB,
        Ready
    };

    enum class ConvexStage {
        InputVertices,
        PointMode
    };

    enum class ArbitraryStage {
        InputContours,
        PointMode
    };

    struct OpDrag {
        int list = -1;
        int index = -1;
    };

    struct ContourDrag {
        int contour = -1;
        int index = -1;
        bool query = false;
    };

    geometry::Point toModel(QPointF screen) const;
    QPointF toScreen(geometry::Point model) const;

    int findPoint(QPointF screen) const;
    OpDrag findOpPoint(QPointF screen) const;
    int findConvexPoint(QPointF screen) const;
    ContourDrag findArbitraryPoint(QPointF screen) const;

    void recompute();
    void recomputePolygons();
    void recomputePointResults();

    void advancePolygonStage();
    void advanceConvexStage();
    void finishArbitraryInput();

    void markStaleIfOffline();

    geometry::ConvexBooleanOp currentOp() const;

    Mode mode_ = Mode::Orientation;
    bool online_ = true;
    bool showCircles_ = true;
    double t_ = 0.5;

    std::vector<geometry::Point> points_;
    int dragged_ = -1;

    bool hasOrientation_ = false;
    geometry::Orientation orientationValue_ = geometry::Orientation::Collinear;

    bool hasIntersection_ = false;
    geometry::SegmentIntersectionResult intersection_;

    std::vector<geometry::Point> hull_;
    std::vector<std::array<geometry::Point, 3>> triangles_;

    std::vector<geometry::Point> rawA_;
    std::vector<geometry::Point> rawB_;

    std::vector<geometry::Point> hullA_;
    std::vector<geometry::Point> hullB_;

    std::vector<std::vector<geometry::Point>> resultPieces_;

    OpStage opStage_ = OpStage::InputA;
    OpDrag opDragged_;

    std::vector<geometry::Point> convexRaw_;
    std::vector<geometry::Point> convexPoly_;
    geometry::Point convexQuery_;
    bool hasConvexQuery_ = false;
    geometry::PointInConvexResult convexResult_ = geometry::PointInConvexResult::Outside;
    bool hasConvexResult_ = false;
    ConvexStage convexStage_ = ConvexStage::InputVertices;
    int convexDrag_ = -1;

    std::vector<std::vector<geometry::Point>> arbitraryContours_;
    int currentContour_ = 0;
    ArbitraryStage arbitraryStage_ = ArbitraryStage::InputContours;
    geometry::Point arbitraryQuery_;
    bool hasArbitraryQuery_ = false;
    geometry::PointInPolygonResult arbitraryResult_ = geometry::PointInPolygonResult::Outside;
    bool hasArbitraryResult_ = false;
    ContourDrag arbitraryDrag_;
};
