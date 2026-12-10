<!-- Title: <type>(<scope>): <description>, the same format as a commit subject. See CONTRIBUTING.md. -->

### Summary

- What changed:
- Why:

### Related issue

Closes #N <!-- Write "None" if there is no related issue. -->

### Safety Check

- Wallet core logic touched (keys, address derivation, transaction construction, broadcast, fee policy, backup and recovery): `Yes / No`
- External API or network communication: `Yes / No`
- Persistent storage introduced: `Yes / No`
- Security/privacy surface changed: `Yes / No`

### Testing

- Bug fix: the test that fails without this change: `n/a`
- Automated tests added: `Yes / No`
  - If yes, which files/cases, and what do they cover:
  - If no, why not:
- [ ] `pnpm check:dart` passes
- [ ] `pnpm check:flutter` passes
- Manual verification steps a reviewer can reproduce (run `pnpm e2e`, `pnpm e2e:link-late` or `pnpm e2e:ui` if relays or screens changed):
  1.
  2.
  3.
- Devices/environments/theme variants tested on:
- Edge cases or failure states you checked (empty state, disabled state, error state, etc.):

### Screenshots

<!-- Required for screen changes; remove otherwise. Never show 12 words, a PIN or a contact's real name. -->

### Documentation

- Updated docs: <!-- CHANGELOG.md line under "## Unreleased" if users or package consumers will notice; README.md privacy table if a privacy claim changed. -->

### Review Notes

- Specific areas reviewers should inspect:
