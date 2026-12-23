#!/usr/bin/env bash

set -euo pipefail

echo "Adding tasks 3, 11, 12, 13 to existing GeometryWorkbench..."

mkdir -p src/lib/geometry
mkdir -p src/lib/geometry_qt
mkdir -p src/apps/GeometryWorkbench

# -------------------------------------------------------------------
# big_integer.h
# -------------------------------------------------------------------

cat > src/lib/geometry/big_integer.h <<'EOF'
#pragma once

#include <cstdint>
#include <string>
#include <vector>

namespace geometry {

class BigInteger {
public:
    BigInteger(long long value = 0);

    static bool parse(const std::string& s, BigInteger& out);

    std::string toString() const;

    bool isZero() const;
    int sign() const;

    BigInteger operator-() const;

    BigInteger operator+(const BigInteger& other) const;
    BigInteger operator-(const BigInteger& other) const;
    BigInteger operator*(const BigInteger& other) const;

private:
    static constexpr uint32_t BASE = 1000000000;

    int sign_ = 0;
    std::vector<uint32_t> digits_;

    void normalize();

    static int compareAbs(const BigInteger& a, const BigInteger& b);
    static BigInteger addAbs(const BigInteger& a, const BigInteger& b);
    static BigInteger subAbs(const BigInteger& a, const BigInteger& b);
};

} // namespace geometry
EOF

# -------------------------------------------------------------------
# big_integer.cpp
# -------------------------------------------------------------------

cat > src/lib/geometry/big_integer.cpp <<'EOF'
#include "big_integer.h"

#include <algorithm>
#include <cctype>

namespace geometry {

BigInteger::BigInteger(long long value) {
    if (value == 0) {
        sign_ = 0;
        return;
    }

    sign_ = (value > 0) ? 1 : -1;

    unsigned long long mag;

    if (value < 0) {
        mag = static_cast<unsigned long long>(-(value + 1)) + 1ULL;
    } else {
        mag = static_cast<unsigned long long>(value);
    }

    while (mag > 0) {
        digits_.push_back(static_cast<uint32_t>(mag % BASE));
        mag /= BASE;
    }
}

bool BigInteger::parse(const std::string& s, BigInteger& out) {
    size_t left = 0;
    size_t right = s.size();

    while (left < right &&
           std::isspace(static_cast<unsigned char>(s[left]))) {
        ++left;
    }

    while (right > left &&
           std::isspace(static_cast<unsigned char>(s[right - 1]))) {
        --right;
    }

    if (left == right) {
        return false;
    }

    int sign = 1;

    if (s[left] == '+') {
        ++left;
    } else if (s[left] == '-') {
        sign = -1;
        ++left;
    }

    if (left == right) {
        return false;
    }

    for (size_t i = left; i < right; ++i) {
        if (!std::isdigit(static_cast<unsigned char>(s[i]))) {
            return false;
        }
    }

    std::vector<uint32_t> digits;

    for (int i = static_cast<int>(right); i > static_cast<int>(left); i -= 9) {
        int chunkStart = std::max(static_cast<int>(left), i - 9);

        uint32_t chunk = 0;

        for (int j = chunkStart; j < i; ++j) {
            chunk = chunk * 10 + static_cast<uint32_t>(s[static_cast<size_t>(j)] - '0');
        }

        digits.push_back(chunk);
    }

    out.digits_ = std::move(digits);
    out.sign_ = sign;
    out.normalize();

    return true;
}

std::string BigInteger::toString() const {
    if (sign_ == 0) {
        return "0";
    }

    std::string result;

    if (sign_ < 0) {
        result += '-';
    }

    result += std::to_string(digits_.back());

    for (int i = static_cast<int>(digits_.size()) - 2; i >= 0; --i) {
        std::string chunk = std::to_string(digits_[static_cast<size_t>(i)]);

        if (chunk.size() < 9) {
            result += std::string(9 - chunk.size(), '0');
        }

        result += chunk;
    }

    return result;
}

bool BigInteger::isZero() const {
    return sign_ == 0;
}

int BigInteger::sign() const {
    return sign_;
}

BigInteger BigInteger::operator-() const {
    BigInteger result = *this;

    if (result.sign_ != 0) {
        result.sign_ = -result.sign_;
    }

    return result;
}

BigInteger BigInteger::operator+(const BigInteger& other) const {
    if (sign_ == 0) {
        return other;
    }

    if (other.sign_ == 0) {
        return *this;
    }

    if (sign_ == other.sign_) {
        BigInteger result = addAbs(*this, other);
        result.sign_ = sign_;
        return result;
    }

    int cmp = compareAbs(*this, other);

    if (cmp == 0) {
        return BigInteger(0);
    }

    if (cmp > 0) {
        BigInteger result = subAbs(*this, other);
        result.sign_ = sign_;
        return result;
    }

    BigInteger result = subAbs(other, *this);
    result.sign_ = other.sign_;
    return result;
}

BigInteger BigInteger::operator-(const BigInteger& other) const {
    return *this + (-other);
}

BigInteger BigInteger::operator*(const BigInteger& other) const {
    if (isZero() || other.isZero()) {
        return BigInteger(0);
    }

    BigInteger result;
    result.digits_.assign(digits_.size() + other.digits_.size(), 0);
    result.sign_ = 1;

    for (size_t i = 0; i < digits_.size(); ++i) {
        uint64_t carry = 0;

        for (size_t j = 0; j < other.digits_.size(); ++j) {
            uint64_t cur =
                result.digits_[i + j] +
                carry +
                static_cast<uint64_t>(digits_[i]) * other.digits_[j];

            result.digits_[i + j] = static_cast<uint32_t>(cur % BASE);
            carry = cur / BASE;
        }

        size_t pos = i + other.digits_.size();

        while (carry > 0) {
            if (pos == result.digits_.size()) {
                result.digits_.push_back(0);
            }

            uint64_t cur = result.digits_[pos] + carry;
            result.digits_[pos] = static_cast<uint32_t>(cur % BASE);
            carry = cur / BASE;
            ++pos;
        }
    }

    result.normalize();

    if (result.isZero()) {
        result.sign_ = 0;
    } else {
        result.sign_ = sign_ * other.sign_;
    }

    return result;
}

void BigInteger::normalize() {
    while (!digits_.empty() && digits_.back() == 0) {
        digits_.pop_back();
    }

    if (digits_.empty()) {
        sign_ = 0;
    }
}

int BigInteger::compareAbs(const BigInteger& a, const BigInteger& b) {
    if (a.digits_.size() != b.digits_.size()) {
        return (a.digits_.size() < b.digits_.size()) ? -1 : 1;
    }

    for (int i = static_cast<int>(a.digits_.size()) - 1; i >= 0; --i) {
        const uint32_t da = a.digits_[static_cast<size_t>(i)];
        const uint32_t db = b.digits_[static_cast<size_t>(i)];

        if (da != db) {
            return (da < db) ? -1 : 1;
        }
    }

    return 0;
}

BigInteger BigInteger::addAbs(const BigInteger& a, const BigInteger& b) {
    BigInteger result;
    result.sign_ = 1;

    const size_t n = std::max(a.digits_.size(), b.digits_.size());

    result.digits_.resize(n);

    uint64_t carry = 0;

    for (size_t i = 0; i < n; ++i) {
        uint64_t sum = carry;

        if (i < a.digits_.size()) {
            sum += a.digits_[i];
        }

        if (i < b.digits_.size()) {
            sum += b.digits_[i];
        }

        result.digits_[i] = static_cast<uint32_t>(sum % BASE);
        carry = sum / BASE;
    }

    if (carry > 0) {
        result.digits_.push_back(static_cast<uint32_t>(carry));
    }

    result.normalize();

    return result;
}

BigInteger BigInteger::subAbs(const BigInteger& a, const BigInteger& b) {
    BigInteger result;
    result.sign_ = 1;

    result.digits_.resize(a.digits_.size());

    uint64_t borrow = 0;

    for (size_t i = 0; i < a.digits_.size(); ++i) {
        int64_t cur = static_cast<int64_t>(a.digits_[i]) - static_cast<int64_t>(borrow);

        if (i < b.digits_.size()) {
            cur -= static_cast<int64_t>(b.digits_[i]);
        }

        if (cur < 0) {
            cur += BASE;
            borrow = 1;
        } else {
            borrow = 0;
        }

        result.digits_[i] = static_cast<uint32_t>(cur);
    }

    result.normalize();

    return result;
}

} // namespace geometry
EOF

