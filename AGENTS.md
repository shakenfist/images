# Agents

This repository has no Claude Code skills. Pull requests are reviewed
by the fleet's automated reviewer, from `ci.yml` and
`pr-re-review.yml`. Image builds are triggered manually, or nightly by
the conductor dispatching `image-build.yml`.

Run `pre-commit run --all-files` and `tools/run-tests.sh` before
committing: `ci.yml` runs both on every pull request regardless.

Before pushing a branch, work through [PUSH-AUDIT.md](PUSH-AUDIT.md);
a plan's push-audit phase runs it over its whole accumulated diff.
Its fenced commands are extracted and run as shell by
`tools/test-push-audit.sh` in CI, so editing one changes what CI
executes: read [docs/push-audit.md](docs/push-audit.md) first.

## Where to look

* [docs/nightly-build.md](docs/nightly-build.md) -- how the nightly
  build is dispatched, how to rebuild an image by hand, and where its
  logs go.
* [docs/plans/index.md](docs/plans/index.md) -- the plans for this
  repository and their status. Plans are written from
  `PLAN-TEMPLATE.md`.
* [ARCHITECTURE.md](ARCHITECTURE.md) -- the build pipeline and the
  element system.
