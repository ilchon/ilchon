#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."

case "$*" in
  '') scope=full; scenario_pattern='\b(R[1-7] |FAULT-|MEASURE-)' ;;
  --profiles-only) scope=profiles; scenario_pattern='\bR[1-7] ' ;;
  --demo) scope=demo; scenario_pattern='\b(DEMO-(INSTALL|PROFILES|TRADE|TRADE-REOPEN|RESTORE) |FAULT-RESTART |FAULT-TABS )' ;;
  *) echo 'usage: bash tool/remote/e2e_flutter.sh [--profiles-only|--demo]' >&2; exit 64 ;;
esac
case "${E2E_SHARDS:-1}:$scope" in
  1:*|2:full) ;;
  *) echo 'E2E_SHARDS must be 1, or 2 with the full Flutter release suite' >&2; exit 64 ;;
esac

# Keep browser evidence (including disposable recovery screens) apart from the gate log.
umask 077
export E2E_EVIDENCE_ROOT="${E2E_EVIDENCE_ROOT:-$HOME/e2e-evidence}"
mkdir -p "$E2E_EVIDENCE_ROOT"
record=$(mktemp -d "$E2E_EVIDENCE_ROOT/release-XXXXXX")
export E2E_RUN_ID="${record##*/}"
if [ "$scope" = demo ]; then
  export E2E_CORE=demo
else
  export E2E_CORE=real E2E_BUILD_V2=1 E2E_BUILD_SCHEMA_V2=1 E2E_BUILD_CHANNEL_RESET=1
fi
unset E2E_SESSION E2E_WEB_ROOT E2E_WEB_ROOT_V2 E2E_WEB_ROOT_CHANNEL_RESET
unset E2E_BUILD_WORKSPACE E2E_PREBUILT_CORE_JS E2E_FIRST_BUILD_READY E2E_APP_COMMIT E2E_BLOB_FILE
export NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1
if [ -z "${E2E_CHROME:-}" ] && [ -x "$HOME/bin/chrome-test" ]; then
  export E2E_CHROME="$HOME/bin/chrome-test"
fi
if [ -z "${E2E_FALLBACK_FONT:-}" ] && [ -r /usr/share/fonts/opentype/unifont/unifont.otf ]; then
  export E2E_FALLBACK_FONT=/usr/share/fonts/opentype/unifont/unifont.otf
fi

printf 'Flutter release scenarios: private evidence %s\n' "$E2E_RUN_ID"
if [ "${E2E_SHARDS:-1}" = 2 ]; then
  exec node tool/remote/e2e_flutter_shards.mjs "$record"
fi

bash tool/pinned.sh flutter pub get --offline --enforce-lockfile >"$record/pub.log" 2>&1
status=0
pnpm exec playwright test -c tool/e2e_web/playwright.config.ts --workers=1 \
  --grep "$scenario_pattern" >"$record/playwright.log" 2>&1 || status=$?

node --input-type=module - "$record/summary.json" "$scope" "$status" <<'JS'
import { reportReleaseResult } from './tool/e2e_web/release_results.mjs';
const [, , summary, scope, status] = process.argv;
process.exitCode = reportReleaseResult(summary, scope, Number(status));
JS
