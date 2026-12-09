# Contributing to ilchon

This repository is public. Never post your 12 words, PIN, account numbers, real names or a contact's name in code, issues, commits or pull requests.

## Branches

- `main` is the only long-lived branch. There are no develop or release branches.
- Name work branches `<type>/<issue-number>-<short-kebab-desc>`, for example `fix/770-qr-double-pop`. Leave out the number when there is no issue, for example `docs/clarify-trade-steps`.
- Branch types: `feat`, `fix`, `enhance`, `refactor`, `docs`, `chore`, `test`.
- `main` stays linear. Merge pull requests by rebase or squash only; merge commits are disabled on GitHub.
- Force pushes to `main` and deleting `main` are blocked.
- Head branches are deleted after the pull request is merged.

## Commit messages

Subject line: `<type>(<scope>): <description>`. The scope is optional.

- Types: `feat`, `fix`, `refactor`, `docs`, `chore`, `test`.
- Example: `fix(qr): stop the scanner from opening twice`
- When a commit closes an issue, add `Fixes #N` to the body.
- Do not add tool-generated trailers or footers.
- Commit with your GitHub noreply address.

## Issues and labels

- Open an issue from one of the templates: bug report, feature request, enhancement or refactor. Blank issues are turned off.
- Labels: `bug`, `feat`, `enhance`, `refactor`, `chore`, `docs`, `test`, `UI`, `question`, `privacy`.
- Describe what you did and what happened. Do not paste secret values; the support log in the bug template holds no trade or contact details.

## Pull requests

- Title: same format as the commit subject, for example `fix(qr): stop the scanner from opening twice`.
- Body: fill in `.github/PULL_REQUEST_TEMPLATE.md`, mark the type of change, and link the issue with `Fixes #N` when there is one.
- Attach a screenshot for screen changes. Update the privacy table in `README.md` when a privacy claim changes.

## Checks before opening a pull request

- `pnpm check:dart` and `pnpm check:flutter` pass. Both are also steps of `pnpm check`.
- CI job `check` (`.github/workflows/check.yml`) is green. It runs `pnpm install --frozen-lockfile`, `pnpm check` and `pnpm build`, using the Node version in `.node-version`.
- `pnpm e2e`, `pnpm e2e:link-late` and `pnpm e2e:ui` use real relays and are not in CI. Run them by hand when a change touches relays or screens.