# -------------------------------------------------------------------
# exact_orientation.h
# -------------------------------------------------------------------

cat > src/lib/geometry/exact_orientation.h <<'EOF'
#pragma once

#include "big_integer.h"

namespace geometry {

struct ExactPoint {
    BigInteger x;
    BigInteger y;
};

BigInteger exactCrossProduct(
    const ExactPoint& a,
    const ExactPoint& b,
    const ExactPoint& p
);

int exactOrientation(
    const ExactPoint& a,
    const ExactPoint& b,
    const ExactPoint& p
);

bool parseExactPoint(
    const std::string& sx,
    const std::string& sy,
    ExactPoint& out
);

} // namespace geometry
EOF

# -------------------------------------------------------------------
# exact_orientation.cpp
# -------------------------------------------------------------------

cat > src/lib/geometry/exact_orientation.cpp <<'EOF'
#include "exact_orientation.h"

namespace geometry {

BigInteger exactCrossProduct(
    const ExactPoint& a,
    const ExactPoint& b,
    const ExactPoint& p
) {
    const BigInteger abx = b.x - a.x;
    const BigInteger aby = b.y - a.y;

    const BigInteger apx = p.x - a.x;
    const BigInteger apy = p.y - a.y;

    return abx * apy - aby * apx;
}

int exactOrientation(
    const ExactPoint& a,
    const ExactPoint& b,
    const ExactPoint& p
) {
    return exactCrossProduct(a, b, p).sign();
}

bool parseExactPoint(
    const std::string& sx,
    const std::string& sy,
    ExactPoint& out
) {
    return BigInteger::parse(sx, out.x) &&
           BigInteger::parse(sy, out.y);
}

} // namespace geometry
EOF

# -------------------------------------------------------------------
# point_in_convex.h
# -------------------------------------------------------------------

cat > src/lib/geometry/point_in_convex.h <<'EOF'
#pragma once

#include "point.h"

#include <vector>

namespace geometry {

enum class PointInConvexResult {
    Outside,
    Inside,
    Boundary
};

PointInConvexResult classifyPointInConvexPolygon(
    const std::vector<Point>& polygon,
    Point p,
    double boundaryEps = 5.0,
    double eps = 1e-12
);

} // namespace geometry
EOF

# -------------------------------------------------------------------
# point_in_convex.cpp
# -------------------------------------------------------------------

cat > src/lib/geometry/point_in_convex.cpp <<'EOF'
#include "point_in_convex.h"
#include "orientation.h"

#include <algorithm>
#include <cmath>

namespace geometry {

namespace {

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

double pointSegmentDistance(Point a, Point b, Point p, double eps) {
    const Point ab = b - a;
    const double len2 = norm2(ab);

    if (len2 <= eps * eps) {
        return std::sqrt(norm2(p - a));
    }

    double t = dot(p - a, ab) / len2;

    t = std::clamp(t, 0.0, 1.0);

    const Point closest = a + ab * t;

    return std::sqrt(norm2(p - closest));
}

} // namespace

PointInConvexResult classifyPointInConvexPolygon(
    const std::vector<Point>& polygon,
    Point p,
    double boundaryEps,
    double eps
) {
    if (polygon.size() < 3) {
        return PointInConvexResult::Outside;
    }

    for (size_t i = 0; i < polygon.size(); ++i) {
        const Point a = polygon[i];
        const Point b = polygon[(i + 1) % polygon.size()];

        if (pointSegmentDistance(a, b, p, eps) <= boundaryEps) {
            return PointInConvexResult::Boundary;
        }
    }

    const double area2 = signedArea2(polygon);
    const bool ccw = area2 >= 0.0;

    for (size_t i = 0; i < polygon.size(); ++i) {
        const Point a = polygon[i];
        const Point b = polygon[(i + 1) % polygon.size()];

        const Orientation o = orientation(a, b, p, eps);

        if (ccw) {
            if (o == Orientation::Right) {
                return PointInConvexResult::Outside;
            }
        } else {
            if (o == Orientation::Left) {
                return PointInConvexResult::Outside;
            }
        }
    }

    return PointInConvexResult::Inside;
}

} // namespace geometry
EOF

# -------------------------------------------------------------------
# point_in_polygon.h
# -------------------------------------------------------------------

cat > src/lib/geometry/point_in_polygon.h <<'EOF'
#pragma once

#include "point.h"

#include <vector>

namespace geometry {

enum class PointInPolygonResult {
    Outside,
    Inside,
    Boundary
};

PointInPolygonResult classifyPointInPolygon(
    const std::vector<std::vector<Point>>& contours,
    Point p,
    double boundaryEps = 5.0,
    double eps = 1e-12
);

} // namespace geometry
EOF

# -------------------------------------------------------------------
# point_in_polygon.cpp
# -------------------------------------------------------------------

cat > src/lib/geometry/point_in_polygon.cpp <<'EOF'
#include "point_in_polygon.h"

#include <cmath>

namespace geometry {

namespace {

double pointSegmentDistance(Point a, Point b, Point p, double eps) {
    const Point ab = b - a;
    const double len2 = norm2(ab);

    if (len2 <= eps * eps) {
        return std::sqrt(norm2(p - a));
    }

    double t = dot(p - a, ab) / len2;

    if (t < 0.0) {
        t = 0.0;
    }

    if (t > 1.0) {
        t = 1.0;
    }

    const Point closest = a + ab * t;

    return std::sqrt(norm2(p - closest));
}

} // namespace

PointInPolygonResult classifyPointInPolygon(
    const std::vector<std::vector<Point>>& contours,
    Point p,
    double boundaryEps,
    double eps
) {
    // Сначала проверяем границу с допуском.
    for (const auto& contour : contours) {
        if (contour.size() < 2) {
            continue;
        }

        for (size_t i = 0; i < contour.size(); ++i) {
            const Point a = contour[i];
            const Point b = contour[(i + 1) % contour.size()];

            if (pointSegmentDistance(a, b, p, eps) <= boundaryEps) {
                return PointInPolygonResult::Boundary;
            }
        }
    }

    // Even-odd rule: пускаем луч вправо.
    bool inside = false;

    for (const auto& contour : contours) {
        if (contour.size() < 2) {
            continue;
        }

        for (size_t i = 0; i < contour.size(); ++i) {
            const Point a = contour[i];
            const Point b = contour[(i + 1) % contour.size()];

            if ((a.y > p.y) != (b.y > p.y)) {
                const double xIntersection =
                    a.x + (p.y - a.y) * (b.x - a.x) / (b.y - a.y);

                if (xIntersection > p.x + eps) {
                    inside = !inside;
                }
            }
        }
    }

    if (inside) {
        return PointInPolygonResult::Inside;
    }

    return PointInPolygonResult::Outside;
}

} // namespace geometry
EOF

# -------------------------------------------------------------------
# bezier.h
# -------------------------------------------------------------------

cat > src/lib/geometry/bezier.h <<'EOF'
#pragma once

#include "point.h"

#include <vector>

namespace geometry {

Point bezierPoint(
    const std::vector<Point>& controls,
    double t
);

std::vector<std::vector<Point>> deCasteljauLevels(
    const std::vector<Point>& controls,
    double t
);

std::vector<Point> sampleBezier(
    const std::vector<Point>& controls,
    int segments = 64
);

} // namespace geometry
EOF

# -------------------------------------------------------------------
# bezier.cpp
# -------------------------------------------------------------------

cat > src/lib/geometry/bezier.cpp <<'EOF'
#include "bezier.h"

#include <algorithm>

