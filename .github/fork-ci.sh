#!/usr/bin/env bash
# Runs what .github/fork-ci.env asks for. Every check runs; the job fails if any failed.
#   PACKAGES  cargo packages to clippy and test (space-separated)
#   FILTER    nextest filter arguments, e.g. `symmetry` or `-E 'test(/opacity/)'`; empty runs all
#   CHECKS    any of: fmt clippy test layers wasm panel-commands lint-full warm
set -uo pipefail

PACKAGES="" FILTER="" CHECKS="fmt clippy test"
[[ -f .github/fork-ci.env ]] && source .github/fork-ci.env

pkg_args=()
for p in $PACKAGES; do pkg_args+=(-p "$p"); done

failed=()
step() {
  local name=$1; shift
  echo "::group::$name"
  local t=$SECONDS
  "$@"
  local rc=$?
  echo "::endgroup::"
  if [[ $rc -ne 0 ]]; then
    failed+=("$name")
    echo "::error::$name failed (exit $rc)"
  fi
  echo "$name: exit $rc in $((SECONDS - t))s" | tee -a "$GITHUB_STEP_SUMMARY"
}

need_packages() {
  if [[ ${#pkg_args[@]} -eq 0 ]]; then
    echo "::error::CHECKS has $1 but PACKAGES is empty"
    return 1
  fi
}

for c in $CHECKS; do
  case $c in
    fmt) step fmt cargo fmt --all --check ;;
    clippy) need_packages clippy && step clippy cargo clippy --locked "${pkg_args[@]}" --all-targets --keep-going -- -D warnings ;;
    test) need_packages test && eval "step test cargo nextest run --locked --no-fail-fast ${pkg_args[*]} $FILTER" ;;
    layers) step layers cargo xtask layers ;;
    wasm) step wasm cargo xtask wasm ;;
    panel-commands) step panel-commands cargo xtask panel-commands ;;
    lint-full) step lint-full cargo xtask ci lint ;;
    warm) step warm cargo nextest run --locked --workspace --exclude photocraft-web --no-run ;;
    *) echo "::error::unknown check $c"; failed+=("$c") ;;
  esac
done

if [[ ${#failed[@]} -gt 0 ]]; then
  echo "failed: ${failed[*]}" | tee -a "$GITHUB_STEP_SUMMARY"
  exit 1
fi
echo "all passed: $CHECKS" | tee -a "$GITHUB_STEP_SUMMARY"
