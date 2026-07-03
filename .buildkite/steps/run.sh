#!/usr/bin/env bash
# Rust + Buildkite Test Engine demo — JUnit-XML import path.
#
# The buildkite native Rust collector uploads JSON; here we take the simpler,
# framework-agnostic JUnit-XML route instead. cargo-nextest can emit a JUnit XML
# report, which we then UPLOAD to the Test Engine analytics API with curl.
#
# This runs as a committed script (not inline in pipeline.yml) on purpose:
# `buildkite-agent pipeline upload` does NOT interpolate script file contents,
# so plain single-$ variables are safe here. (In pipeline.yml we must escape the
# secret as $$ — see the note in pipeline.yml.)
set -euo pipefail

# The Test Engine suite token arrives as a cluster secret named
# RUST_ANALYTICS_TOKEN. The upload API expects it as BUILDKITE_ANALYTICS_TOKEN.
export BUILDKITE_ANALYTICS_TOKEN="${RUST_ANALYTICS_TOKEN:-}"

# rust:1-slim ships without curl; install it (needed to fetch nextest + upload).
if ! command -v curl >/dev/null 2>&1; then
  echo "--- :package: Installing curl"
  apt-get update -qq && apt-get install -y -qq --no-install-recommends curl >/dev/null
fi

echo "--- :rust: Installing cargo-nextest"
# Fast prebuilt binary install — no compile needed.
curl -LsSf https://get.nexte.st/latest/linux | tar zxf - -C "${CARGO_HOME:-$HOME/.cargo}/bin"

echo "--- :rust: Running tests -> junit.xml (nextest ci profile)"
# The "ci" profile (in .config/nextest.toml) makes nextest write a JUnit report
# to target/nextest/ci/junit.xml. Everything else is a normal `cargo test` run.
cargo nextest run --profile ci

JUNIT="target/nextest/ci/junit.xml"

if [[ -z "${BUILDKITE_ANALYTICS_TOKEN}" ]]; then
  echo "^^^ +++"
  echo "RUST_ANALYTICS_TOKEN is empty — skipping upload. (Set the cluster secret to enable.)"
  exit 0
fi

echo "--- :buildkite: Uploading ${JUNIT} to Test Engine"
# Endpoint + fields per docs/test-engine/test-collection/importing-junit-xml.
# run_env attaches the run to this Buildkite build.
curl \
  -X POST \
  --fail-with-body \
  -H "Authorization: Token token=\"${BUILDKITE_ANALYTICS_TOKEN}\"" \
  -F "data=@${JUNIT}" \
  -F "format=junit" \
  -F "run_env[CI]=buildkite" \
  -F "run_env[key]=${BUILDKITE_BUILD_ID}" \
  -F "run_env[number]=${BUILDKITE_BUILD_NUMBER}" \
  -F "run_env[job_id]=${BUILDKITE_JOB_ID}" \
  -F "run_env[branch]=${BUILDKITE_BRANCH}" \
  -F "run_env[commit_sha]=${BUILDKITE_COMMIT}" \
  -F "run_env[message]=${BUILDKITE_MESSAGE}" \
  -F "run_env[url]=${BUILDKITE_BUILD_URL}" \
  https://analytics-api.buildkite.com/v1/uploads