namespace geometry {

Point bezierPoint(
    const std::vector<Point>& controls,
    double t
) {
    if (controls.empty()) {
        return {};
    }

    std::vector<Point> points = controls;

    while (points.size() > 1) {
        std::vector<Point> next;

        for (size_t i = 0; i + 1 < points.size(); ++i) {
            next.push_back(points[i] * (1.0 - t) + points[i + 1] * t);
        }

        points.swap(next);
    }

    return points.front();
}

std::vector<std::vector<Point>> deCasteljauLevels(
    const std::vector<Point>& controls,
    double t
) {
    std::vector<std::vector<Point>> levels;

    if (controls.empty()) {
        return levels;
    }

    std::vector<Point> points = controls;
    levels.push_back(points);

    while (points.size() > 1) {
        std::vector<Point> next;

        for (size_t i = 0; i + 1 < points.size(); ++i) {
            next.push_back(points[i] * (1.0 - t) + points[i + 1] * t);
        }

        levels.push_back(next);
        points.swap(next);
    }

    return levels;
}

std::vector<Point> sampleBezier(
    const std::vector<Point>& controls,
    int segments
) {
    std::vector<Point> result;

    if (controls.empty()) {
        return result;
    }

    if (segments < 1) {
        segments = 1;
    }

    for (int i = 0; i <= segments; ++i) {
        const double t = static_cast<double>(i) / static_cast<double>(segments);
        result.push_back(bezierPoint(controls, t));
    }

    return result;
}

} // namespace geometry
EOF

# -------------------------------------------------------------------
# ExactOrientationWidget.h
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/ExactOrientationWidget.h <<'EOF'
#pragma once

#include <QWidget>

class QLineEdit;
class QLabel;

class ExactOrientationWidget : public QWidget {
    Q_OBJECT

public:
    explicit ExactOrientationWidget(QWidget* parent = nullptr);

private:
    void calculate();
    void fillExample();

    QLineEdit* axEdit_ = nullptr;
    QLineEdit* ayEdit_ = nullptr;
    QLineEdit* bxEdit_ = nullptr;
    QLineEdit* byEdit_ = nullptr;
    QLineEdit* pxEdit_ = nullptr;
    QLineEdit* pyEdit_ = nullptr;

    QLabel* resultLabel_ = nullptr;
};
EOF

# -------------------------------------------------------------------
# ExactOrientationWidget.cpp
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/ExactOrientationWidget.cpp <<'EOF'
#include "ExactOrientationWidget.h"

#include <QFormLayout>
#include <QHBoxLayout>
#include <QLabel>
#include <QLineEdit>
#include <QPushButton>
#include <QStringList>
#include <QVBoxLayout>

#include <cmath>

#include <geometry/big_integer.h>
#include <geometry/exact_orientation.h>

namespace {

QString orientationText(int sign) {
    if (sign > 0) {
        return "1 (слева)";
    }

    if (sign < 0) {
        return "-1 (справа)";
    }

    return "0 (на прямой)";
}

} // namespace

ExactOrientationWidget::ExactOrientationWidget(QWidget* parent)
    : QWidget(parent) {

    axEdit_ = new QLineEdit;
    ayEdit_ = new QLineEdit;
    bxEdit_ = new QLineEdit;
    byEdit_ = new QLineEdit;
    pxEdit_ = new QLineEdit;
    pyEdit_ = new QLineEdit;

    auto formLayout = new QFormLayout;

    formLayout->addRow("A.x", axEdit_);
    formLayout->addRow("A.y", ayEdit_);
    formLayout->addRow("B.x", bxEdit_);
    formLayout->addRow("B.y", byEdit_);
    formLayout->addRow("P.x", pxEdit_);
    formLayout->addRow("P.y", pyEdit_);

    auto calculateButton = new QPushButton("Посчитать точно");
    auto exampleButton = new QPushButton("Заполнить пример, где double ошибается");

    auto buttonLayout = new QHBoxLayout;
    buttonLayout->addWidget(exampleButton);
    buttonLayout->addWidget(calculateButton);
    buttonLayout->addStretch();

    resultLabel_ = new QLabel(
        "Введите целые координаты A, B, P.<br>"
        "Поддерживаются очень длинные числа."
    );

    resultLabel_->setWordWrap(true);
    resultLabel_->setTextFormat(Qt::RichText);

    auto mainLayout = new QVBoxLayout(this);
    mainLayout->addLayout(formLayout);
    mainLayout->addLayout(buttonLayout);
    mainLayout->addWidget(resultLabel_);
    mainLayout->addStretch();

    connect(
        calculateButton,
        &QPushButton::clicked,
        this,
        &ExactOrientationWidget::calculate
    );

    connect(
        exampleButton,
        &QPushButton::clicked,
        this,
        &ExactOrientationWidget::fillExample
    );

    fillExample();
}

void ExactOrientationWidget::fillExample() {
    const QString big = "1" + QString(70, '0');
    const QString bigPlusOne = "1" + QString(69, '0') + "1";

    axEdit_->setText("0");
    ayEdit_->setText("0");

    bxEdit_->setText(big);
    byEdit_->setText(bigPlusOne);

    pxEdit_->setText("1");
    pyEdit_->setText("1");

    resultLabel_->setText(
        "Пример заполнен.<br>"
        "Точный предикат должен дать <b>-1 (справа)</b>,<br>"
        "а double обычно дает <b>0 (на прямой)</b>."
    );
}

void ExactOrientationWidget::calculate() {
    geometry::BigInteger ax;
    geometry::BigInteger ay;
    geometry::BigInteger bx;
    geometry::BigInteger by;
    geometry::BigInteger px;
    geometry::BigInteger py;

    QStringList badFields;

    auto readField = [&](QLineEdit* edit,
                         geometry::BigInteger& value,
                         const QString& fieldName) {
        const std::string text = edit->text().trimmed().toStdString();

        const bool ok = geometry::BigInteger::parse(text, value);

        if (!ok) {
            edit->setStyleSheet("background: #ffd6d6;");
            badFields << fieldName;
        } else {
            edit->setStyleSheet("");
        }
    };

    readField(axEdit_, ax, "A.x");
    readField(ayEdit_, ay, "A.y");
    readField(bxEdit_, bx, "B.x");
    readField(byEdit_, by, "B.y");
    readField(pxEdit_, px, "P.x");
    readField(pyEdit_, py, "P.y");

    if (!badFields.isEmpty()) {
        resultLabel_->setText(
            "Ошибка ввода. Не удалось распознать поля: " +
            badFields.join(", ") +
            ".<br>Нужно ввести целое число, например 123 или -456."
        );

        return;
    }

    const geometry::ExactPoint A{ax, ay};
    const geometry::ExactPoint B{bx, by};
    const geometry::ExactPoint P{px, py};

    const geometry::BigInteger exactCross =
        geometry::exactCrossProduct(A, B, P);

    const int exactSign = exactCross.sign();

    QString exactCrossText =
        QString::fromStdString(exactCross.toString());

    if (exactCrossText.size() > 100) {
        exactCrossText =
            exactCrossText.left(50) +
            " ... " +
            exactCrossText.right(50);
    }

    bool doubleOk = true;

    auto readDouble = [&](QLineEdit* edit) {
        bool localOk = false;
        const double value = edit->text().trimmed().toDouble(&localOk);

        if (!localOk) {
            doubleOk = false;
        }

        return value;
    };

    const double axd = readDouble(axEdit_);
    const double ayd = readDouble(ayEdit_);
    const double bxd = readDouble(bxEdit_);
    const double byd = readDouble(byEdit_);
    const double pxd = readDouble(pxEdit_);
    const double pyd = readDouble(pyEdit_);

    QString doubleText;
    int doubleSign = 0;
    bool doubleValid = false;

    if (doubleOk) {
        const double doubleCross =
            (bxd - axd) * (pyd - ayd) -
            (byd - ayd) * (pxd - axd);

        if (std::isfinite(doubleCross)) {
            doubleValid = true;

            if (doubleCross > 0.0) {
                doubleSign = 1;
            } else if (doubleCross < 0.0) {
                doubleSign = -1;
            } else {
                doubleSign = 0;
            }

            doubleText = orientationText(doubleSign);
        } else {
            doubleText = "некорректный результат (NaN/inf)";
        }
    } else {
        doubleText = "не удалось преобразовать в double";
    }

    QString html;

    html += "<b>Точный результат:</b> " + orientationText(exactSign) + "<br>";
    html += "<b>Точный cross:</b> " + exactCrossText + "<br>";
    html += "<b>double:</b> " + doubleText + "<br>";

    if (doubleValid) {
        if (doubleSign != exactSign) {
            html += "<font color=\"red\">double ошибся</font>";
        } else {
            html += "<font color=\"green\">double совпадает с точным</font>";
        }
    } else {
        html += "<i>double не удалось проверить</i>";
    }

    resultLabel_->setText(html);
}
EOF

