#!/usr/bin/env bash
# Run `pnpm check:flutter` to test the Flutter workspace members.
# Set ILCHON_CHECK_FLUTTER_ROOTS to a space-separated list of member directories
# or to a single directory with spaces. Relative paths start at the workspace root.
# Resolve dependencies before passing a standalone member.
set -uo pipefail
cd "$(dirname "$0")/.." || exit

pinned=(bash "$PWD/tool/pinned.sh")
roots=(packages/ilchon_design packages/ilchon_features apps/ilchon_web)
if [ -n "${ILCHON_CHECK_FLUTTER_ROOTS:-}" ]; then
  if [ -d "$ILCHON_CHECK_FLUTTER_ROOTS" ]; then
    roots=("$ILCHON_CHECK_FLUTTER_ROOTS")
  else
    IFS=$' \t\n' read -r -d '' -a roots <<< "$ILCHON_CHECK_FLUTTER_ROOTS"
    if [ -z "${roots[0]:-}" ]; then
      printf 'ERROR: ILCHON_CHECK_FLUTTER_ROOTS contains no member paths\n' >&2
      exit 1
    fi
  fi
fi

pub_get() { "${pinned[@]}" dart pub get --enforce-lockfile; }

interrupt_flutter_test() {
  test_signal=$1
  if [ -n "$test_pid" ]; then
    kill -s "$test_signal" -- "-$test_pid" 2>/dev/null || :
  fi
}

test_member() {
  local root=$1 build="$1/build" had_build=0 test_pid= test_signal= rc
  if [ -e "$build" ] || [ -L "$build" ]; then had_build=1; fi

  trap 'interrupt_flutter_test INT' INT
  trap 'interrupt_flutter_test TERM' TERM
  # Give Flutter its own process group so cancellation reaches its test workers.
  set -m
  (cd -- "$root" && exec "${pinned[@]}" flutter test --no-pub) </dev/null &
  test_pid=$!
  set +m
  if [ -n "$test_signal" ]; then interrupt_flutter_test "$test_signal"; fi
  wait "$test_pid"
  rc=$?
  if [ -n "$test_signal" ]; then
    wait "$test_pid" 2>/dev/null
    case "$test_signal" in
      INT) rc=130 ;;
      TERM) rc=143 ;;
    esac
  fi
  if [ "$had_build" -eq 0 ]; then
    rm -rf -- "$build" || printf 'ERROR: could not remove %s\n' "$build" >&2
  fi
  trap - INT TERM
  return "$rc"
}

flutter_tests() {
  local root
  for root in "${roots[@]}"; do
    case "$root" in
      /*) ;;
      *) root="$PWD/$root" ;;
    esac
    if [ ! -d "$root" ]; then
      printf 'ERROR: member directory not found: %s\n' "$root" >&2
      return 1
    fi
    if [ ! -d "$root/test" ]; then
      printf 'Skipping %s (no test/ directory)\n' "$root"
      continue
    fi
    test_member "$root" || return "$?"
  done
}

STEPS=(
  pub_get
  flutter_tests
)

names=(); secs=(); total_start=$SECONDS
summary() {
  echo; echo "Step times:"
  for i in "${!names[@]}"; do printf '  %4ss  %s\n' "${secs[$i]}" "${names[$i]}"; done
  printf '  %4ss  total\n' "$((SECONDS - total_start))"
}
for step in "${STEPS[@]}"; do
  echo; echo "=== $step"
  start=$SECONDS
  "$step"
  rc=$?
  names+=("$step"); secs+=("$((SECONDS - start))")
  if [ "$rc" -ne 0 ]; then
    summary
    printf 'ERROR: %s failed (exit %s)\n' "$step" "$rc" >&2
    exit "$rc"
  fi
done
summary
