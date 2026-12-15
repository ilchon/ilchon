#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."

case "$*" in
  '') scope=full; scenario_pattern='\b(R[1-7] |FAULT-|MEASURE-)' ;;
  --profiles-only) scope=profiles; scenario_pattern='\bR[1-7] ' ;;
  --demo) scope=demo; scenario_pattern='\b(DEMO-(INSTALL|PROFILES|TRADE|TRADE-REOPEN|RESTORE) |FAULT-RESTART |FAULT-TABS )' ;;
  *) echo 'usage: bash tool/remote/e2e_flutter.sh [--profiles-only|--demo]' >&2; exit 64 ;;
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
export NO_PROXY=localhost,127.0.0.1,::1 no_proxy=localhost,127.0.0.1,::1
if [ -z "${E2E_CHROME:-}" ] && [ -x "$HOME/bin/chrome-test" ]; then
  export E2E_CHROME="$HOME/bin/chrome-test"
fi
if [ -z "${E2E_FALLBACK_FONT:-}" ] && [ -r /usr/share/fonts/opentype/unifont/unifont.otf ]; then
  export E2E_FALLBACK_FONT=/usr/share/fonts/opentype/unifont/unifont.otf
fi

bash tool/pinned.sh flutter pub get --offline --enforce-lockfile >"$record/pub.log" 2>&1
printf 'Flutter release scenarios: private evidence %s\n' "$E2E_RUN_ID"
status=0
pnpm exec playwright test -c tool/e2e_web/playwright.config.ts --workers=1 \
  --grep "$scenario_pattern" >"$record/playwright.log" 2>&1 || status=$?
if [ ! -s "$record/summary.json" ]; then
  printf 'Flutter release scenarios did not produce a result (exit %s)\n' "$status" >&2
  exit 1
fi

node --input-type=module - "$record/summary.json" "$scope" <<'JS'
import { readFileSync } from 'node:fs';
const { counts, tests } = JSON.parse(readFileSync(process.argv[2], 'utf8'));
const demo = process.argv[3] === 'demo';
const releaseCases = new Set(demo
  ? ['DEMO-INSTALL', 'DEMO-PROFILES', 'DEMO-TRADE', 'DEMO-TRADE-REOPEN', 'DEMO-RESTORE', 'FAULT-RESTART', 'FAULT-TABS']
  : ['R1', 'R2', 'R3', 'R4', 'R5', 'R6', 'R7']);
if (process.argv[3] === 'full') {
  releaseCases.add('MEASURE-60');
  releaseCases.add('MEASURE-KILL19');
}
let migrationStops = 0;
for (const test of tests) {
  const [id] = test.title.split(' ');
  console.log(`${test.status} ${id}`);
  releaseCases.delete(id);
  if (id === 'R5') migrationStops++;
}
console.log(`${counts.passed} passed, ${counts.failed} failed, ${counts.skipped} skipped`);
if (releaseCases.size !== 0) console.error(`Missing required scenarios: ${[...releaseCases].join(', ')}`);
if (!demo && migrationStops !== 3) console.error(`Expected all three migration interruption points, ran ${migrationStops}`);
if (releaseCases.size !== 0 || (!demo && migrationStops !== 3) || counts.failed !== 0 || counts.skipped !== 0) process.exitCode = 1;
JS
exit "$status"