# -------------------------------------------------------------------
# CanvasWidget.h
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/CanvasWidget.h <<'EOF'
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
EOF

# -------------------------------------------------------------------
# CanvasWidget.cpp
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/CanvasWidget.cpp <<'EOF'
#include "CanvasWidget.h"

#include <QMouseEvent>
#include <QPainter>
#include <QPainterPath>
#include <QPolygonF>
#include <QtGlobal>

#include <algorithm>
#include <cmath>

#include <geometry_qt/conversion.h>

namespace {

constexpr double kPickRadius = 8.0;

QPointF mousePos(QMouseEvent* event) {
#if QT_VERSION >= QT_VERSION_CHECK(6, 0, 0)
    return event->position();
#else
    return event->localPos();
#endif
}

bool isPolygonOperationMode(CanvasWidget::Mode mode) {
    return mode == CanvasWidget::Mode::Intersection ||
           mode == CanvasWidget::Mode::Union ||
           mode == CanvasWidget::Mode::Difference;
}

} // namespace

CanvasWidget::CanvasWidget(QWidget* parent)
    : QWidget(parent) {
    setMouseTracking(true);
}

void CanvasWidget::setMode(Mode mode) {
    mode_ = mode;
    clear();
}

void CanvasWidget::setOnline(bool value) {
    online_ = value;

    if (online_) {
        recompute();
    }

    update();
}

void CanvasWidget::setShowCircles(bool value) {
    showCircles_ = value;
    update();
}

void CanvasWidget::setT(double value) {
    if (value < 0.0) {
        value = 0.0;
    }

    if (value > 1.0) {
        value = 1.0;
    }

    t_ = value;
    update();
}

void CanvasWidget::addContour() {
    if (mode_ != Mode::PointInArbitrary) {
        return;
    }

    if (arbitraryStage_ != ArbitraryStage::InputContours) {
        return;
    }

    if (arbitraryContours_.empty()) {
        arbitraryContours_.push_back({});
        currentContour_ = 0;
        update();
        return;
    }

    if (currentContour_ >= 0 &&
        currentContour_ < static_cast<int>(arbitraryContours_.size()) &&
        arbitraryContours_[static_cast<size_t>(currentContour_)].size() >= 3) {
        arbitraryContours_.push_back({});
        currentContour_ = static_cast<int>(arbitraryContours_.size()) - 1;
    }

    update();
}

void CanvasWidget::calculate() {
    if (isPolygonOperationMode(mode_)) {
        advancePolygonStage();
    } else if (mode_ == Mode::PointInConvex) {
        advanceConvexStage();
    } else if (mode_ == Mode::PointInArbitrary) {
        if (arbitraryStage_ == ArbitraryStage::InputContours) {
            finishArbitraryInput();
        } else {
            recomputePointResults();
        }
    } else {
        recompute();
    }

    update();
}

void CanvasWidget::clear() {
    points_.clear();
    dragged_ = -1;

    hasOrientation_ = false;
    orientationValue_ = geometry::Orientation::Collinear;

    hasIntersection_ = false;

    hull_.clear();
    triangles_.clear();

    rawA_.clear();
    rawB_.clear();
    hullA_.clear();
    hullB_.clear();

    resultPieces_.clear();

    opStage_ = OpStage::InputA;
    opDragged_ = OpDrag();

    convexRaw_.clear();
    convexPoly_.clear();
    convexQuery_ = geometry::Point{};
    hasConvexQuery_ = false;
    convexResult_ = geometry::PointInConvexResult::Outside;
    hasConvexResult_ = false;
    convexStage_ = ConvexStage::InputVertices;
    convexDrag_ = -1;

    arbitraryContours_.clear();
    arbitraryContours_.push_back({});
    currentContour_ = 0;
    arbitraryStage_ = ArbitraryStage::InputContours;
    arbitraryQuery_ = geometry::Point{};
    hasArbitraryQuery_ = false;
    arbitraryResult_ = geometry::PointInPolygonResult::Outside;
    hasArbitraryResult_ = false;
    arbitraryDrag_ = ContourDrag();

    update();
}

geometry::Point CanvasWidget::toModel(QPointF screen) const {
    return geometry_qt::toModel(screen, height());
}

QPointF CanvasWidget::toScreen(geometry::Point model) const {
    return geometry_qt::toScreen(model, height());
}

int CanvasWidget::findPoint(QPointF screen) const {
    int result = -1;
    double bestDistance = kPickRadius;

    for (size_t i = 0; i < points_.size(); ++i) {
        const QPointF p = toScreen(points_[i]);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            bestDistance = distance;
            result = static_cast<int>(i);
        }
    }

    return result;
}

CanvasWidget::OpDrag CanvasWidget::findOpPoint(QPointF screen) const {
    OpDrag result;
    double bestDistance = kPickRadius;

    for (size_t i = 0; i < rawA_.size(); ++i) {
        const QPointF p = toScreen(rawA_[i]);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            bestDistance = distance;
            result.list = 0;
            result.index = static_cast<int>(i);
        }
    }

    for (size_t i = 0; i < rawB_.size(); ++i) {
        const QPointF p = toScreen(rawB_[i]);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            result.list = 1;
            result.index = static_cast<int>(i);
        }
    }

    return result;
}

int CanvasWidget::findConvexPoint(QPointF screen) const {
    double bestDistance = kPickRadius;

    if (convexStage_ == ConvexStage::PointMode && hasConvexQuery_) {
        const QPointF p = toScreen(convexQuery_);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            return -2;
        }
    }

    int result = -1;

    for (size_t i = 0; i < convexRaw_.size(); ++i) {
        const QPointF p = toScreen(convexRaw_[i]);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            bestDistance = distance;
            result = static_cast<int>(i);
        }
    }

    return result;
}

CanvasWidget::ContourDrag CanvasWidget::findArbitraryPoint(QPointF screen) const {
    ContourDrag result;
    double bestDistance = kPickRadius;

    if (arbitraryStage_ == ArbitraryStage::PointMode && hasArbitraryQuery_) {
        const QPointF p = toScreen(arbitraryQuery_);

        const double dx = p.x() - screen.x();
        const double dy = p.y() - screen.y();
        const double distance = std::sqrt(dx * dx + dy * dy);

        if (distance <= bestDistance) {
            result.query = true;
            return result;
        }
    }

    for (size_t c = 0; c < arbitraryContours_.size(); ++c) {
        const auto& contour = arbitraryContours_[c];

        for (size_t i = 0; i < contour.size(); ++i) {
            const QPointF p = toScreen(contour[i]);

            const double dx = p.x() - screen.x();
            const double dy = p.y() - screen.y();
            const double distance = std::sqrt(dx * dx + dy * dy);

            if (distance <= bestDistance) {
                bestDistance = distance;
                result.contour = static_cast<int>(c);
                result.index = static_cast<int>(i);
                result.query = false;
                return result;
            }
        }
    }

    return result;
}

void CanvasWidget::recompute() {
    hasOrientation_ = false;
    hasIntersection_ = false;

    if (mode_ == Mode::Orientation) {
        if (points_.size() == 3) {
            orientationValue_ = geometry::orientation(
                points_[0],
                points_[1],
                points_[2]
            );

            hasOrientation_ = true;
        }
    } else if (mode_ == Mode::SegmentIntersection) {
        if (points_.size() == 4) {
            intersection_ = geometry::intersectSegments(
                points_[0],
                points_[1],
                points_[2],
                points_[3]
            );

            hasIntersection_ = true;
        }
    } else if (mode_ == Mode::ConvexHull) {
        hull_ = geometry::convexHull(points_);
    } else if (mode_ == Mode::Delaunay) {
        triangles_ = geometry::delaunayTriangulate(points_);
    } else if (isPolygonOperationMode(mode_)) {
        recomputePolygons();
    } else if (mode_ == Mode::PointInConvex ||
               mode_ == Mode::PointInArbitrary) {
        recomputePointResults();
    }
}

