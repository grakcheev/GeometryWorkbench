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
