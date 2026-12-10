# Contributing to ilchon

This repository is public. Never post your 12 words, PIN, keys, account numbers, real names or a contact's name in code, issues, commits or pull requests. Report security problems privately as described in [SECURITY.md](SECURITY.md), not in an issue.

## Types at a glance

One list of change types is used everywhere. `enhance` exists only as a branch type and an issue label: an enhancement is committed as `feat` or `fix`, whichever describes the change. A bug report is labelled `bug` and fixed with `fix`.

| Kind of change | Issue title and label | Branch type | Commit type |
|---|---|---|---|
| New feature | `[Feat]`, `feat` | `feat` | `feat` |
| Bug fix | `[Bug]`, `bug` | `fix` | `fix` |
| Improvement to an existing feature | `[Enhance]`, `enhance` | `enhance` | `feat` or `fix` |
| Restructure without behavior change | `[Refactor]`, `refactor` | `refactor` | `refactor` |
| Documentation | - | `docs` | `docs` |
| Build, tooling, dependencies, releases | - | `chore` | `chore` |
| Tests only | - | `test` | `test` |

Extra labels: `UI` for screen changes, `privacy` for anything that changes what others can see.

## Branches

- `main` is the only long-lived branch. There are no develop or release branches.
- Name work branches `<type>/<short-kebab-desc>`, for example `fix/qr-double-pop` or `docs/clarify-trade-steps`. You may put the issue number first, for example `fix/42-qr-double-pop`. Maintainers' branches may carry a work item id instead, for example `feat/ilc-12-room-amount`.
- Every change reaches `main` through a pull request. Direct pushes to `main`, force pushes and deleting `main` are blocked for everyone, maintainers included.
- `main` stays linear. Pull requests are squash merged: one pull request becomes one commit on `main`. Merge commits and rebase merges are disabled on GitHub.
- A pull request can be merged only after the CI job `check` has passed on its latest commit. Auto-merge is enabled, so a pull request can be set to merge by itself once the check is green.
- Head branches are deleted after the pull request is merged.

## Commit messages

```
fix(qr): 시트를 다시 열 때 스캐너가 두 번 뜨던 문제 수정

첫 카메라 스트림이 닫히기 전에 시트를 다시 열면 두 번째 스트림이
열렸다. 닫힘을 기다린 뒤 연다.
```

```
feat(room): show the trade amount on the room card
```

- Subject: `<type>(<scope>): <description>`. The type is lowercase and one of the commit types above. The scope is optional and names the area in lowercase, for example `qr`, `room` or `core`.
- Write the description in Korean or English, with no trailing period. In English, use the imperative mood ("add", not "added" or "adds") and start with a lowercase letter. In Korean, end with what was done, for example "추가" or "수정".
- Keep the subject within 72 characters. If it does not fit, the commit probably does more than one thing; split it or move the detail into the body.
- Body (optional): leave one blank line after the subject, explain why the change is needed rather than restating the diff, and wrap lines at 72 characters.
- Issues are linked from the pull request, not from commits.
- One logical change per commit. Do not add tool-generated trailers or footers, or bracketed markers such as `[wip]` to the subject.
- Commit with your GitHub noreply address.

## Issues

- Search open and closed issues first; comment on an existing issue instead of opening a duplicate.
- One problem or one proposal per issue.
- Open an issue from a template: bug report, feature, enhancement, refactor or question. Blank issues are turned off. Issues can be written in Korean or English.
- Title: `[Type] <description>`, where the type is `Bug`, `Feat`, `Enhance`, `Refactor` or `Question`, for example `[Bug] QR 스캔 뒤 거래방이 두 번 열림`. The template fills in the prefix and the matching label.
- Bugs: list the steps to reproduce, what you expected and what happened instead, the app version, the phone and browser, and the support log from Settings > Support. The support log holds no trade or contact details.
- Features, enhancements and refactors: describe the change, then list the to-dos. For a feature, also check what it needs (network, storage, core logic, privacy surface) and say how it can be tested. For an enhancement, also describe the current and the expected behavior.
- Questions: say what you want to know and what you already checked. A question gets the `question` label and needs no branch or pull request.
- Do not paste secret values, screenshots that show your 12 words or PIN, or a contact's real name.

## Pull requests

- Title: a short description of the change in Korean or English, with no type prefix and no issue number, for example `QR 스캔 뒤 거래방이 두 번 열리던 문제 수정` or `Show the trade amount on the room card`. In English, start with a capital letter and use the imperative mood.
- Keep one pull request to one issue or one work item. Unrelated changes go in separate pull requests; their checks run at the same time.
- The pull request is squash merged. Write the squash commit subject in the commit format above.
- Body: fill in `.github/PULL_REQUEST_TEMPLATE.md`. Link the issue in the body, not the title: write `Closes #N` under Related issue, or "None" when there is no issue.
- Answer every Safety Check line with Yes or No, and write down manual verification steps another person can repeat.
- Open a draft pull request early when you want feedback on the direction before the work is finished.
- Attach a screenshot for screen changes.
- If the name or meaning of a stored key changes, data saved by the previous release must still load and contacts must be kept after the update.
- Update the privacy table in `README.md` when a privacy claim changes.
- Add a line under `## Unreleased` in `CHANGELOG.md` for every change a user or a package consumer would notice.

## Checks before opening a pull request

- `pnpm check:dart` and `pnpm check:flutter` pass. Both are also steps of `pnpm check`.
- CI job `check` (`.github/workflows/check.yml`) is green; merging is blocked until it is. It runs `pnpm install --frozen-lockfile`, `pnpm check` and `pnpm build`, using the Node version in `.node-version`.
- `pnpm e2e`, `pnpm e2e:link-late` and `pnpm e2e:ui` use real relays and are not in CI. Run them by hand when a change touches relays or screens.

## Releases

- Versions follow semantic versioning. Tags are named `vX.Y.Z`, for example `v0.1.0`, and are placed only on commits that are already in `main`.
- Before tagging, open a pull request titled `chore: release vX.Y.Z` that moves the entries under `## Unreleased` in `CHANGELOG.md` into a new `## vX.Y.Z - YYYY-MM-DD` heading directly below it, and leaves an empty `## Unreleased` on top.
- After that pull request is merged, tag its commit on `main` with an annotated tag: `git tag -a vX.Y.Z -m vX.Y.Z`, then push the tag.
- Create one GitHub Release per tag, titled `vX.Y.Z`, whose notes are the `CHANGELOG.md` entry for that version.
