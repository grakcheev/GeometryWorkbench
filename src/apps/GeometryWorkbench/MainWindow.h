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
