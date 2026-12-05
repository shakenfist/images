# The push audit and its test

`PUSH-AUDIT.md` is the checklist worked through before a branch is
pushed. Its wave-1 commands are fenced Markdown that an auditor pastes
into a shell, and a command that prints nothing looks the same whether
it found nothing or read nothing. That is the failure the commands are
most likely to hide, so they are not left to be checked by eye.

## What runs on every pull request

`tools/test-push-audit.sh` extracts each fenced wave-1 block from
`PUSH-AUDIT.md` as it stands in the tree and runs it against a fixture
repository with the defect that check exists to find planted in it. It
fails when a check does not report what it is meant to, when a case
passes without having read its input, and when a mutated copy of a
check, with one of its guards removed, is not noticed. `ci.yml` runs
it with the other suites through `tools/run-tests.sh`, so it runs on
every pull request.

The consequence for an edit is that changing a fenced wave-1 block
changes something CI checks. A reworded signature, a new check, a
split or merged fence or a moved guard can turn the suite red, and the
suite is the place to update in the same change: the inventory counts
at the top of the file, and the case for the check you touched.

Two numbers in the runbook track the suites' output rather than
anything the commands do: the total number of checks the suites report
(in check 2's comment and in the exit condition), and the number of
`tools/test-*.sh` files. Adding a case to any suite moves the first.

## Why it works under CI's shallow clone

CI checks out a single commit, detached, with no `origin/develop`.
Every wave-1 check reads an empty range as clean, so a suite that
leaned on the real range would pass there while testing nothing. The
suite instead builds its own fixture repository from `git archive
HEAD` under a temporary directory, gives it its own base commit and
range, and refuses to commit anywhere that is not that directory.
It needs no network, no root and no history.

## Element hooks

The same suite asserts that every `elements/*/*.d/*` hook is committed
executable, reading the mode from the index with `git ls-files -s`.
diskimage-builder silently skips a hook without the execute bit, so
the build exits zero and publishes an image without that
configuration. A tree with no hooks in it fails rather than passing.

## Running it

```
tools/test-push-audit.sh
```
