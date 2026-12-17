import { homedir } from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { launch } from './runtime.mjs';

export function launchOptions(env = process.env) {
  return {
    runId: env.E2E_RUN_ID,
    webRoot: env.E2E_WEB_ROOT,
    webRootV2: env.E2E_WEB_ROOT_V2,
    buildV2: env.E2E_BUILD_V2 === '1',
    buildSchemaV2: env.E2E_BUILD_SCHEMA_V2 === '1',
    buildChannelReset: env.E2E_BUILD_CHANNEL_RESET === '1',
    channelResetRoot: env.E2E_WEB_ROOT_CHANNEL_RESET,
    core: env.E2E_CORE ?? 'demo',
    mdkFacadeDist: env.MDK_FACADE_DIST ?? path.join(homedir(), 'ilchon-mdk-wasm', 'dist'),
    wasm: env.E2E_WASM === '1',
    buildWorkspace: env.E2E_BUILD_WORKSPACE,
    prebuiltCoreJs: env.E2E_PREBUILT_CORE_JS,
    firstBuildReady: env.E2E_FIRST_BUILD_READY,
    appCommit: env.E2E_APP_COMMIT,
  };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const run = await launch(launchOptions());
  process.stdout.write(`${JSON.stringify({ url: run.baseURL, session: `${run.evidenceDir}/session.json` })}\n`);
  for (const signal of ['SIGINT', 'SIGTERM']) process.once(signal, () => run.close().catch(error => { process.stderr.write(`${error}\n`); process.exitCode = 1; }));
}
