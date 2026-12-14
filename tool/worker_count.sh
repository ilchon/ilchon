#!/usr/bin/env bash
# Parses an integer worker count in 1..64; prints the validated value or exits 2 with an error.
parse_workers() {
  local name="$1" raw="$2"
  case "$raw" in
    '' | *[!0-9]*)
      printf 'ERROR: %s must be an integer between 1 and 64 (got %s)\n' "$name" "$raw" >&2
      return 2
      ;;
  esac
  if [ "$raw" -lt 1 ] || [ "$raw" -gt 64 ]; then
    printf 'ERROR: %s must be an integer between 1 and 64 (got %s)\n' "$name" "$raw" >&2
    return 2
  fi
  printf '%s\n' "$raw"
}
