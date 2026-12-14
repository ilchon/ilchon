#!/usr/bin/env bash
# Runs the pinned Dart, Flutter or Chrome: `bash tool/pinned.sh <dart|flutter|chrome> [args...]`.
# Dart and Flutter come from $ILCHON_DART / $ILCHON_FLUTTER_ROOT, else the Flutter SDK named in .fvmrc
# from the fvm cache, else PATH. `chrome --print-path` prints the Chrome executable to use and nothing else.
# Exit 64: unknown tool. Exit 127: the tool is not installed (stderr says what to install).
set -uo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

pin="$(sed -n 's/.*"flutter" *: *"\([^"]*\)".*/\1/p' "$root/.fvmrc" 2>/dev/null)"
fvm_root="${FVM_CACHE_PATH:-$HOME/fvm}/versions/$pin"

# Prints the first executable among the arguments; a name without a slash is looked up on PATH.
first_executable() {
  for candidate in "$@"; do
    case "$candidate" in */*|"") ;; *) candidate="$(type -P "$candidate")" ;; esac
    if [ -n "$candidate" ] && [ -x "$candidate" ] && [ ! -d "$candidate" ]; then printf '%s\n' "$candidate"; return 0; fi
  done
  return 1
}

find_dart() {
  first_executable \
    "${ILCHON_DART:-}" \
    "${ILCHON_FLUTTER_ROOT:+$ILCHON_FLUTTER_ROOT/bin/cache/dart-sdk/bin/dart}" \
    "${pin:+$fvm_root/bin/cache/dart-sdk/bin/dart}" \
    "$(command -v dart 2>/dev/null)"
}

find_flutter() {
  first_executable \
    "${ILCHON_FLUTTER_ROOT:+$ILCHON_FLUTTER_ROOT/bin/flutter}" \
    "${pin:+$fvm_root/bin/flutter}" \
    "$(command -v flutter 2>/dev/null)"
}

find_chrome() {
  local names=(google-chrome google-chrome-stable chromium chromium-browser) name found=()
  for name in "${names[@]}"; do found+=("$(command -v "$name" 2>/dev/null)"); done
  first_executable \
    "${ILCHON_CHROME:-}" \
    "${found[@]}" \
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
}

is_deploy_web_build() {
  [ "$(pwd -P)" = "$root/apps/ilchon_web" ] || return 1
  while [[ "${1:-}" == -* ]]; do shift; done
  [ "${1:-}" = build ] && [ "${2:-}" = web ] || return 1
  shift 2
  local kind=deploy
  while [ "$#" -gt 0 ]; do
    case "$1" in
      -h|--help) return 1 ;;
      --dart-define) shift; [[ "${1:-}" == ILCHON_BUILD=* ]] && kind="${1#*=}" ;;
      --dart-define=ILCHON_BUILD=*) kind="${1#*=ILCHON_BUILD=}" ;;
    esac
    [ "$#" -gt 0 ] && shift
  done
  [[ "$kind" != dev && "$kind" != test ]]
}

build_deploy_web() (
  local release js wasm js_hash wasm_hash output=build/web arg prev=""
  local has_version=0 has_build_number=0 has_commit=0
  local build_args=("$@")
  while [ "$#" -gt 0 ]; do
    arg="$1"
    shift
    if [ "$prev" = "--dart-define" ]; then
      case "$arg" in
        ILCHON_VERSION=*) has_version=1 ;;
        ILCHON_BUILD_NUMBER=*) has_build_number=1 ;;
        ILCHON_COMMIT=*) has_commit=1 ;;
      esac
      prev=""
      continue
    fi
    case "$arg" in
      --dart-define) prev="--dart-define" ;;
      --dart-define=ILCHON_VERSION=*) has_version=1 ;;
      --dart-define=ILCHON_BUILD_NUMBER=*) has_build_number=1 ;;
      --dart-define=ILCHON_COMMIT=*) has_commit=1 ;;
      --output|-o|--output-dir) output="${1:-}"; [ "$#" -gt 0 ] && shift ;;
      --output=*|--output-dir=*|-o=*) output="${arg#*=}" ;;
    esac
  done
  case "$output" in /*) ;; *) output="$PWD/$output" ;; esac
  if [ ! -s web/core_js.js ]; then
    echo 'pinned: run pnpm build:core-js:web from the repository root before building the web app.' >&2
    return 1
  fi
  if [ -z "${MDK_FACADE_DIST:-}" ]; then
    echo 'pinned: set MDK_FACADE_DIST to the MDK facade dist directory for a deploy web build.' >&2
    return 1
  fi
  release="$MDK_FACADE_DIST/release"
  js="$release/ilchon_mdk_wasm.js"
  wasm="$release/ilchon_mdk_wasm_bg.wasm"
  for asset in "$js" "$wasm"; do
    if [ ! -r "$asset" ] || [ ! -f "$asset" ] || [ ! -s "$asset" ]; then
      printf 'pinned: missing or empty MDK release asset: %s\n' "$asset" >&2
      return 1
    fi
  done
  local extra_defines=() app_version app_build_number="" app_commit
  if { [ "$has_version" -eq 0 ] || [ "$has_build_number" -eq 0 ]; } && [ -r pubspec.yaml ]; then
    app_version="$(sed -n 's/^[[:space:]]*version:[[:space:]]*//p' pubspec.yaml | head -n 1)"
    app_version="${app_version%%#*}"
    app_version="${app_version%$'\r'}"
    app_version="${app_version#"${app_version%%[![:space:]]*}"}"
    app_version="${app_version%"${app_version##*[![:space:]]}"}"
    app_version="${app_version#\"}"
    app_version="${app_version%\"}"
    app_version="${app_version#\'}"
    app_version="${app_version%\'}"
    if [[ "$app_version" == *+* ]]; then
      app_build_number="${app_version#*+}"
      app_version="${app_version%%+*}"
    fi
    [ "$has_version" -eq 0 ] && [ -n "$app_version" ] && extra_defines+=("--dart-define=ILCHON_VERSION=$app_version")
    [ "$has_build_number" -eq 0 ] && [ -n "$app_build_number" ] && extra_defines+=("--dart-define=ILCHON_BUILD_NUMBER=$app_build_number")
  fi
  if [ "$has_commit" -eq 0 ]; then
    app_commit="$(git -C "$root" rev-parse --short HEAD 2>/dev/null || true)"
    [ -n "$app_commit" ] && extra_defines+=("--dart-define=ILCHON_COMMIT=$app_commit")
  fi
  js_hash=$(shasum -a 256 < "$js") || return 1
  wasm_hash=$(shasum -a 256 < "$wasm") || return 1
  local js_name="ilchon_mdk_wasm.${js_hash:0:8}.js" wasm_name="ilchon_mdk_wasm_bg.${wasm_hash:0:8}.wasm"
  # Stage before Flutter copies web/, so --web-content-hash includes both assets in its manifest.
  mkdir web/mdk || return 1
  trap 'rm -f -- "web/mdk/$js_name" "web/mdk/$wasm_name"; rmdir -- web/mdk' EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  cp "$js" "web/mdk/$js_name" && cp "$wasm" "web/mdk/$wasm_name" || return 1
  "$bin" "${build_args[@]}" --no-web-resources-cdn --web-content-hash \
    "--dart-define=ILCHON_MDK_JS=$js_name" "--dart-define=ILCHON_MDK_WASM=$wasm_name" \
    ${extra_defines[@]+"${extra_defines[@]}"} || return $?
  bash "$root/tool/stage_fallback_fonts.sh" "$output/fonts/fallback" || return $?
  (cd "$root" && bash tool/pinned.sh dart run tool/sw_manifest.dart \
    --manifest "$output/precache_manifest.json" --out "$output/sw.js" --headers "$output/_headers" \
    --fallback-fonts "$output/fonts/fallback")
)

tool="${1:-}"
[ "$#" -gt 0 ] && shift
case "$tool" in
  dart)
    if [ -n "${ILCHON_DART:-}" ] && { [ ! -x "$ILCHON_DART" ] || [ -d "$ILCHON_DART" ]; }; then
      echo "pinned: ILCHON_DART is not executable: $ILCHON_DART" >&2; exit 127
    fi
    bin="$(find_dart)" || { echo "pinned: no Dart SDK. Install Flutter ${pin:-from .fvmrc} with fvm, or set ILCHON_DART to its bin/cache/dart-sdk/bin/dart." >&2; exit 127; }
    exec "$bin" "$@" ;;
  flutter)
    bin="$(find_flutter)" || { echo "pinned: no Flutter SDK. Install Flutter ${pin:-from .fvmrc} with fvm, or set ILCHON_FLUTTER_ROOT to its folder." >&2; exit 127; }
    if is_deploy_web_build "$@"; then
      build_deploy_web "$@"
      exit "$?"
    fi
    exec "$bin" "$@" ;;
  chrome)
    bin="$(find_chrome)" || { echo "pinned: no Chrome. Install Chrome or Chromium, or set ILCHON_CHROME to a Chrome executable." >&2; exit 127; }
    if [ "${1:-}" = "--print-path" ]; then printf '%s\n' "$bin"; exit 0; fi
    exec "$bin" "$@" ;;
  *)
    echo "pinned: unknown tool '$tool'. Usage: bash tool/pinned.sh <dart|flutter|chrome> [args...]" >&2
    exit 64 ;;
esac
