#!/usr/bin/env bash
# Packages the exact web fallback fonts used by Flutter 3.50.0 (see Flutter's DEPS).
set -euo pipefail

output="${1:?usage: bash tool/stage_fallback_fonts.sh <output-directory>}"
instance=DJAy1QhEs3ePEatr9IAA8tZP9IYEFDE2o4FYJXmmwcYC
digest=0c9032d50844b3778f11ab6bf48000f2d64ff48604143136a381582579a6c1c6
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/ilchon/flutter-fallback-fonts"
archive="$cache_dir/$instance.zip"

matches_digest() {
  local actual
  actual="$(shasum -a 256 < "$1")" || return 1
  [ "${actual%% *}" = "$digest" ]
}

if [ ! -f "$archive" ] || ! matches_digest "$archive"; then
  mkdir -p "$cache_dir"
  download="$(mktemp "$cache_dir/.download.XXXXXXXX")"
  trap 'rm -f -- "$download"' EXIT
  curl --fail --silent --show-error --location --max-time 120 --retry 2 \
    --proto '=https' --proto-redir '=https' --output "$download" \
    "https://chrome-infra-packages.appspot.com/dl/flutter/flutter_font_fallbacks/+/$instance"
  if ! matches_digest "$download"; then
    echo 'Flutter fallback fonts archive has the wrong SHA-256.' >&2
    exit 1
  fi
  mv -f -- "$download" "$archive"
fi

mkdir -p "$output"
unzip -oq "$archive" '*.woff2' 'LICENSE.txt' -d "$output"
