# The push audit and its test

`PUSH-AUDIT.md` is the checklist worked through before a branch is
pushed. Its wave-1 commands are fenced Markdown that an auditor pastes
into a shell, and a command that prints nothing looks the same whether
it found nothing or read nothing. That is the failure the commands are
most likely to hide, so they are not left to be checked by eye.

## What runs on every pull request

`tools/test-push-audit.sh` extracts every fenced wave-1 block from
`PUSH-AUDIT.md` as it stands in the tree, and runs the checks it has
cases for against a fixture repository with the defect that check
exists to find planted in it. It fails when a check does not report
what it is meant to, when a case passes without having read its
input, and when a mutated copy of a check, with one of its guards
removed, is not noticed. `ci.yml` runs it with the other suites
through `tools/run-tests.sh`, so it runs on every pull request.

**Five of the eighteen wave-1 checks are executed**: 2 (the unit
suites and their counts), 6 (a release codename paired with an
element for another release), 7 (a variable exported before the value
it depends on is assigned), 9 (a trigger added to
`image-build.yml`) and 10 (permissions granted to a self-hosted
job). The other thirteen are extracted, counted and inventoried, but
nothing runs them: they wrap tools that would have to be installed
and run for real (`pre-commit`, the pinned `shellcheck`, `gitleaks`),
or they are diff greps whose shapes no case plants yet. Three of the
nine wave-1 fences hold no numbered check at all -- the venv setup,
check 13's container fallback and the teardown -- and are never
executed either.

That boundary is not a comment that can go stale. The suite carries
the covered and the deliberately uncovered check numbers as two
lists and asserts that every check in the runbook appears in exactly
one of them, so a nineteenth check cannot be added without a case or
a stated reason for having none.

The consequence for an edit is that changing a fenced wave-1 block
*may* change something CI checks. Editing one of those five checks --
a reworded signature, a moved guard -- can turn the suite red, and the
suite is the place to update in the same change: the inventory counts
at the top of the file, and the case for the check you touched.
Editing one of the other thirteen is still reviewed only by eye: the
suite will notice a split or merged fence, a renumbered check or a
check added or removed, because those are counted, but not a change
to what an uncovered command does.

## An edit to a covered fence runs as shell in CI

Turning the suite red is the smaller half of that consequence. The
suite does not read those five checks, it runs them: as bash, in
`ci.yml`'s `unit-tests` job, on a self-hosted runner. Text inside one
of those fences is code that executes there, and it is the only such
text in this repository that nothing lints.

* `.pre-commit-config.yaml` scopes the pinned shellcheck to
  `^(tools/.*|build\.sh)$`. Even unscoped it would skip this file:
  pre-commit selects by what `identify` tags a path as, and
  `PUSH-AUDIT.md` is `markdown`, not `shell`.
* Check 4's `bash -n` sweep selects on a shell shebang. A Markdown
  file has none, so it comes out of that loop named as unchecked
  rather than parsed.
* There is no `CODEOWNERS`, so nothing on the platform requires a
  particular reviewer for it.

So the review of those lines is a human reading a Markdown diff, and
that is why the `unit-tests` job must never gain a secret, a
write-scoped token or `secrets: inherit`. It holds the repository's
read-only default grant and nothing else, so shell that arrives in a
fence can run but has nothing to reach. Adding a credential to that
job would move this file into the class of things review by eye is
not a sufficient control for.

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

It needs no network, no root, no audit range and no history, but it
is not portable: the commands it runs are the runbook's, and
`PUSH-AUDIT.md` records that those assume a GNU userland. The suite
asserts GNU `awk`, GNU `grep` and a `python3` that can `import yaml`
before it runs anything, and dies naming what to install -- because a
missing precondition is not a finding about the runbook, and without
the guard a non-GNU `awk` fails somewhere in the middle and names the
runbook rather than the host.

It uses the system `python3` and the system PyYAML, not the virtualenv
the runbook builds for checks 3, 9 and 10. That venv pins
`shellcheck-py` and `pyyaml` and needs PyPI; the suite needs neither
network nor pinning, because it asserts what a check *reports* on a
planted input rather than what a particular parser version accepts. The
consequence is that the suite does not exercise the venv setup, so a
break in those pins is a wave-1 failure the suite will not catch.

CI's runner has GNU `awk` only because the fleet provisions it:
Mach33Labs/33fl b20b97cf (#1465) added `gawk` to the self-hosted runner
image. Nothing in this repository installs it, so the suite's green CI
result depends on a change in another repository -- which is why the
guard above names the host, and why moving these tests to a runner
outside that image will fail at the assertion rather than midway
through a case.
