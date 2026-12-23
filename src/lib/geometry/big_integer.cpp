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
