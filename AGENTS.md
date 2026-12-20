# AGENTS.md

Rules for AI agents working in this repo. README.md explains the tool for
people; this file is the rules.

## What this repo is

setapp-cli is an unofficial command line tool, written in Swift, that
installs and manages Setapp apps. It ships as a universal macOS binary
through a Homebrew tap. This repository is public: never commit anything
private.

## Rules

- Work on a branch and open a PR. Merge once checks pass, unless the PR needs
  the owner's input. Delete the branch after merging.
- Run `make lint` and `make test` before committing. `make help` lists every
  target.
- Secrets never go in the repo. Release credentials are loaded from
  1Password by the Release workflow; the only Actions secret is
  `OP_SERVICE_ACCOUNT_TOKEN`.
- Never commit generated output (`.build/`, `.swiftpm/`). The pre-commit hook
  refuses it (`git config core.hooksPath .github/hooks`).
- Releases are `v*` tags. After one, check that the formula in
  maximlevey/homebrew-tap changed.
- Every workflow sets `permissions`, `concurrency` and `timeout-minutes`.
- Australian English. `CLAUDE.md` is one line, `@AGENTS.md`.

## Layout

```
Sources/SetappCLI/   the tool
Sources/CBridge/     C bridge to Setapp's private framework
Tests/               unit tests and Scripts/test-local.sh functional tests
Makefile             build, install, lint, test
```
