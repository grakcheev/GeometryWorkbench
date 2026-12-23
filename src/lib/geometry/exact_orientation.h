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
