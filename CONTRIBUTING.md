# Contributing to ilchon

This repository is public. Never post your 12 words, PIN, keys, account numbers, real names or a contact's name in code, issues, commits or pull requests. Report security problems privately as described in [SECURITY.md](SECURITY.md), not in an issue.

## Types at a glance

One list of change types is used everywhere. `enhance` exists only as a branch type and an issue label: an enhancement is committed as `feat` or `fix`, whichever describes the change. A bug report is labelled `bug` and fixed with `fix`.

| Kind of change | Issue label | Branch type | Commit / PR type |
|---|---|---|---|
| New feature | `feat` | `feat` | `feat` |
| Bug fix | `bug` | `fix` | `fix` |
| Improvement to an existing feature | `enhance` | `enhance` | `feat` or `fix` |
| Restructure without behavior change | `refactor` | `refactor` | `refactor` |
| Documentation | `docs` | `docs` | `docs` |
| Build, tooling, dependencies, releases | `chore` | `chore` | `chore` |
| Tests only | `test` | `test` | `test` |

Extra labels: `UI` for screen changes, `privacy` for anything that changes what others can see, `question` for open questions.

## Branches

- `main` is the only long-lived branch. There are no develop or release branches.
- Name work branches `<type>/<issue-number>-<short-kebab-desc>`, for example `fix/770-qr-double-pop`. Leave out the number when there is no issue, for example `docs/clarify-trade-steps`.
- `main` stays linear. Merge pull requests by rebase or squash only; merge commits are disabled on GitHub.
- Force pushes to `main` and deleting `main` are blocked.
- Head branches are deleted after the pull request is merged.

## Commit messages

```
fix(qr): stop the scanner from opening twice

The scanner opened a second camera stream when the sheet was reopened
before the first stream had closed. Wait for the close before opening.

Fixes #770
```

- Subject: `<type>(<scope>): <description>`. The type is lowercase and one of the commit types above. The scope is optional and names the area, for example `qr`, `room` or `core`.
- Write the description in English, in the imperative mood ("add", not "added" or "adds"), starting with a lowercase letter and with no trailing period.
- Keep the subject within 72 characters. If it does not fit, the commit probably does more than one thing; split it or move the detail into the body.
- Body (optional): leave one blank line after the subject, explain why the change is needed rather than restating the diff, and wrap lines at 72 characters.
- Footer: when a commit closes an issue, end the body with `Fixes #N`.
- One logical change per commit. Do not add tool-generated trailers or footers, or bracketed markers such as `[wip]` to the subject.
- Commit with your GitHub noreply address.

## Issues

- Search open and closed issues first; comment on an existing issue instead of opening a duplicate.
- One problem or one proposal per issue.
- Open an issue from a template: bug report, feature request, enhancement or refactor. Blank issues are turned off. Issues can be written in Korean or English.
- Bugs: list the steps to reproduce, what you expected and what happened instead, the app version, the phone and browser, and the support log from Settings > Support. The support log holds no trade or contact details.
- Features, enhancements and refactors: describe the problem first, then the proposed change, then how we can tell it is done.
- Do not paste secret values, screenshots that show your 12 words or PIN, or a contact's real name.

## Pull requests

- Title: same format as the commit subject, for example `fix(qr): stop the scanner from opening twice`.
- Body: fill in `.github/PULL_REQUEST_TEMPLATE.md`, mark the type of change, and link the issue with `Fixes #N` when there is one.
- Attach a screenshot for screen changes. Update the privacy table in `README.md` when a privacy claim changes.
- Add a line under `## Unreleased` in `CHANGELOG.md` for every change a user or a package consumer would notice.

## Checks before opening a pull request

- `pnpm check:dart` and `pnpm check:flutter` pass. Both are also steps of `pnpm check`.
- CI job `check` (`.github/workflows/check.yml`) is green. It runs `pnpm install --frozen-lockfile`, `pnpm check` and `pnpm build`, using the Node version in `.node-version`.
- `pnpm e2e`, `pnpm e2e:link-late` and `pnpm e2e:ui` use real relays and are not in CI. Run them by hand when a change touches relays or screens.

## Releases

- Versions follow semantic versioning. Tags are named `vX.Y.Z`, for example `v0.1.0`, and are placed only on commits that are already in `main`.
- Before tagging, open a pull request titled `chore: release vX.Y.Z` that moves the entries under `## Unreleased` in `CHANGELOG.md` into a new `## vX.Y.Z - YYYY-MM-DD` heading directly below it, and leaves an empty `## Unreleased` on top.
- After that pull request is merged, tag its commit on `main` with an annotated tag: `git tag -a vX.Y.Z -m vX.Y.Z`, then push the tag.
- Create one GitHub Release per tag, titled `vX.Y.Z`, whose notes are the `CHANGELOG.md` entry for that version.
