#!/usr/bin/env bash
# The standard check of the Dart code: `pnpm check:dart`.
# Runs each step in order, prints the time of each, stops at the first failure with its exit code.
# The Dart toolchain is the pinned one, found by tool/pinned.sh. `pub get` refuses any other version through
# the sdk range in pubspec.yaml.
set -uo pipefail
cd "$(dirname "$0")/.."
. "$PWD/tool/worker_count.sh"

TEST_WORKERS="$(parse_workers ILCHON_TEST_WORKERS "${ILCHON_TEST_WORKERS:-2}")" || exit $?
WEB_TEST_WORKERS="$(parse_workers ILCHON_WEB_TEST_WORKERS "${ILCHON_WEB_TEST_WORKERS:-$TEST_WORKERS}")" || exit $?

# An array, not a string: a repository path with spaces must stay one word.
pinned=(bash "$PWD/tool/pinned.sh")
dart() { "${pinned[@]}" dart "$@"; }

# The pinned Dart and a Chrome for the browser step must exist; say what is missing instead of failing in the middle.
dart --version >/dev/null 2>&1 || { dart --version >/dev/null; exit 127; }
# A CHROME_EXECUTABLE already set by the user wins; otherwise use the Chrome pinned.sh finds.
if [ -z "${CHROME_EXECUTABLE:-}" ]; then
  CHROME_EXECUTABLE="$("${pinned[@]}" chrome --print-path)" || exit 127
fi
export CHROME_EXECUTABLE

# Where the Dart code lives. Not `.`: the checkout also holds node_modules, build output and worktrees.
dirs=(packages tool)
# Configurable test workers; default 2 preserves safe local laptop concurrency.
workers="--concurrency=$TEST_WORKERS"
web_workers="--concurrency=$WEB_TEST_WORKERS"

