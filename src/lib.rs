//! A trivial calculator crate used as the "code under test" for the Buildkite
//! Test Engine Rust lab. Nothing here is interesting — the point is the tests
//! and how their results get into Test Engine via the JUnit-XML import path.

/// Returns the sum of `a` and `b`.
pub fn add(a: i64, b: i64) -> i64 {
    a + b
}

/// Returns `a` minus `b`.
pub fn subtract(a: i64, b: i64) -> i64 {
    a - b
}

/// Returns the product of `a` and `b`.
pub fn multiply(a: i64, b: i64) -> i64 {
    a * b
}

/// Returns `a` divided by `b`, or an error string if `b` is zero.
pub fn divide(a: i64, b: i64) -> Result<i64, String> {
    if b == 0 {
        return Err("division by zero".to_string());
    }
    Ok(a / b)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_add() {
        assert_eq!(add(2, 3), 5);
    }

    #[test]
    fn test_subtract() {
        assert_eq!(subtract(10, 4), 6);
    }

    #[test]
    fn test_multiply() {
        assert_eq!(multiply(6, 7), 42);
    }

    #[test]
    fn test_divide() {
        assert_eq!(divide(20, 5), Ok(4));
    }

    #[test]
    fn test_divide_by_zero() {
        assert!(divide(1, 0).is_err());
    }
}
