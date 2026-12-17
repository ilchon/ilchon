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

## Before review

Run the full checks locally with the commands below. The [check workflow](.github/workflows/check.yml)
distributes them across isolated jobs and requires every job to pass. Only
the Flutter browser job builds the pinned MDK module. Both Chrome targets
still run, and the Flutter browser tests remain serial within their job.

```sh
pnpm check
pnpm build
```

To reproduce one job, use `bash scripts/check-all.sh --node-only` and `pnpm build`
for Node, `bash tool/check_dart.sh vm|tools|dart2js|dart2wasm` for Dart, or
`bash tool/check_flutter.sh vm|browser` for Flutter. Choose one argument
from each list. Run `node --test tool/mdk/facade_pin.test.mjs` for the
artifact verification tests.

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
