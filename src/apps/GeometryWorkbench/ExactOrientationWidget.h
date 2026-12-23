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
