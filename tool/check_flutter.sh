#!/usr/bin/env bash
# Run `pnpm check:flutter` to test the Flutter workspace members, then every member's
# tests tagged `web` in a real Chrome, compiled to JavaScript and to Wasm.
# Set ILCHON_CHECK_FLUTTER_ROOTS to a space-separated list of member directories
# or to a single directory with spaces. Relative paths start at the workspace root.
# Resolve dependencies before passing a standalone member.
set -uo pipefail
cd "$(dirname "$0")/.." || exit
. "$PWD/tool/worker_count.sh"

TEST_WORKERS="$(parse_workers ILCHON_TEST_WORKERS "${ILCHON_TEST_WORKERS:-2}")" || exit $?

pinned=(bash "$PWD/tool/pinned.sh")
roots=(packages/ilchon_design packages/ilchon_features apps/ilchon_web)
# Configurable test workers; default 2 preserves safe local laptop concurrency.
workers="-j$TEST_WORKERS"
# Members whose tests tagged `web` must run in the browser: the core_js boundary contract.
members_with_web_tests=(apps/ilchon_web)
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
  local root=$1
  shift
  local build="$root/build" had_build=0 test_pid= test_signal= rc
  if [ -e "$build" ] || [ -L "$build" ]; then had_build=1; fi

  trap 'interrupt_flutter_test INT' INT
  trap 'interrupt_flutter_test TERM' TERM
  # Give Flutter its own process group so cancellation reaches its test workers.
  set -m
  (cd -- "$root" && exec "${pinned[@]}" flutter test --no-pub "$@") </dev/null &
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
  local root i per_member tmpdir rc failed=0
  local -a run_roots=() pids=() rcs=()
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
    run_roots+=("$root")
  done

  if [ "${#run_roots[@]}" -eq 0 ]; then
    return 0
  fi
  if [ "$TEST_WORKERS" -lt 6 ] || [ "${#run_roots[@]}" -le 1 ]; then
    for root in "${run_roots[@]}"; do
      test_member "$root" "$workers" || return "$?"
    done
    return 0
  fi

  per_member=$((TEST_WORKERS / ${#run_roots[@]}))
  [ "$per_member" -lt 2 ] && per_member=2
  tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/ilchon-flutter-tests.XXXXXX")" || return 1
  trap 'for root in "${pids[@]+"${pids[@]}"}"; do kill -INT "$root" 2>/dev/null || :; done; rm -rf "$tmpdir"; trap - INT TERM; exit 130' INT
  trap 'for root in "${pids[@]+"${pids[@]}"}"; do kill -TERM "$root" 2>/dev/null || :; done; rm -rf "$tmpdir"; trap - INT TERM; exit 143' TERM
  for i in "${!run_roots[@]}"; do
    test_member "${run_roots[$i]}" "-j$per_member" >"$tmpdir/$i.log" 2>&1 &
    pids+=("$!")
  done
  for i in "${!pids[@]}"; do
    wait "${pids[$i]}"
    rcs+=("$?")
  done
  trap - INT TERM
  for i in "${!run_roots[@]}"; do
    [ -s "$tmpdir/$i.log" ] && cat "$tmpdir/$i.log"
    rc="${rcs[$i]}"
    [ "$rc" -ne 0 ] && [ "$failed" -eq 0 ] && failed="$rc"
  done
  rm -rf "$tmpdir"
  return "$failed"
}

# The deploy MDK test loads the facade release from test/mdk/, which Git ignores.
# Copy it from MDK_FACADE_DIST (default ~/ilchon-mdk-wasm/dist, as the browser e2e run uses).
stage_mdk_release() {
  local root=$1 release="${MDK_FACADE_DIST:-$HOME/ilchon-mdk-wasm/dist}/release" asset
  for asset in ilchon_mdk_wasm.js ilchon_mdk_wasm_bg.wasm; do
    if [ ! -s "$release/$asset" ]; then
      printf 'ERROR: missing MDK release asset %s; set MDK_FACADE_DIST to the facade dist directory\n' "$release/$asset" >&2
      return 1
    fi
  done
  mkdir -p -- "$root/test/mdk" &&
    cp -- "$release/ilchon_mdk_wasm.js" "$release/ilchon_mdk_wasm_bg.wasm" "$root/test/mdk/"
}

browser_tests() {
  local root
  # The browser tests load the core_js bundle; rebuild it so they always see the current facade.
  pnpm build:core-js || return $?
  # A CHROME_EXECUTABLE already set by the user wins; otherwise use the Chrome pinned.sh finds.
  if [ -z "${CHROME_EXECUTABLE:-}" ]; then
    CHROME_EXECUTABLE="$("${pinned[@]}" chrome --print-path)" || return 127
    export CHROME_EXECUTABLE
  fi
  for root in "${members_with_web_tests[@]}"; do
    case "$root" in
      /*) ;;
      *) root="$PWD/$root" ;;
    esac
    if [ ! -d "$root/test/test_realtime" ]; then
      printf 'ERROR: member directory not found: %s\n' "$root/test/test_realtime" >&2
      return 1
    fi
    # They wait for real frames and timers, so they live in test/test_realtime/: flutter test compiles
    # web tests only under test/, which also serves the bundle pnpm build:core-js writes there.
    # `--platform chrome` is the only web backend flutter test has; `--wasm` picks dart2wasm on it.
    # Realtime web tests share browser IndexedDB state and Flutter web DWDS compiles
    # entrypoints serially per invocation, so -j is intentionally omitted here.
    stage_mdk_release "$root" || return "$?"
    test_member "$root" --platform chrome -t web test/test_realtime || return "$?"
    test_member "$root" --platform chrome --wasm -t web test/test_realtime || return "$?"
  done
}

STEPS=(pub_get)
case "${1:-all}" in
  all) STEPS+=(flutter_tests browser_tests) ;;
  vm) STEPS+=(flutter_tests) ;;
  browser) STEPS+=(browser_tests) ;;
  *) echo 'usage: check_flutter.sh [all|vm|browser]' >&2; exit 64 ;;
esac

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
