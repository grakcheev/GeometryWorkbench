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
