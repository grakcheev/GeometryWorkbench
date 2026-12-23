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

    auto updateControls =
        [
            onlineCheckBox,
            calculateButton,
            clearButton,
            circlesCheckBox,
            addContourButton,
            tLabel,
            tSlider
    ](int index) {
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
