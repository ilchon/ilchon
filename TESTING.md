# Testing ilchon

Start with the smallest test that demonstrates the behavior you changed.
For a bug fix, reproduce the failure on the base revision and run the same
case with the fix. Keep the regression test in the pull request.

## Choose a starting point

| Change | Tests and examples | Command from the repository root |
| --- | --- | --- |
| Amounts, contacts, recovery or messages | [Core tests](packages/ilchon_core/test) | `pnpm check:dart` |
| Flutter screens or browser integration | [Web app tests](apps/ilchon_web/test) | `pnpm check:flutter` |
| Build tools or generated data | [Tool tests](tool/test) | `pnpm check:dart` |
| Several layers | [Check sequence](scripts/check-all.sh) | `pnpm check` |

Use the Node version in [.node-version](.node-version), the package manager
listed in [package.json](package.json), and the Flutter SDK in [.fvmrc](.fvmrc).
The browser tests need Chrome. If it is outside the usual search paths, set
`CHROME_EXECUTABLE` to the executable. Run `pnpm install --frozen-lockfile`
before the checks.

For example, to run the money vectors alone after resolving the workspace
dependencies, use the following commands from the repository root.

```sh
bash tool/pinned.sh flutter pub get --enforce-lockfile
(cd packages/ilchon_core && bash ../../tool/pinned.sh dart test test/money_vectors_test.dart)
```

## Early feedback

After resolving the workspace, run `node tool/remote/focus.mjs --base HEAD^`
to try the changed Dart or Flutter VM tests and tests for directly imported
leaf files. Use `--failed-file` with an absolute path outside the checkout
to run recent failures first. The command emits JSON events, including a
reproduction command on failure. Exit 0 covers only the selected tests.
Exit 2 requests the full checks for unclassified or empty selections.
The checks below remain required.

See [browser scenarios](tool/e2e_web/README.md) for the optional two-way run.
Set `E2E_PROGRESS_FILE` to a private, writable file unique to the run for
live scenario IDs, statuses and durations. Keep full reports private.

## Before review

Run the full checks locally with the commands below. The [check workflow](.github/workflows/check.yml)
distributes them across isolated jobs and requires every job to pass. Only
the Flutter browser job prepares the pinned MDK module. Both Chrome targets
still run, and the Flutter browser tests remain serial within their job.

```sh
pnpm check
pnpm build
```

The Node job runs `check:boot`, `check:guard` and `check:engine` in separate processes
at the same time. With fewer than three workers the same checks run in sequence.

Tag pure Dart browser suites with `@Tags(['web'])` on the library. A tag on an
individual test or group alone cannot select the file before compilation. Both
`ilchon_core` and `ilchon_testkit` must have matching tests for both compilers.

To reproduce one job, use `ILCHON_TEST_WORKERS=3 bash scripts/check-all.sh --node-only` and `pnpm build`
for Node, `bash tool/check_dart.sh vm|tools|dart2js|dart2wasm` for Dart, or
`bash tool/check_flutter.sh vm|browser` for Flutter. Choose one argument
from each list. Run `node --test tool/mdk/facade_pin.test.mjs` for the
artifact verification tests. The workflow looks for a 14-day Actions artifact
named `mdk-release-<info_sha256>`. It verifies the three release files against
`mdk/facade.lock` before loading JavaScript. Missing or invalid artifacts cause
a build from the locked source. Only a verified build that passes the module
smoke test is shared. Browser tests run on every check. For release testing, run
`node tool/mdk/facade_pin.mjs verify-release "$MDK_FACADE_DIST"` and use
that same distribution for the browser tests.

For changes that cross repository boundaries, identify the
[MDK module](https://github.com/ilchon/ilchon-mdk-wasm) revision you actually
tested and link the related pull request. A green check in one repository
only covers the revisions and tests that job used.

## What to report

- Give the command, commit and expected behavior. Include the failure before
  the fix and the result afterwards.
- Separate full-suite results from individual reruns. List skipped cases
  and missing prerequisites. Keep a failed first run visible when a retry passes.
- For browser changes, identify the browser engine and build target. Describe
  device checks separately, including whether the app was installed or ran in a tab.
- Use disposable profiles and synthetic data. Publish test code and minimal
  fixtures. Keep raw traces, storage snapshots and unredacted screenshots out
  of issues and pull requests.

See [Contributing](CONTRIBUTING.md) for review requirements and
[Security](SECURITY.md) for private reporting.
