# Test Engine Lab: Rust (JUnit-XML import)

A hands-on lab that takes a plain Rust test suite and wires it into **Buildkite
Test Engine**. Rust has a native collector (which uploads JSON), but this lab
uses the simpler, framework-agnostic **JUnit-XML import path**: you *run* the
tests with [`cargo-nextest`](https://nexte.st/) to produce a `junit.xml` report,
then *upload* that report to the Test Engine analytics API with `curl`. By the
end you'll have real test analytics — timings, pass/fail history, and flaky-test
detection — flowing into a Test Engine suite.

**Time:** ~15 minutes · **Level:** beginner · **Agent:** any Linux agent with Docker (`queue: aws`)

> **Native collector vs JUnit import.** The Buildkite
> [`test-collector-rust`](https://github.com/buildkite/test-collector-rust) crate
> streams JSON results directly (with span detail). This lab instead takes the
> universal route: emit a standard JUnit XML report and POST it. Trade-off:
> JUnit reports carry pass/fail/duration but **no span detail**, so a few
> span-dependent Test Engine features aren't available on this path. The upside
> is that it works for *any* tool that can write JUnit XML.

---

## What's in this repo

```
te-rust-demo/
├── src/lib.rs                 # trivial code under test + 5 passing unit tests
├── tests/flaky_lab.rs         # opt-in flaky test for the stretch lab
├── Cargo.toml
├── .config/nextest.toml       # makes nextest emit junit.xml (ci profile)
├── .gitignore
└── .buildkite/
    ├── pipeline.yml           # runs tests in rust:1-slim, uploads junit.xml
    └── steps/run.sh           # nextest + curl upload (the Test Engine wiring)
```

The Test-Engine-specific parts are `.config/nextest.toml` and
`.buildkite/steps/run.sh`:

```sh
cargo nextest run --profile ci                 # writes target/nextest/ci/junit.xml
curl -X POST ... -F "data=@target/nextest/ci/junit.xml" -F "format=junit" \
  https://analytics-api.buildkite.com/v1/uploads   # upload it
```

Everything else is a normal Cargo crate.

---

## Lab steps

### 1. Create a Test Engine suite and grab its token

1. In Buildkite, go to **Test Engine → New suite**.
2. Name it `rust-demo`. For **framework**, choose **JUnit** (this is the import path).
3. Copy the **API token** it shows you — this is your Test Engine upload token.

### 2. Make the token available to the pipeline (as a Buildkite secret)

This repo uses **Buildkite secrets** — the token is stored encrypted in the
cluster and pulled at job start, never committed and never a plain env var.

1. Create a cluster secret holding the suite token. Its key **cannot** start with
   `BUILDKITE`/`BK`, so we call it `RUST_ANALYTICS_TOKEN`:

   ```bash
   curl -H "Authorization: Bearer $TOKEN" \
     -X POST "https://api.buildkite.com/v2/organizations/tam-sandbox/clusters/<CLUSTER_ID>/secrets" \
     -H "Content-Type: application/json" \
     -d '{
       "key": "RUST_ANALYTICS_TOKEN",
       "value": "<the suite api_token from step 1>",
       "policy": "- pipeline_slug: te-rust-demo"
     }'
   ```
   (Or create it in the UI: **Cluster → Secrets → New secret**.)

2. The pipeline declares `secrets: [RUST_ANALYTICS_TOKEN]`, which injects it as a
   job env var. `run.sh` re-exports it to the name the upload API expects
   (`BUILDKITE_ANALYTICS_TOKEN`):

   ```sh
   export BUILDKITE_ANALYTICS_TOKEN="${RUST_ANALYTICS_TOKEN:-}"
   ```

   The `policy` scopes the secret to this pipeline only, and Buildkite redacts the
   value from build logs automatically.

   > ⚠️ **Gotcha — use `$$`, not `$`.** `buildkite-agent pipeline upload`
   > interpolates `$VARIABLE` at **upload time**, which is *before* the secret is
   > injected at runtime — so `$RUST_ANALYTICS_TOKEN` would expand to an empty
   > string and silently upload nothing. In `pipeline.yml` we escape it as
   > `$$RUST_ANALYTICS_TOKEN` so a literal `$` passes through and the shell
   > expands it at **runtime** inside the container where the secret exists.
   >
   > The actual upload command lives in a committed **script file**
   > (`run.sh`), and **script contents are not interpolated at upload time** —
   > so inside `run.sh` plain single-`$` variables are perfectly safe.

### 3. Push this repo and create the pipeline

```sh
# from inside te-rust-demo/
git init && git add . && git commit -m "Rust + Test Engine demo"
git remote add origin git@github.com:buildkite-TAMs/te-rust-demo.git
git push -u origin main
```

Create a pipeline pointing at the repo (the `.buildkite/pipeline.yml` is picked
up automatically).

### 4. Run a build

Trigger a build on `main`. Watch the `:rust: Rust → Test Engine (JUnit import)` step:

```
--- :rust: Installing cargo-nextest
--- :rust: Running tests -> junit.xml (nextest ci profile)
    PASS [   0.0xs] calculator test_add
    ... (5 tests)
--- :buildkite: Uploading target/nextest/ci/junit.xml to Test Engine
```

### ✅ Checkpoint

- The build is **green** (5 tests, 0 failures).
- In **Test Engine → rust-demo** you see a **run** for this build, with all 5
  tests, their durations, and the branch/commit/build attached.

If the run appears but has no branch/commit, the CI env isn't reaching the
uploader — check that `propagate-environment: true` is set so the
`BUILDKITE_*` vars are present inside the container for the `run_env[*]` fields.

---

## Stretch lab: flaky-test detection

Test Engine spots tests that pass and fail without code changes. Let's create one.

1. Turn on the flaky test by setting an env var on the pipeline (or the build):

   ```
   RUN_FLAKY_LAB=true
   ```

   `tests/flaky_lab.rs`'s `flaky_lab` test is a no-op by default; when enabled it
   fails ~30% of the time on purpose.

2. Trigger the build **6–10 times** on `main` (Buildkite → **New Build**, or use
   a scheduled build). Some pass, some fail.

3. Open **Test Engine → rust-demo → Flaky tests**. After a few mixed runs the
   `flaky_lab` test is flagged **flaky**, with its reliability percentage and
   run history.

### 🎯 Stretch challenge

Add **upload-level tags** to slice results by team or environment. In `run.sh`,
add extra `-F` fields to the curl call:

```sh
  -F "tags[team]=platform" \
  -F "tags[language]=rust" \
```

Re-run and confirm you can filter by the tag in Test Engine.

---

## What you learned

- For the framework-agnostic route, Test Engine ingests a standard **JUnit XML**
  report via a single `curl` POST to
  `https://analytics-api.buildkite.com/v1/uploads`.
- `cargo-nextest` emits JUnit natively via a profile in `.config/nextest.toml` —
  no source changes to your tests.
- Results are attributed to a build via the **Buildkite CI environment**
  (`run_env[*]`), which is why `propagate-environment` matters inside Docker.
- Flaky detection needs **multiple runs** of the same test to build history.

**Talking point for customers:** the JUnit import path is the universal
fallback — *any* language or tool that can emit a JUnit report (nearly all of
them) can feed Test Engine with one extra `curl`, no code rewrite. It's also
additive and low-risk: the upload is the last step, so a token misconfiguration
just skips the upload rather than breaking the build.