# Packages without Flutter: their tests run on the Dart VM and, tagged `web`, compiled to JS and Wasm in Chrome.
pure_packages=()
for pubspec in packages/*/pubspec.yaml; do
  grep -q 'sdk: flutter' "$pubspec" || pure_packages+=("$(dirname "$pubspec")")
done

pkg_worker_count() { # $1 = package dir, $2 = total worker budget
  if [ "$1" = packages/ilchon_core ]; then
    local core_w=$(($2 - 2))
    [ "$core_w" -lt 2 ] && core_w=2
    printf '%s\n' "$core_w"
  else
    echo 2
  fi
}

vm_tests() {
  local d i pkg_w tmpdir rc failed=0
  local -a pids=() rcs=()
  if [ "$TEST_WORKERS" -lt 4 ] || [ "${#pure_packages[@]}" -le 1 ]; then
    for d in "${pure_packages[@]}"; do
      if [ "$d" = packages/ilchon_marmot_host ]; then
        dart run tool/mdk/check_rows.dart || return 1
      else
        (cd "$d" && { [ ! -d test ] || dart test "$workers"; }) || return 1
      fi
    done
    return 0
  fi

  tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/ilchon-vm-tests.XXXXXX")" || return 1
  trap 'for d in "${pids[@]+"${pids[@]}"}"; do kill -INT "$d" 2>/dev/null || :; done; rm -rf "$tmpdir"; trap - INT TERM; exit 130' INT
  trap 'for d in "${pids[@]+"${pids[@]}"}"; do kill -TERM "$d" 2>/dev/null || :; done; rm -rf "$tmpdir"; trap - INT TERM; exit 143' TERM
  for i in "${!pure_packages[@]}"; do
    d="${pure_packages[$i]}"
    if [ "$d" = packages/ilchon_marmot_host ]; then
      dart run tool/mdk/check_rows.dart >"$tmpdir/$i.log" 2>&1 &
    else
      pkg_w="$(pkg_worker_count "$d" "$TEST_WORKERS")"
      (cd "$d" && { [ ! -d test ] || dart test "--concurrency=$pkg_w"; }) >"$tmpdir/$i.log" 2>&1 &
    fi
    pids+=("$!")
  done
  for i in "${!pids[@]}"; do
    wait "${pids[$i]}"
    rcs+=("$?")
  done
  trap - INT TERM
  for i in "${!pure_packages[@]}"; do
    [ -s "$tmpdir/$i.log" ] && cat "$tmpdir/$i.log"
    rc="${rcs[$i]}"
    [ "$rc" -ne 0 ] && [ "$failed" -eq 0 ] && failed="$rc"
  done
  rm -rf "$tmpdir"
  return "$failed"
}
# Exit code 79 is "no test carries the tag": fine for a package with nothing to compare across targets,
# a failure for the packages that must run on every target.
packages_with_web_tests=(packages/ilchon_core)
web_tests() {
  local rc must d i pkg_w tmpdir failed=0
  local -a pids=() rcs=()
  if [ "$WEB_TEST_WORKERS" -lt 4 ] || [ "${#pure_packages[@]}" -le 1 ]; then
    for d in "${pure_packages[@]}"; do
      (cd "$d" && { [ ! -d test ] || dart test "$web_workers" -p chrome -c "$compilers" -t web; })
      rc=$?
      must=0; [[ " ${packages_with_web_tests[*]} " == *" $d "* ]] && must=1
      if [ "$rc" -eq 79 ] && [ "$must" -eq 0 ]; then continue; fi
      [ "$rc" -eq 0 ] || return "$rc"
    done
    return 0
  fi

  tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/ilchon-web-tests.XXXXXX")" || return 1
  trap 'for d in "${pids[@]+"${pids[@]}"}"; do kill -INT "$d" 2>/dev/null || :; done; rm -rf "$tmpdir"; trap - INT TERM; exit 130' INT
  trap 'for d in "${pids[@]+"${pids[@]}"}"; do kill -TERM "$d" 2>/dev/null || :; done; rm -rf "$tmpdir"; trap - INT TERM; exit 143' TERM
  for i in "${!pure_packages[@]}"; do
    d="${pure_packages[$i]}"
    pkg_w="$(pkg_worker_count "$d" "$WEB_TEST_WORKERS")"
    (cd "$d" && { [ ! -d test ] || dart test "--concurrency=$pkg_w" -p chrome -c "$compilers" -t web; }) >"$tmpdir/$i.log" 2>&1 &
    pids+=("$!")
  done
  for i in "${!pids[@]}"; do
    wait "${pids[$i]}"
    rcs+=("$?")
  done
  trap - INT TERM
  for i in "${!pure_packages[@]}"; do
    d="${pure_packages[$i]}"
    [ -s "$tmpdir/$i.log" ] && cat "$tmpdir/$i.log"
    rc="${rcs[$i]}"
    must=0; [[ " ${packages_with_web_tests[*]} " == *" $d "* ]] && must=1
    if [ "$rc" -eq 79 ] && [ "$must" -eq 0 ]; then continue; fi
    [ "$rc" -ne 0 ] && [ "$failed" -eq 0 ] && failed="$rc"
  done
  rm -rf "$tmpdir"
  return "$failed"
}

compilers=dart2js,dart2wasm
analysis_steps=(
  "dart format --output=none --set-exit-if-changed ${dirs[*]}"
  "dart analyze --fatal-infos ${dirs[*]}"
  "dart run tool/check_arch.dart"
  "dart run tool/version.dart --check"
)
tool_step="dart test $workers tool"
STEPS=("dart pub get --enforce-lockfile")
case "${1:-all}" in
  all) STEPS+=("${analysis_steps[@]}" "$tool_step" vm_tests web_tests) ;;
  vm) STEPS+=("${analysis_steps[@]}" vm_tests) ;;
  tools) STEPS+=("$tool_step") ;;
  dart2js|dart2wasm) compilers=$1; STEPS+=(web_tests) ;;
  *) echo 'usage: check_dart.sh [all|vm|tools|dart2js|dart2wasm]' >&2; exit 64 ;;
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
  $step
  rc=$?
  names+=("$step"); secs+=("$((SECONDS - start))")
  if [ "$rc" -ne 0 ]; then summary; echo "FAILED: $step (exit $rc)"; exit "$rc"; fi
done
summary