void CanvasWidget::recomputePolygons() {
    if (rawA_.size() >= 3) {
        hullA_ = geometry::convexHull(rawA_);
    } else {
        hullA_.clear();
    }

    if (rawB_.size() >= 3) {
        hullB_ = geometry::convexHull(rawB_);
    } else {
        hullB_.clear();
    }

    if (opStage_ == OpStage::Ready &&
        hullA_.size() >= 3 &&
        hullB_.size() >= 3) {
        resultPieces_ = geometry::convexBooleanOp(
            hullA_,
            hullB_,
            currentOp()
        );
    } else {
        resultPieces_.clear();
    }
}

void CanvasWidget::recomputePointResults() {
    if (mode_ == Mode::PointInConvex) {
        if (convexRaw_.size() >= 3) {
            convexPoly_ = geometry::convexHull(convexRaw_);
        } else {
            convexPoly_.clear();
        }

        if (convexStage_ == ConvexStage::PointMode &&
            hasConvexQuery_ &&
            convexPoly_.size() >= 3) {
            convexResult_ = geometry::classifyPointInConvexPolygon(
                convexPoly_,
                convexQuery_,
                5.0
            );

            hasConvexResult_ = true;
        } else {
            hasConvexResult_ = false;
        }
    } else if (mode_ == Mode::PointInArbitrary) {
        if (arbitraryStage_ == ArbitraryStage::PointMode &&
            hasArbitraryQuery_) {
            arbitraryResult_ = geometry::classifyPointInPolygon(
                arbitraryContours_,
                arbitraryQuery_,
                5.0
            );

            hasArbitraryResult_ = true;
        } else {
            hasArbitraryResult_ = false;
        }
    }
}

void CanvasWidget::advancePolygonStage() {
    if (!isPolygonOperationMode(mode_)) {
        return;
    }

    if (opStage_ == OpStage::InputA) {
        if (rawA_.size() >= 3) {
            hullA_ = geometry::convexHull(rawA_);
            opStage_ = OpStage::InputB;
        }
    } else if (opStage_ == OpStage::InputB) {
        if (rawB_.size() >= 3) {
            hullB_ = geometry::convexHull(rawB_);
            opStage_ = OpStage::Ready;
            recomputePolygons();
        }
    } else {
        recomputePolygons();
    }
}

void CanvasWidget::advanceConvexStage() {
    if (mode_ != Mode::PointInConvex) {
        return;
    }

    if (convexStage_ == ConvexStage::InputVertices) {
        if (convexRaw_.size() >= 3) {
            convexPoly_ = geometry::convexHull(convexRaw_);
            convexStage_ = ConvexStage::PointMode;
        }
    } else {
        recomputePointResults();
    }
}

void CanvasWidget::finishArbitraryInput() {
    if (mode_ != Mode::PointInArbitrary) {
        return;
    }

    if (arbitraryStage_ != ArbitraryStage::InputContours) {
        recomputePointResults();
        return;
    }

    std::vector<std::vector<geometry::Point>> validContours;

    for (const auto& contour : arbitraryContours_) {
        if (contour.size() >= 3) {
            validContours.push_back(contour);
        }
    }

    if (validContours.empty()) {
        return;
    }

    arbitraryContours_ = std::move(validContours);
    currentContour_ = -1;
    arbitraryStage_ = ArbitraryStage::PointMode;

    recomputePointResults();
}

void CanvasWidget::markStaleIfOffline() {
    if (!online_) {
        hasOrientation_ = false;
        hasIntersection_ = false;
        resultPieces_.clear();
        hasConvexResult_ = false;
        hasArbitraryResult_ = false;
    }
}

geometry::ConvexBooleanOp CanvasWidget::currentOp() const {
    if (mode_ == Mode::Intersection) {
        return geometry::ConvexBooleanOp::Intersection;
    }

    if (mode_ == Mode::Union) {
        return geometry::ConvexBooleanOp::Union;
    }

    return geometry::ConvexBooleanOp::Difference;
}

