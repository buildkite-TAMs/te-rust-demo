//! OPT-IN flaky integration test for the stretch lab. It is ignored unless the
//! RUN_FLAKY_LAB env var is set, so normal builds stay green and deterministic.
//! When enabled it fails ~30% of the time on purpose, with no code change —
//! exactly the signal Test Engine's flaky-test detection is designed to catch.

use std::time::{SystemTime, UNIX_EPOCH};

#[test]
fn flaky_lab() {
    if std::env::var("RUN_FLAKY_LAB").is_err() {
        // Disabled by default. Set RUN_FLAKY_LAB=true to enable the flaky lab.
        return;
    }

    // Cheap, dependency-free pseudo-randomness: use sub-second nanos.
    let nanos = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap()
        .subsec_nanos();

    // Fail roughly 30% of the time.
    assert!(
        nanos % 10 >= 3,
        "flaky failure: this test sometimes passes and sometimes fails"
    );
}
