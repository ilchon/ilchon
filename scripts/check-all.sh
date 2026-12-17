#!/usr/bin/env bash
# `pnpm check`: runs the no-network checks, prints the time each step took, stops at the
# first failure with that step's exit code. The step list below is the only place that names them.
# Fast checks come first so a failure shows up early; the slow ones (boot, guard, engine) come last.
# Local: pnpm check. CI runs the Dart and Flutter entries in separate jobs.
case "${1:-}" in
  ""|--node-only) ;;
  *) echo 'usage: check-all.sh [--node-only]' >&2; exit 64 ;;
esac
set -uo pipefail
cd "$(dirname "$0")/.."

STEPS=(
  typecheck
  check:lint
  check:match
  check:currency
  check:storage
  check:seed
  check:list
  check:bolt11
  check:relays
  check:nostr-profile
  check:kv
  check:signer
  check:records
  check:history
  check:e2e-waits
  check:i18n
  check:i18n-table
  check:inbox
  check:trade
  check:lnurl
  check:onchain
  check:vectors
  check:support-log
  check:csp
  check:a11y
  check:tokens
  check:dart
  check:flutter
)

# The three suites use process-local stores and transports. Preserve scenario
# order inside each suite and respect the worker budget on shared machines.
slow=(check:boot check:guard check:engine)
if [ "${ILCHON_TEST_WORKERS:-1}" -ge "${#slow[@]}" ]; then
  # A regex selector alone would silently ignore a missing script.
  node -e '
    const {scripts} = require("./package.json")
    for (const name of process.argv.slice(1)) {
      if (!scripts[name]) throw new Error("Missing required script: " + name)
    }
  ' "${slow[@]}" || exit 1
  STEPS+=("/^($(IFS='|'; echo "${slow[*]}"))$/")
else
  STEPS+=("${slow[@]}")
fi

names=()
secs=()
total_start=$SECONDS

summary() {
  echo
  echo "Step times:"
  local i
  for i in "${!names[@]}"; do
    printf '  %4ss  %s\n' "${secs[$i]}" "${names[$i]}"
  done
  printf '  %4ss  total\n' "$((SECONDS - total_start))"
}

for step in "${STEPS[@]}"; do
  if [[ ${1:-} == --node-only && ( $step == check:dart || $step == check:flutter ) ]]; then
    continue
  fi
  echo
  echo "=== pnpm $step"
  start=$SECONDS
  if [[ "$step" == /* ]]; then
    # --parallel implies recursive mode, which omits the workspace root by default.
    pnpm --filter . --fail-if-no-match run --parallel "$step"
  else
    pnpm "$step"
  fi
  rc=$?
  names+=("$step")
  secs+=("$((SECONDS - start))")
  if [ "$rc" -ne 0 ]; then
    summary
    echo "FAILED at pnpm $step (exit $rc)"
    exit "$rc"
  fi
done

summary