void CanvasWidget::mousePressEvent(QMouseEvent* event) {
    if (event->button() != Qt::LeftButton) {
        return;
    }

    const QPointF pos = mousePos(event);

    if (isPolygonOperationMode(mode_)) {
        const OpDrag existing = findOpPoint(pos);

        if (existing.list >= 0) {
            opDragged_ = existing;
            return;
        }

        if (opStage_ == OpStage::InputA) {
            rawA_.push_back(toModel(pos));
            opDragged_.list = 0;
            opDragged_.index = static_cast<int>(rawA_.size() - 1);

            if (online_) {
                recompute();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (opStage_ == OpStage::InputB) {
            rawB_.push_back(toModel(pos));
            opDragged_.list = 1;
            opDragged_.index = static_cast<int>(rawB_.size() - 1);

            if (online_) {
                recompute();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInConvex) {
        const int hit = findConvexPoint(pos);

        if (hit == -2) {
            convexDrag_ = -2;
            return;
        }

        if (hit >= 0) {
            convexDrag_ = hit;
            return;
        }

        if (convexStage_ == ConvexStage::InputVertices) {
            convexRaw_.push_back(toModel(pos));
            convexDrag_ = static_cast<int>(convexRaw_.size()) - 1;

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (convexStage_ == ConvexStage::PointMode) {
            convexQuery_ = toModel(pos);
            hasConvexQuery_ = true;
            convexDrag_ = -2;

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInArbitrary) {
        const ContourDrag hit = findArbitraryPoint(pos);

        if (hit.query) {
            arbitraryDrag_ = hit;
            return;
        }

        if (hit.contour >= 0) {
            arbitraryDrag_ = hit;
            return;
        }

        if (arbitraryStage_ == ArbitraryStage::InputContours) {
            if (arbitraryContours_.empty() ||
                currentContour_ < 0 ||
                currentContour_ >= static_cast<int>(arbitraryContours_.size())) {
                arbitraryContours_.push_back({});
                currentContour_ = static_cast<int>(arbitraryContours_.size()) - 1;
            }

            arbitraryContours_[static_cast<size_t>(currentContour_)].push_back(toModel(pos));

            arbitraryDrag_.contour = currentContour_;
            arbitraryDrag_.index =
                static_cast<int>(
                    arbitraryContours_[static_cast<size_t>(currentContour_)].size() - 1
                );

            arbitraryDrag_.query = false;

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (arbitraryStage_ == ArbitraryStage::PointMode) {
            arbitraryQuery_ = toModel(pos);
            hasArbitraryQuery_ = true;

            arbitraryDrag_ = ContourDrag();
            arbitraryDrag_.query = true;

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    const int index = findPoint(pos);

    if (index >= 0) {
        dragged_ = index;
        return;
    }

    size_t maxPoints = points_.size();

    if (mode_ == Mode::Orientation) {
        maxPoints = 3;
    } else if (mode_ == Mode::SegmentIntersection) {
        maxPoints = 4;
    } else {
        maxPoints = 100000;
    }

    if (points_.size() < maxPoints) {
        points_.push_back(toModel(pos));
        dragged_ = static_cast<int>(points_.size() - 1);

        if (online_) {
            recompute();
        } else {
            markStaleIfOffline();
        }

        update();
    }
}

void CanvasWidget::mouseMoveEvent(QMouseEvent* event) {
    if (isPolygonOperationMode(mode_)) {
        if (opDragged_.list == 0 &&
            opDragged_.index >= 0 &&
            opDragged_.index < static_cast<int>(rawA_.size())) {
            rawA_[static_cast<size_t>(opDragged_.index)] =
                toModel(mousePos(event));

            if (online_) {
                recompute();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (opDragged_.list == 1 &&
                   opDragged_.index >= 0 &&
                   opDragged_.index < static_cast<int>(rawB_.size())) {
            rawB_[static_cast<size_t>(opDragged_.index)] =
                toModel(mousePos(event));

            if (online_) {
                recompute();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInConvex) {
        if (convexDrag_ == -2 && hasConvexQuery_) {
            convexQuery_ = toModel(mousePos(event));

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (convexDrag_ >= 0 &&
                   convexDrag_ < static_cast<int>(convexRaw_.size())) {
            convexRaw_[static_cast<size_t>(convexDrag_)] =
                toModel(mousePos(event));

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInArbitrary) {
        if (arbitraryDrag_.query && hasArbitraryQuery_) {
            arbitraryQuery_ = toModel(mousePos(event));

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        } else if (!arbitraryDrag_.query &&
                   arbitraryDrag_.contour >= 0 &&
                   arbitraryDrag_.contour < static_cast<int>(arbitraryContours_.size()) &&
                   arbitraryDrag_.index >= 0 &&
                   arbitraryDrag_.index <
                       static_cast<int>(
                           arbitraryContours_[static_cast<size_t>(arbitraryDrag_.contour)].size()
                       )) {
            arbitraryContours_[static_cast<size_t>(arbitraryDrag_.contour)]
                              [static_cast<size_t>(arbitraryDrag_.index)] =
                toModel(mousePos(event));

            if (online_) {
                recomputePointResults();
            } else {
                markStaleIfOffline();
            }

            update();
        }

        return;
    }

    if (dragged_ >= 0 &&
        dragged_ < static_cast<int>(points_.size())) {
        points_[static_cast<size_t>(dragged_)] =
            toModel(mousePos(event));

        if (online_) {
            recompute();
        } else {
            markStaleIfOffline();
        }

        update();
    }
}

void CanvasWidget::mouseReleaseEvent(QMouseEvent* event) {
    Q_UNUSED(event);

    if (isPolygonOperationMode(mode_)) {
        if (opDragged_.list >= 0) {
            opDragged_ = OpDrag();

            if (online_) {
                recompute();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInConvex) {
        if (convexDrag_ != -1) {
            convexDrag_ = -1;

            if (online_) {
                recomputePointResults();
            }

            update();
        }

        return;
    }

    if (mode_ == Mode::PointInArbitrary) {
        if (arbitraryDrag_.contour >= 0 || arbitraryDrag_.query) {
            arbitraryDrag_ = ContourDrag();

            if (online_) {
                recomputePointResults();
            }

            update();
        }

        return;
    }

    if (dragged_ >= 0) {
        dragged_ = -1;

        if (online_) {
            recompute();
        }

        update();
    }
}

void CanvasWidget::paintEvent(QPaintEvent*) {
    QPainter painter(this);
    painter.setRenderHint(QPainter::Antialiasing);
    painter.fillRect(rect(), Qt::white);

    auto makeScreenPolygon = [&](const std::vector<geometry::Point>& polygon) {
        QPolygonF result;

        for (const geometry::Point& p : polygon) {
            result << toScreen(p);
        }

        return result;
    };

    if (mode_ == Mode::Orientation) {
        if (points_.size() >= 2) {
            painter.setPen(QPen(Qt::black, 2));
            painter.drawLine(
                toScreen(points_[0]),
                toScreen(points_[1])
            );
        }

        for (size_t i = 0; i < points_.size(); ++i) {
            QColor color = Qt::black;
            QString label = QString::number(static_cast<int>(i));

            if (i == 0) {
                label = "A";
            } else if (i == 1) {
                label = "B";
            } else if (i == 2) {
                label = "P";

                if (hasOrientation_) {
                    if (orientationValue_ == geometry::Orientation::Left) {
                        color = Qt::green;
                    } else if (orientationValue_ == geometry::Orientation::Right) {
                        color = Qt::red;
                    } else {
                        color = Qt::gray;
                    }
                }
            }

            const QPointF p = toScreen(points_[i]);

            painter.setPen(Qt::black);
            painter.setBrush(color);
            painter.drawEllipse(p, 6, 6);
            painter.drawText(p + QPointF(8, -8), label);
        }

        if (hasOrientation_) {
            QString answer;

            if (orientationValue_ == geometry::Orientation::Left) {
                answer = "1 (слева)";
            } else if (orientationValue_ == geometry::Orientation::Right) {
                answer = "-1 (справа)";
            } else {
                answer = "0 (на прямой)";
            }

            painter.setPen(Qt::black);
            painter.drawText(10, 20, "Ответ: " + answer);
        }
    } else if (mode_ == Mode::SegmentIntersection) {
        if (points_.size() >= 2) {
            painter.setPen(QPen(QColor(0, 120, 255), 2));
            painter.drawLine(
                toScreen(points_[0]),
                toScreen(points_[1])
            );
        }

        if (points_.size() >= 4) {
            painter.setPen(QPen(QColor(0, 120, 255), 2));
            painter.drawLine(
                toScreen(points_[2]),
                toScreen(points_[3])
            );
        }

        if (hasIntersection_) {
            if (intersection_.type ==
                geometry::SegmentIntersectionResult::Type::Segment) {
                painter.setPen(
                    QPen(Qt::green, 6, Qt::SolidLine, Qt::RoundCap)
                );

                painter.drawLine(
                    toScreen(intersection_.first),
                    toScreen(intersection_.second)
                );
            } else if (intersection_.type ==
                       geometry::SegmentIntersectionResult::Type::Point) {
                painter.setPen(QPen(Qt::black, 1));
                painter.setBrush(QColor(255, 165, 0));

                painter.drawEllipse(
                    toScreen(intersection_.first),
                    7,
                    7
                );
            }
        }

        for (size_t i = 0; i < points_.size(); ++i) {
            QString label = QString::number(static_cast<int>(i));

            if (i == 0) {
                label = "A";
            } else if (i == 1) {
                label = "B";
            } else if (i == 2) {
                label = "C";
            } else if (i == 3) {
                label = "D";
            }

            const QPointF p = toScreen(points_[i]);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(p, 6, 6);
            painter.drawText(p + QPointF(8, -8), label);
        }

        if (hasIntersection_) {
            QString answer;

            if (intersection_.type ==
                geometry::SegmentIntersectionResult::Type::None) {
                answer = "Пересечения нет";
            } else if (intersection_.type ==
                       geometry::SegmentIntersectionResult::Type::Point) {
                answer = QString("Точка: (%1, %2)")
                             .arg(intersection_.first.x)
                             .arg(intersection_.first.y);
            } else {
                answer = QString("Отрезок: (%1, %2) - (%3, %4)")
                             .arg(intersection_.first.x)
                             .arg(intersection_.first.y)
                             .arg(intersection_.second.x)
                             .arg(intersection_.second.y);
            }

            painter.setPen(Qt::black);
            painter.drawText(10, 20, answer);
        }
    } else if (mode_ == Mode::ConvexHull) {
        if (hull_.size() >= 3) {
            painter.setPen(QPen(Qt::darkGreen, 2));
            painter.setBrush(QColor(144, 238, 144, 90));
            painter.drawPolygon(makeScreenPolygon(hull_));
        } else if (hull_.size() == 2) {
            painter.setPen(QPen(Qt::darkGreen, 2));
            painter.drawLine(
                toScreen(hull_[0]),
                toScreen(hull_[1])
            );
        }

        for (const geometry::Point& point : points_) {
            const QPointF p = toScreen(point);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(p, 5, 5);
        }

        painter.setPen(Qt::black);
        painter.drawText(
            10,
            20,
            QString("Точек: %1. Вершин оболочки: %2.")
                .arg(points_.size())
                .arg(hull_.size())
        );
    } else if (mode_ == Mode::Delaunay) {
        for (size_t i = 0; i < triangles_.size(); ++i) {
            const auto& triangle = triangles_[i];

            QPolygonF screenTriangle;
            screenTriangle << toScreen(triangle[0])
                           << toScreen(triangle[1])
                           << toScreen(triangle[2]);

            const int hue = static_cast<int>((i * 47) % 360);

            painter.setBrush(QColor::fromHsv(hue, 180, 255, 70));
            painter.setPen(QPen(Qt::black, 1));
            painter.drawPolygon(screenTriangle);
        }

        if (showCircles_) {
            painter.setPen(QPen(QColor(150, 150, 150), 1, Qt::DashLine));
            painter.setBrush(Qt::NoBrush);

            for (const auto& triangle : triangles_) {
                geometry::Point center;
                double radius = 0.0;

                if (geometry::circumcircle(
                        triangle[0],
                        triangle[1],
                        triangle[2],
                        center,
                        radius
                    )) {
                    painter.drawEllipse(toScreen(center), radius, radius);
                }
            }
        }

        for (const geometry::Point& point : points_) {
            const QPointF p = toScreen(point);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(p, 5, 5);
        }

        painter.setPen(Qt::black);
        painter.drawText(
            10,
            20,
            QString("Точек: %1. Треугольников: %2.")
                .arg(points_.size())
                .arg(triangles_.size())
        );
    } else if (isPolygonOperationMode(mode_)) {
        if (!resultPieces_.empty()) {
            QPainterPath path;
            path.setFillRule(Qt::WindingFill);

            for (const auto& piece : resultPieces_) {
                QPolygonF polygon = makeScreenPolygon(piece);
                path.addPolygon(polygon);
                path.closeSubpath();
            }

            QColor fillColor;

            if (mode_ == Mode::Intersection) {
                fillColor = QColor(255, 165, 0);
            } else if (mode_ == Mode::Union) {
                fillColor = QColor(120, 220, 120);
            } else {
                fillColor = QColor(255, 140, 140);
            }

            painter.setPen(Qt::NoPen);
            painter.fillPath(path, fillColor);
        }

        auto drawPolygonOutline = [&](
            const std::vector<geometry::Point>& polygon,
            QColor color
        ) {
            if (polygon.size() >= 3) {
                painter.setPen(QPen(color, 2));
                painter.setBrush(Qt::NoBrush);
                painter.drawPolygon(makeScreenPolygon(polygon));
            } else if (polygon.size() == 2) {
                painter.setPen(QPen(color, 2));
                painter.drawLine(
                    toScreen(polygon[0]),
                    toScreen(polygon[1])
                );
            }
        };

        drawPolygonOutline(hullA_, QColor(0, 120, 255));
        drawPolygonOutline(hullB_, QColor(220, 60, 60));

        for (const geometry::Point& p : rawA_) {
            const QPointF sp = toScreen(p);

            painter.setPen(Qt::black);
            painter.setBrush(QColor(0, 120, 255));
            painter.drawEllipse(sp, 5, 5);
        }

        for (const geometry::Point& p : rawB_) {
            const QPointF sp = toScreen(p);

            painter.setPen(Qt::black);
            painter.setBrush(QColor(220, 60, 60));
            painter.drawEllipse(sp, 5, 5);
        }

        QString opName;

        if (mode_ == Mode::Intersection) {
            opName = "Пересечение";
        } else if (mode_ == Mode::Union) {
            opName = "Объединение";
        } else {
            opName = "Разность";
        }

        QString status;

        if (opStage_ == OpStage::InputA) {
            status = opName +
                     ": кликайте точки многоугольника A, затем нажмите «Рассчитать».";
        } else if (opStage_ == OpStage::InputB) {
            status = opName +
                     ": A задан. Кликайте точки B, затем нажмите «Рассчитать».";
        } else {
            if (resultPieces_.empty()) {
                status = opName + ": результат пуст.";
            } else {
                status = opName +
                         ": результат готов. Кусков результата: " +
                         QString::number(resultPieces_.size()) + ".";
            }
        }

        painter.setPen(Qt::black);
        painter.drawText(10, 20, status);
    } else if (mode_ == Mode::PointInConvex) {
        if (convexPoly_.size() >= 3) {
            painter.setPen(QPen(QColor(0, 120, 255), 2));
            painter.setBrush(QColor(0, 120, 255, 50));
            painter.drawPolygon(makeScreenPolygon(convexPoly_));
        }

        for (const geometry::Point& p : convexRaw_) {
            const QPointF sp = toScreen(p);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(sp, 5, 5);
        }

        if (hasConvexQuery_) {
            QColor color = Qt::black;

            if (hasConvexResult_) {
                if (convexResult_ == geometry::PointInConvexResult::Inside) {
                    color = Qt::green;
                } else if (convexResult_ == geometry::PointInConvexResult::Outside) {
                    color = Qt::red;
                } else {
                    color = QColor(255, 140, 0);
                }
            }

            const QPointF sp = toScreen(convexQuery_);

            painter.setPen(Qt::black);
            painter.setBrush(color);
            painter.drawEllipse(sp, 7, 7);
        }

        QString status;

        if (convexStage_ == ConvexStage::InputVertices) {
            status = "Кликайте вершины выпуклого многоугольника, затем нажмите «Рассчитать».";
        } else {
            if (!hasConvexResult_) {
                status = "Кликните, чтобы поставить точку P.";
            } else {
                if (convexResult_ == geometry::PointInConvexResult::Inside) {
                    status = "P внутри многоугольника.";
                } else if (convexResult_ == geometry::PointInConvexResult::Outside) {
                    status = "P снаружи многоугольника.";
                } else {
                    status = "P на границе многоугольника.";
                }
            }
        }

        painter.setPen(Qt::black);
        painter.drawText(10, 20, status);
    } else if (mode_ == Mode::PointInArbitrary) {
        QPainterPath path;
        path.setFillRule(Qt::OddEvenFill);

        for (const auto& contour : arbitraryContours_) {
            if (contour.size() >= 3) {
                QPolygonF polygon = makeScreenPolygon(contour);
                path.addPolygon(polygon);
                path.closeSubpath();
            }
        }

        painter.setPen(Qt::NoPen);
        painter.fillPath(path, QColor(180, 120, 255, 70));

        for (const auto& contour : arbitraryContours_) {
            if (contour.size() >= 3) {
                painter.setPen(QPen(QColor(120, 60, 220), 2));
                painter.setBrush(Qt::NoBrush);
                painter.drawPolygon(makeScreenPolygon(contour));
            } else if (contour.size() == 2) {
                painter.setPen(QPen(QColor(120, 60, 220), 2));
                painter.drawLine(
                    toScreen(contour[0]),
                    toScreen(contour[1])
                );
            }

            for (const geometry::Point& p : contour) {
                const QPointF sp = toScreen(p);

                painter.setPen(Qt::black);
                painter.setBrush(QColor(120, 60, 220));
                painter.drawEllipse(sp, 5, 5);
            }
        }

        if (hasArbitraryQuery_) {
            QColor color = Qt::black;

            if (hasArbitraryResult_) {
                if (arbitraryResult_ == geometry::PointInPolygonResult::Inside) {
                    color = Qt::green;
                } else if (arbitraryResult_ == geometry::PointInPolygonResult::Outside) {
                    color = Qt::red;
                } else {
                    color = QColor(255, 140, 0);
                }
            }

            const QPointF sp = toScreen(arbitraryQuery_);

            painter.setPen(Qt::black);
            painter.setBrush(color);
            painter.drawEllipse(sp, 7, 7);
        }

        QString status;

        if (arbitraryStage_ == ArbitraryStage::InputContours) {
            status =
                "Кликайте точки контура. «+ контур» добавляет дырку. "
                "«Рассчитать» завершает ввод и ставит точку P.";
        } else {
            if (!hasArbitraryResult_) {
                status = "Кликните, чтобы поставить точку P.";
            } else {
                if (arbitraryResult_ == geometry::PointInPolygonResult::Inside) {
                    status = "P внутри многоугольника.";
                } else if (arbitraryResult_ == geometry::PointInPolygonResult::Outside) {
                    status = "P снаружи многоугольника.";
                } else {
                    status = "P на границе многоугольника.";
                }
            }
        }

        painter.setPen(Qt::black);
        painter.drawText(10, 20, status);
    } else if (mode_ == Mode::Bezier) {
        if (points_.size() >= 2) {
            QPolygonF controlPolygon;

            for (const geometry::Point& p : points_) {
                controlPolygon << toScreen(p);
            }

            painter.setPen(QPen(Qt::gray, 1, Qt::DashLine));
            painter.setBrush(Qt::NoBrush);
            painter.drawPolyline(controlPolygon);
        }

        auto drawCurve = [&](
            const std::vector<geometry::Point>& controls,
            QColor color
        ) {
            if (controls.size() < 2) {
                return;
            }

            const std::vector<geometry::Point> samples =
                geometry::sampleBezier(controls, 80);

            QPolygonF screenCurve;

            for (const geometry::Point& p : samples) {
                screenCurve << toScreen(p);
            }

            painter.setPen(QPen(color, 3));
            painter.setBrush(Qt::NoBrush);
            painter.drawPolyline(screenCurve);
        };

        if (points_.size() >= 3) {
            std::vector<geometry::Point> quadratic(
                points_.begin(),
                points_.begin() + 3
            );

            drawCurve(quadratic, QColor(220, 0, 0));
        }

        if (points_.size() >= 4) {
            std::vector<geometry::Point> cubic(
                points_.begin(),
                points_.begin() + 4
            );

            drawCurve(cubic, QColor(0, 0, 220));
        }

        if (points_.size() >= 2) {
            drawCurve(points_, QColor(0, 140, 0));
        }

        if (points_.size() >= 2) {
            const auto levels = geometry::deCasteljauLevels(points_, t_);

            painter.setPen(QPen(QColor(120, 120, 120), 1));
            painter.setBrush(Qt::NoBrush);

            for (const auto& level : levels) {
                if (level.size() >= 2) {
                    QPolygonF line;

                    for (const geometry::Point& p : level) {
                        line << toScreen(p);
                    }

                    painter.drawPolyline(line);
                }

                for (const geometry::Point& p : level) {
                    painter.drawEllipse(toScreen(p), 3, 3);
                }
            }

            if (!levels.empty() && !levels.back().empty()) {
                const QPointF curvePoint = toScreen(levels.back().front());

                painter.setPen(Qt::black);
                painter.setBrush(Qt::black);
                painter.drawEllipse(curvePoint, 6, 6);
            }
        }

        for (const geometry::Point& p : points_) {
            const QPointF sp = toScreen(p);

            painter.setPen(Qt::black);
            painter.setBrush(Qt::black);
            painter.drawEllipse(sp, 5, 5);
        }

        painter.setPen(Qt::black);
        painter.drawText(
            10,
            20,
            QString("Точек: %1. t = %2.")
                .arg(points_.size())
                .arg(t_, 0, 'f', 3)
        );
    }
}
EOF

# -------------------------------------------------------------------
# MainWindow.h
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/MainWindow.h <<'EOF'
#pragma once

#include <QMainWindow>

class CanvasWidget;
class ExactOrientationWidget;
class QStackedWidget;

class MainWindow : public QMainWindow {
    Q_OBJECT

public:
    MainWindow();

private:
    CanvasWidget* canvas_ = nullptr;
    ExactOrientationWidget* exactWidget_ = nullptr;
    QStackedWidget* stack_ = nullptr;
};
EOF

# -------------------------------------------------------------------
# MainWindow.cpp
# -------------------------------------------------------------------

cat > src/apps/GeometryWorkbench/MainWindow.cpp <<'EOF'
#include "MainWindow.h"

#include "CanvasWidget.h"
#include "ExactOrientationWidget.h"

#include <QCheckBox>
#include <QComboBox>
#include <QHBoxLayout>
#include <QLabel>
#include <QPushButton>
#include <QSlider>
#include <QStackedWidget>
#include <QVBoxLayout>
#include <QWidget>

MainWindow::MainWindow() {
    canvas_ = new CanvasWidget(this);
    exactWidget_ = new ExactOrientationWidget(this);

    stack_ = new QStackedWidget;
    stack_->addWidget(canvas_);
    stack_->addWidget(exactWidget_);

    auto modeBox = new QComboBox;

    modeBox->addItem("Предикат поворота");
    modeBox->addItem("Пересечение отрезков");
    modeBox->addItem("Выпуклая оболочка");
    modeBox->addItem("Триангуляция Делоне");
    modeBox->addItem("Пересечение выпуклых");
    modeBox->addItem("Объединение выпуклых");
    modeBox->addItem("Разность выпуклых");
    modeBox->addItem("Точный предикат (длинная арифметика)");
    modeBox->addItem("Точка в выпуклом многоугольнике");
    modeBox->addItem("Точка в произвольном многоугольнике");
    modeBox->addItem("Кривые Безье");

    auto onlineCheckBox = new QCheckBox("Онлайн-пересчет");
    onlineCheckBox->setChecked(true);

    auto circlesCheckBox = new QCheckBox("Окружности");
    circlesCheckBox->setChecked(true);
    circlesCheckBox->setVisible(false);

    auto addContourButton = new QPushButton("+ контур");
    addContourButton->setVisible(false);

    auto calculateButton = new QPushButton("Рассчитать");
    auto clearButton = new QPushButton("Очистить");

    auto tLabel = new QLabel("t");
    tLabel->setVisible(false);

    auto tSlider = new QSlider(Qt::Horizontal);
    tSlider->setRange(0, 1000);
    tSlider->setValue(500);
    tSlider->setVisible(false);

    auto toolbarLayout = new QHBoxLayout;

    toolbarLayout->addWidget(modeBox);
    toolbarLayout->addWidget(onlineCheckBox);
    toolbarLayout->addWidget(circlesCheckBox);
    toolbarLayout->addWidget(addContourButton);
    toolbarLayout->addWidget(tLabel);
    toolbarLayout->addWidget(tSlider);
    toolbarLayout->addWidget(calculateButton);
    toolbarLayout->addWidget(clearButton);
    toolbarLayout->addStretch();

    auto centralWidget = new QWidget;
    auto mainLayout = new QVBoxLayout(centralWidget);

    mainLayout->addLayout(toolbarLayout);
    mainLayout->addWidget(stack_);

    setCentralWidget(centralWidget);

    auto updateControls = [&](int index) {
        const bool exactMode = (index == 7);

        onlineCheckBox->setVisible(!exactMode);
        clearButton->setVisible(!exactMode);
        calculateButton->setVisible(!exactMode);

        circlesCheckBox->setVisible(index == 3);
        addContourButton->setVisible(index == 9);

        tLabel->setVisible(index == 10);
        tSlider->setVisible(index == 10);

        if (index == 8) {
            calculateButton->setText("Замкнуть оболочку");
        } else if (index == 9) {
            calculateButton->setText("Готово");
        } else {
            calculateButton->setText("Рассчитать");
        }
    };

    connect(
        modeBox,
        QOverload<int>::of(&QComboBox::currentIndexChanged),
        this,
        [this, circlesCheckBox, updateControls](int index) {
            if (index == 7) {
                stack_->setCurrentWidget(exactWidget_);
            } else {
                stack_->setCurrentWidget(canvas_);

                CanvasWidget::Mode mode = CanvasWidget::Mode::Orientation;

                if (index == 0) {
                    mode = CanvasWidget::Mode::Orientation;
                } else if (index == 1) {
                    mode = CanvasWidget::Mode::SegmentIntersection;
                } else if (index == 2) {
                    mode = CanvasWidget::Mode::ConvexHull;
                } else if (index == 3) {
                    mode = CanvasWidget::Mode::Delaunay;
                } else if (index == 4) {
                    mode = CanvasWidget::Mode::Intersection;
                } else if (index == 5) {
                    mode = CanvasWidget::Mode::Union;
                } else if (index == 6) {
                    mode = CanvasWidget::Mode::Difference;
                } else if (index == 8) {
                    mode = CanvasWidget::Mode::PointInConvex;
                } else if (index == 9) {
                    mode = CanvasWidget::Mode::PointInArbitrary;
                } else if (index == 10) {
                    mode = CanvasWidget::Mode::Bezier;
                }

                canvas_->setMode(mode);
            }

            updateControls(index);
        }
    );

    connect(
        onlineCheckBox,
        &QCheckBox::toggled,
        canvas_,
        &CanvasWidget::setOnline
    );

    connect(
        circlesCheckBox,
        &QCheckBox::toggled,
        canvas_,
        &CanvasWidget::setShowCircles
    );

    connect(
        addContourButton,
        &QPushButton::clicked,
        canvas_,
        &CanvasWidget::addContour
    );

    connect(
        calculateButton,
        &QPushButton::clicked,
        canvas_,
        &CanvasWidget::calculate
    );

    connect(
        clearButton,
        &QPushButton::clicked,
        canvas_,
        &CanvasWidget::clear
    );

    connect(
        tSlider,
        &QSlider::valueChanged,
        this,
        [this](int value) {
            canvas_->setT(static_cast<double>(value) / 1000.0);
        }
    );

    updateControls(0);

    resize(1200, 800);
}
EOF

# -------------------------------------------------------------------
# CMakeLists.txt
# -------------------------------------------------------------------

cat > CMakeLists.txt <<'EOF'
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
EOF

echo "Done."
echo ""
echo "Next steps:"
echo "  1. Open CMakeLists.txt in Qt Creator or run:"
echo "       cmake -B build"
echo "       cmake --build build"
echo "  2. In Qt Creator: Build -> Run CMake, then Build -> Rebuild All."
