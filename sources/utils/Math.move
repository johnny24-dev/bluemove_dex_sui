// Math implementation for number manipulation.
module bluemove_dex::math {
    /// babylonian method (https://en.wikipedia.org/wiki/Methods_of_computing_square_roots#Babylonian_method)
    ///
    ///

    // Errors codes.

    /// When trying to divide by zero.
    const ERR_DIVIDE_BY_ZERO: u64 = 2000;
    /// When overflow u64
    const ERR_OVERFLOW_U64: u64 = 2001;

    // Constants.

    /// Maximum of u64 number.
    const MAX_U64: u128 = 18446744073709551615;

    const MAX_U128: u128 = 340282366920938463463374607431768211455;

    /// Adds two u128 and makes overflow possible.
    public fun overflow_add(a: u128, b: u128): u128 {
        let r = MAX_U128 - b;
        if (r < a) {
            return a - r - 1
        };
        r = MAX_U128 - a;
        if (r < b) {
            return b - r - 1
        };

        a + b
    }

    /// Implements: `x` * `y` / `z`.
    public fun mul_div(x: u64, y: u64, z: u64): u64 {
        assert!(z != 0, ERR_DIVIDE_BY_ZERO);
        let r = (x as u128) * (y as u128) / (z as u128);
        (r as u64)
    }

    /// Implements: `x` * `y` / `z`.
    public fun mul_div_u128(x: u128, y: u128, z: u128): u64 {
        assert!(z != 0, ERR_DIVIDE_BY_ZERO);
        let r = x * y / z;
        (r as u64)
    }

    /// Multiple two u64 and get u128, e.g. ((`x` * `y`) as u128).
    public fun mul_to_u128(x: u64, y: u64): u128 {
        (x as u128) * (y as u128)
    }

    /// Returns 10^degree.
    public fun pow_10(degree: u8): u64 {
        let res = 1;
        let i = 0;
        while ({
            spec {
                invariant res == spec_pow(10, i);
                invariant 0 <= i && i <= degree;
            };
            i < degree
        }) {
            res = res * 10;
            i = i + 1;
        };
        res
    }

    public fun min_u64(a: u64, b: u64): u64 {
        if (a < b) a else b
    }

    /// Implements: (`x` * `y` - 1) / `z` + 1.
    /// Rounds up return value
    public fun mul_div_up_u128(x: u128, y: u128, z: u128): u64 {
        assert!(z != 0, ERR_DIVIDE_BY_ZERO);
        let r = (x * y - 1) / z + 1;
        assert!(r <= MAX_U64, ERR_OVERFLOW_U64);
        (r as u64)
    }
    spec mul_div_up_u128 {
        aborts_if z == 0 with ERR_DIVIDE_BY_ZERO;
        aborts_if x * y - 1 > MAX_U128;
        aborts_if (x * y - 1) / z + 1 > MAX_U64;
        ensures result == (x * y - 1) / z + 1;
    }


    public fun sqrt(y: u128): u128 {
        if (y < 4) {
            if (y == 0) {
                0u128
            } else {
                1u128
            }
        } else {
            let z = y;
            let x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            };
            z
        }
    }

    /// Get square root of `y`.
    /// Babylonian method (https://en.wikipedia.org/wiki/Methods_of_computing_square_roots#Babylonian_method)
    public fun sqrt_u64(y: u128): u64 {
        if (y < 4) {
            if (y == 0) {
                0u64
            } else {
                1u64
            }
        } else {
            let z = y;
            let x = y / 2 + 1;
            while (x < z) {
                z = x;
                x = (y / x + x) / 2;
            };
            (z as u64)
        }
    }

    public fun min(a: u128, b: u128): u128 {
        if (a > b) b else a
    }

    public fun max_u64(a: u64, b: u64): u64 {
        if (a < b) b else a
    }

    public fun max(a: u128, b: u128): u128 {
        if (a < b) b else a
    }

    public fun pow(base: u128, exp: u8): u128 {
        let result = 1u128;
        loop {
            if (exp & 1 == 1) { result = result * base; };
            exp = exp >> 1;
            base = base * base;
            if (exp == 0u8) { break };
        };
        result
    }

    // ================ Tests ================
    #[test]
    public fun sqrt_works() {
        assert!(sqrt(4) == 2, 0);
    }
    #[test]
    public fun max_works() {
        assert!(max(4, 12) == 12, 0);
    }

    #[test]
    public fun pow_works() {
        assert!(pow(10, 8) == 100000000, 0);
        assert!(pow(9, 2) == 81, 0);
        assert!(pow(9, 0) == 1, 0);
        assert!(pow(1, 100) == 1, 0);
    }
}
