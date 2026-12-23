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
