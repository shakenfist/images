# Push audit

The checks to work through before pushing a branch of this
repository: eighteen mechanical ones to run, and four briefs for
the sub-agents that read the change with judgment.

## How to use this runbook

This repository is not a service. It is one long Bash script
(check 14 records how long), the diskimage-builder elements it
drives, and the workflow that runs them nightly on an ephemeral
VM and publishes the result to a site that every guest and every
CI runner in the fleet boots from. A defect here does not take a
service down: it publishes an image under a name it does not
match, which the fleet then boots for years, or it stops
publishing and says nothing. Both of this repository's real
outages were that second kind -- sixteen days of no images, and
three images built from the wrong Debian release for two years --
and both stayed invisible because the path that should have
reported them was the path that broke. The briefs below are
written for that blast radius rather than for a product.

The audit splits into two waves:

**Wave 1 -- mechanical.** Lint, the unit suites, and the
grep-level checks on the diff. Always run wave 1 first; wave 2
is only worth spending on if wave 1 passes.

**Wave 2 -- judgment.** Four independent sub-agents that read
code and apply judgment. They are independent of each other and
can be spawned in parallel.

The management session reviews all findings, fixes or declines
each one in writing, and confirms the push.

This file is past the 1,500 lines that its own embedded
`source-file-size` block sets as the point a file may not grow
without a reviewed statement of reason. Check 14 prints the
current figure -- the number is not restated here, because a file
that measures itself has one baseline guaranteed to rot -- and
sends the next auditor here to find the statement of reason. It
is this. The ten shared blocks are copied byte for byte from
`shakenfist/development` and have to live in this file for the
fleet criterion to read them; they sit inside wave 2's briefs,
and they are the smaller part of wave 2 rather than the whole of
it. Wave 1 is the rest, and the bulk of the file, because its
comments record which blind spots each check chose; the
block itself forbids shortening a file by deleting that kind of
comment. How the length divides between the three is not given
here as line counts, for the same reason the total is not:
`grep -n '^## '` prints the section boundaries and the
arithmetic off them is one subtraction, where a figure written
here would be a third baseline nothing bumps and nothing checks.
The seam a split would follow is wave 1's commands,
which belong in an executable script.
`tools/test-push-audit.sh` now extracts them from this file and
runs them on every pull request, which is the half of that move
that buys the testing; moving them out for good is a change to
`tools/` that this document does not make, and the commands would
still have to be readable here either way. So check 14 reports
this file on any change that touches it, which is the by-hand
ratchet the block asks for. Which of the eighteen checks that
suite exercises, and which it only extracts, is in
[docs/push-audit.md](docs/push-audit.md): read that before
editing a fenced block below, because an edit to a covered
command turns CI red and an edit to an uncovered one does not --
and because a covered command is not read by CI but run by it, as
shell, on a self-hosted runner, which is the other half of the
consequence and the reason that job may hold no secret.

A change that grows this file owes a sentence here, and the last
one did not leave one: check 14 reported the file, the growth was
accepted, and this paragraph stayed as it was -- which is a
baseline nobody bumped, the same defect it keeps finding in the
checks. So, this round. Check 9 gained two commands: the only
control in this repository on which branch `image-build.yml` may
publish from, and a grep for a rewritten `branches:` list, neither
of which existed anywhere -- not in wave 1, not in actionlint, not
in CodeQL. Checks 1, 10, 11 and 18 and the range rules gained a
paragraph each, and those are comment rather than command. They
are the kind of comment the paragraph above defends: a baseline
that had quietly gone wrong, a token list missing the one filename
its check exists to catch, a guard that read nothing, and a scope
narrower than its own title. Each of those was a check whose
silence nobody had compared against what a full read produces,
which is the one thing this file asks of every check in it, and
the enumeration is where the comparison is written down.

### The audit range

Every diff command below reads a range held in one variable,
`AUDIT_RANGE`. Run `git fetch origin` before anything else:
`origin/develop` is itself a cached ref that only advances on
fetch, so a clone left alone for a while would otherwise widen
the audit silently, even under the rules here.

The default, for work not yet merged, is `origin/develop...HEAD`.
Every command is written
`git diff "${AUDIT_RANGE:-origin/develop...HEAD}"`, with the
default inside the shell expansion rather than left for the
reader to export: an unset bare `$AUDIT_RANGE` diffs the working
tree instead, which is empty on a clean checkout, and every check
then passes over nothing.

Work that has already landed sets `AUDIT_RANGE` explicitly:

* a phase that landed as one merge commit sets
  `AUDIT_RANGE=<sha>^1..<sha>`, whose diff against the first
  parent is the whole of what that pull request put on
  `develop`;
* a plan whose phases landed as several merges splits the checks
  by what they read, rather than running everything once per
  merge -- at a dozen merges that is hundreds of command runs and
  dozens of sub-agents, and an audit that size gets truncated,
  which is a partial run that reports clean. The checks that read
  files whole (1, 2, 3's first command, 6, 7's `build.sh`, 8's
  first four commands, the first command of 9, 10 and 11, and 13)
  run once over the final tree, because they read the tip, not
  the range. A third kind sits between those two and belongs in
  neither: checks 4, 14 and 17 are range-selected and
  tip-evaluated. Each uses the range only to choose which files to
  look at -- the shell files a landing touched, the touched files
  long enough to measure, the documentation it touched -- and then
  reads those files as they stand at the tip, for whether they
  parse, how long they are and whether they were updated at all.
  Run once per merge they re-read the same tip file once for every
  landing that touched it and report the same answer each time,
  which is a finding per landing about one file and the cost this
  split exists to avoid. So they run once, over the union of the
  paths the merges touched, and that union goes in the report: a
  file is in scope because some landing touched it, and the
  property read is the tree's, not that landing's.
  The diff greps, and wave 2, run once per merge, which
  is where attribution matters: a hit has to be laid at the
  landing that introduced it. A spanning `<first>^1..<last>`
  range is not a substitute, because it also carries every
  unrelated commit merged in between and its hits cannot be
  attributed without that per-merge run;
* a phase that landed directly, with no merge commit, sets
  `AUDIT_RANGE=<first>^..<last>` -- **with the caret**. The
  bare `first..last` is the label the record carries, but
  `A..B` excludes `A`, so the diff that actually covers that
  label is one commit wider than the label reads. Drop the
  caret and the first commit of the phase falls silently out of
  the audit, which is where a version bump or a one-line
  configuration change tends to live.

Two rules about writing these commands, both of which have
already cost somebody a clean-looking audit:

**Every flag goes before `--`, never after it.** Everything
after `--` is a pathspec. A `--name-only` written past the
pathspec is not a flag at all: git reads it as one more path,
finds no file of that name, and prints the whole patch where a
file list was intended. This is a live defect in a sibling
runbook (shakenfist/development#309), where it printed 278 lines
of patch and read as a check that had run. Check every command
you add against this rule.

**The default branch here is `develop`.** Not `main`, and not
the `master` this repository used to have, which is gone from
the remote entirely -- an unpruned clone still answers to it,
ten commits behind, which reads as a repository several pull
requests less far along than it is. No command in this file may
name it.

One consequence matters for wave 2, because it is silent. A
sub-agent runs in its own shell and inherits nothing, so a brief
handed over with the expansion still in it expands to the
default -- which against already-landed work is the empty diff
these rules exist to prevent, and an empty diff reads as a clean
review. So the management session substitutes the concrete range
into each wave 2 brief rather than passing the expansion and
tells each agent which range it is reading. A report whose totals
do not match the range is run again rather than triaged: it is
the one check on this that does not depend on the agent noticing
its own mistake. The requirement to state the totals is carried
in each of the four briefs below, not only here -- a sub-agent
receives its brief and nothing else, so a control stated only in
this preamble would rest on the management session remembering to
append it by hand, which is what check 12 refuses to do with
redaction for the same reason.

For the same reason each brief **opens** with a literal
`The range you are reviewing is \`<RANGE>\`` line. A brief handed
over unsubstituted then says so in its own text, where the agent
reading it cannot miss it, rather than resting on the management
session having typed the range into the prose. That is the control
2a's command already gets for free by failing at the shell; the
other three briefs carry no command, so the marker is the only
thing that can fail for them.

## Wave 1: Mechanical checks

**Every command below is run, and its output reported, including
the ones that find nothing.** A check whose silence was never
observed is not a check -- it is a command nobody has seen work.
Several of these are expected to print nothing today, and that
is the result they are reporting.

"Today", here and in every check below, means 2026-11-28, with
`origin/develop` at 4444246: the counts, line numbers and expected
outputs were all measured there. A figure that no longer matches
is a signal to re-derive that baseline from the tree before the
change, not a finding against the change -- the difference may be
some earlier landing's, and only the baseline run can tell.

Two shapes of check appear below, and their silence means
different things. A check that greps the diff reports by printing,
and its silence is accounted for by the range totals in the setup:
no files in the range, no output. A check that parses a file whole
can instead stop matching that file and report nothing having read
nothing, which is indistinguishable from a pass. Every one of
those says what a full read produces, so that there is something
to compare against. Checks 2, 6 and 7 print a census of what they
parsed and fail below a floor; 4, 9 and 10 print a line per record
read, which is a census without a figure to set a floor against;
3, 8, 11 and 14 state here what a full read prints; and 13 asks
`--is-shallow-repository` directly rather than inferring it. A
check added later that reads a file whole states one of those too.

A `grep -n` over `git diff` output numbers the patch stream, not
the file. Checks 8, 9, 10, 11, 12, 15, 16 and 18 grep a diff, so
a "1053" transcribed from one of them resolves to nothing in the
tree and costs the next reader the re-derivation. A finding from
a diff grep is written down as the path and the matched text,
which is what locates it in the tip; the checks that read files
whole do print real line numbers, and those are the ones
quotable as `build.sh:241`.

Any check that prints a diff line can print a private name with
it, and the audit record ends up in a pull request on a public
repository. A long added line (check 15), a changed publish path
(check 18), a `set -x` region (check 11), a new suppression (check
16) and a `sudo` invocation (check 8) are all plausible carriers.
Check 12's discipline -- a path and a count leave the machine,
never the matching line -- is the floor for every check here and
not a property of that one, so the recorded output of any of them
is read before it goes anywhere public. Only check 12 can put that
reduction in the command rather than in this instruction, because
only check 12 knows which of the lines it printed are the private
ones.

One per-host setup step, once, before the first audit: check 12
reads the deployment's own hostnames from
`~/.sf-audit-private-names`, one extended regex per line. That
file is outside the repository and is never committed -- see
check 12 for why writing a private name into this file instead
would be the leak it exists to catch. Without it check 12 says
so and runs its other two patterns.

These commands are bash, not POSIX `sh`. They use process
substitution, `${var:?message}`, `read -r -d ''` and
`PIPESTATUS`, none of which dash has, so run them in bash -- and
not under `set -e`. Several greps exit 1 when they find nothing,
which is the result they are reporting, and checks 6, 7 and 9
exit non-zero when they report a finding, including inside their
own controls, where the finding is the point. That is why
`tools/test-push-audit.sh` runs each extracted block as a child
`bash` and asserts what it printed rather than what it exited
with: a fenced block's status is whatever its last line returned,
which is often a cleanup.

The awk programs in checks 6 and 7 are single-quoted, so nothing
inside them -- their own comments included -- may contain an
apostrophe. An odd one ends the quoted string and the block fails
to parse, which is loud; a pair of them hands the span between to
the shell, which is not, and a `$` or a backtick in there would
then expand before awk ever saw it. Editing a comment in one of
those programs is the way that happens.

They assume a GNU userland as well as bash -- GNU `grep`, `awk`,
`coreutils` and `git`. Most of that would fail loudly on a BSD or
macOS host, but one case does not: check 8's self-assignment grep
uses an ERE back-reference (`\2`), which POSIX does not define for
`grep -E` and which a BSD grep reads as a literal `2`. It then
matches nothing and reads as a pass, which is this file's own
worst failure class. `grep -c` returning a bare count with `-f`,
`xargs -0r`, `comm`, `sort -rn` and `git grep -I` are
GNU/Linux-shaped the same way. The Debian build host and the
hosted runners both are a GNU userland; run the audit on one of
them. `tools/test-push-audit.sh` asserts GNU `awk` and GNU `grep`
before it runs any of these commands, so the suite cannot report
them broken on a host they were never written for -- but that
guard is in the suite and not in this file, and an auditor
pasting a block into a shell is not covered by it.

**Every command below is run from the repository root.** Git
resolves a pathspec against the current directory, so from a
subdirectory the bare `-- .` of checks 4, 14 and 16, the
`'build.sh'`, `'tools/*.sh'` and `'elements/*'` globs of checks 3,
5, 7, 8, 11, 15 and 18, and check 8's `git grep` inventory all
match nothing and print nothing -- which is also what they print
when they pass, the failure class this whole wave is arranged
around. The bare file names are the same assumption and mostly
fail loudly on it: the setup's read of `.pre-commit-config.yaml`,
check 2's `tools/run-tests.sh`, `build.sh` in checks 3, 6, 7 and
8, and check 10's `open` of a workflow path each error or
traceback, and check 9's glob reports its own empty case as
FORBIDDEN. The setup below therefore moves to the root and records
where that was, so the precondition is established and reported
rather than assumed -- and a check copied out of this file and run
on its own is run from the root for the same reason.

First, the setup the checks below depend on:

```
# The repository root, where every command below assumes it is.
# Established here rather than asked of the auditor, because a
# subdirectory makes most of wave 1 print nothing and printing
# nothing is what a pass looks like. Both values are echoed: if
# the cd fails they differ, which is the only way the failure is
# visible without set -e. Record this line beside the three
# below.
AUDIT_ROOT="$(git rev-parse --show-toplevel)"
cd "${AUDIT_ROOT:?not inside a git work tree}" || \
    echo "AUDIT: cd to the repository root failed; stop here"
echo "AUDIT_ROOT=${AUDIT_ROOT} PWD=${PWD}"

# origin/develop is a cached ref: without this a stale clone
# widens the audit silently, even under the range rules above.
# A fetch that fails -- offline host, expired credential -- leaves
# that stale ref exactly where it was, and the range totals below
# are then non-zero and plausible, so nothing downstream reads as
# wrong. The error goes to stderr, which the wave's reporting rule
# already requires to be read, but the guard puts it in the
# recorded output beside everything else. The two lines after it
# pin which commit the audit was scoped against: a sha and a
# commit date are comparable against the remote by eye, which is
# what makes this precondition observed rather than assumed. With
# an explicit AUDIT_RANGE they are context rather than the scope,
# and the fetch still matters, because the clone has to hold the
# shas that range names. Record all three beside AUDIT_ROOT.
git fetch origin || \
    echo "AUDIT: fetch failed; origin/develop may be stale, stop here"
git rev-parse origin/develop
git log -1 --format=%cI origin/develop

# The range, and how much is in it. Record all three lines in the
# report: they are wave 1's equivalent of the totals every wave 2
# report has to state. An unset or mistyped range is an empty
# diff, and an empty diff makes every check that reads the diff
# rather than the tip print nothing -- which is also what each of
# them prints when it passes. Zero files or no shortstat line
# means the range is wrong, not that the change is clean: fix the
# range and start again.
echo "AUDIT_RANGE=${AUDIT_RANGE:-origin/develop...HEAD}"
git diff --shortstat "${AUDIT_RANGE:-origin/develop...HEAD}"
git diff --name-only "${AUDIT_RANGE:-origin/develop...HEAD}" | wc -l

# The pinned shellcheck, and PyYAML for checks 9 and 10, in a venv of
# their own. A different shellcheck finds a different set of
# things, so the audit uses the version the pre-commit hook uses,
# read from .pre-commit-config.yaml rather than restated here:
# renovate bumps the hook's rev in that file and cannot see this
# one. PyYAML is a range rather than an exact pin, which is the
# mirror image of the same reasoning: any 6.x reads a trigger set
# or a permissions mapping identically, so an exact version here
# would be a baseline
# nothing bumps and nothing checks, which is the kind this file
# argues against -- but a bare `pyyaml` is not what that argument
# asks for either, since it installs a future 7.x whose loader
# check 9 has never been run against, and gives no floor. The
# range says what is actually known. The
# ":?" guards make an empty read or a failed mktemp stop the
# command that uses it, rather than install whatever pip picks or
# build the venv at /venv. One consequence of deriving rather than
# restating: the version installed is the one the branch under
# audit chose, out of a file that branch may have edited. That is
# right for the pre-push use this file is written for, where the
# branch is your own work. Pointed at someone else's branch, read
# the rev before running the install.
SHELLCHECK_REV="$(awk '/shellcheck-py\/shellcheck-py/ { f = 1 }
    f && /rev:/ { sub(/^v/, "", $2); print $2; exit }' .pre-commit-config.yaml)"
AUDIT_VENV="$(mktemp -d)"
python3 -m venv "${AUDIT_VENV:?mktemp failed}/venv"
"${AUDIT_VENV}/venv/bin/pip" install --quiet \
    "shellcheck-py==${SHELLCHECK_REV:?no shellcheck-py rev in .pre-commit-config.yaml}" \
    'pyyaml>=6,<7'
SHELLCHECK="${AUDIT_VENV}/venv/bin/shellcheck"
PYTHON="${AUDIT_VENV}/venv/bin/python3"
```

### 1 and 2: lint and the suites

```
# 1. Everything ci.yml's lint job runs on every pull request,
# which is whatever .pre-commit-config.yaml configures: read that
# rather than a list here, for the reason the shellcheck pin is
# derived from it below. Today it is actionlint over
# .github/workflows/, the pinned shellcheck over build.sh and
# tools/, skillsaw over the agent context, the whitespace hooks,
# check-yaml, check-merge-conflict and check-added-large-files --
# the last at --maxkb=1024 --enforce-all, and the only thing
# standing between this repository and a committed image. The
# --enforce-all is what makes that sentence true: without it the
# hook measures only the files a commit adds, so run over an
# already-committed tree it prints "(no files to check) Skipped",
# which reads exactly like a hook that ran and found nothing. A
# guard whose silence is indistinguishable from a pass is the
# failure class this wave is arranged around, and this one was on
# the wrong side of it. It is the same command
# there, so a failure here is a failure there. The whitespace hooks
# rewrite files in place: run it on a committed tree, and treat
# anything it modifies as a finding to commit before going on.
pre-commit run --all-files

# 2. The unit suites, with their counts on screen. pre-commit
# does not run them -- ci.yml runs them as a separate job -- so a
# clean pre-commit says nothing about them. Eleven suites and
# 282 checks pass today. Read the counts rather than the exit
# status: every suite extracts the region of build.sh, of the
# element or of this file that it tests out of the shipped file at
# run time, so that it tests what actually ships, and a suite
# whose extraction stops matching tests nothing. A count that
# falls without a suite being deleted is that.
#
# The runner prints each suite's count and no total, so the awk
# sums them -- keyed on the runner's own "=== <name>" marker and
# not on the count pattern. Keyed on the pattern it counted
# matching lines as suites, so a suite that ever echoed a per-case
# or per-group count in the same wording would be summed into the
# total and counted as another suite: the derived total rises,
# which hides a real fall somewhere else under it, and the suite
# count the exit condition gates on stops being a count of suites.
# Keyed on the marker, the last count line inside a suite's block
# is that suite's verdict, an earlier one is named rather than
# summed, and a suite that printed no count at all -- a crash
# before its verdict line -- is named instead of quietly leaving
# the total a suite's worth lower. 0 passed is named too, being
# the invariant the exit condition actually rests on, and the
# floor of eleven suites is the figure it states: a marker that
# stops matching is then loud, rather than reporting a clean
# total over nothing attributed to anything.
#
# The marker pattern is the whole of what run-tests.sh emits, not
# its "=== " prefix: the runner globs test-*.sh and echoes the
# basename, so the marker is "=== " followed by that name and
# nothing else. A bare prefix made the marker count something a
# suite could inflate -- a suite that ever printed a line starting
# "=== " would be counted as another suite and would flush the
# real one early, so it could hold the total above a floor a
# deleted or no-longer-extracting suite had taken it below, which
# is the same failure as keying on the count pattern. Anchored,
# the only thing that can produce a marker is the runner, and
# name = $2 is right by construction because the pattern forbids a
# space. If a suite is ever named outside the glob the pattern
# reads, its marker goes unread and the floor is what says so.
# The verdict comes back as an exit status
# as well, echoed on the line after, so reading it does not depend
# on reading the text. The pipe would put tee's status in $?, so
# the runner's own comes back out of PIPESTATUS[0] on the line
# after: report that line beside the total. Reading "All suites
# passed." out of a long scroll is the observational verdict this
# file holds the rest of its checks away from.
#
# The output goes through a temporary file rather than
# `tee /dev/stderr`, which cannot be used here: tee opens its
# arguments with O_TRUNC, and /dev/stderr is the audit's own log
# whenever the auditor does the sensible thing and runs wave 1 as
# `... > audit.log 2>&1`. That truncates the log to nothing and
# restarts it at check 2, taking the range totals and check 1
# with it -- a silent loss of exactly the evidence the rule at
# the top of this wave requires to be recorded.
run_tests_log="$(mktemp)"
tools/run-tests.sh | tee "${run_tests_log:?mktemp failed}"
echo "run-tests.sh exit: ${PIPESTATUS[0]}"
awk -v floor=11 '
    function flush() {
        if (name == "") return
        markers++
        if (seen == 0) {
            printf "NO COUNT: %s printed no \"N passed, N failed\" line\n", name
            bad = 1
            return
        }
        if (seen > 1) {
            printf "EXTRA COUNTS: %s printed %d count lines; the last was read as its verdict\n", \
                name, seen
            bad = 1
        }
        if (lp + 0 == 0) {
            printf "ZERO: %s reported 0 passed; its extraction tests nothing\n", name
            bad = 1
        }
        p += lp; f += lf; suites++
    }
    /^=== test-[^[:space:]]+\.sh$/ { flush(); name = $2; seen = 0; next }
    / passed, [0-9]+ failed\.?$/ {
        if (name == "") {
            printf "UNATTRIBUTED: a count line outside any suite: %s\n", $0
            bad = 1
            next
        }
        seen++; lp = $1; lf = $3
    }
    END {
        flush()
        # Both counters, because the floor is checked against the
        # marker count and only the marker count: a suite that
        # crashed before its verdict line is a marker without a
        # verdict, so printing the verdict count alone would show
        # one number on screen while the clause below gated on
        # another, and an auditor reading the exit condition
        # literally could not tell which had failed.
        printf "%d suite marker(s), %d with a verdict: %d passed, %d failed\n", \
            markers, suites, p, f
        if (markers < floor) {
            printf "EXTRACTION FAILED: %d suite marker(s) against a floor of %d; run-tests.sh no longer reports as expected\n", \
                markers, floor
            bad = 1
        }
        exit (bad ? 1 : 0)
    }
' "${run_tests_log}"
echo "check 2 verdict exit: $?"
rm -f "${run_tests_log:?}"
```

### 3 to 5: the shell itself

```
# 3. build.sh under the pinned shellcheck. It reports zero
# findings today, so any finding at all is the change's.
"${SHELLCHECK}" -x build.sh

# Then the touched tools/ scripts at default severity. Scoped to
# what the diff touched because the whole directory is already
# clean under the hook, and a finding on an untouched file is
# backlog rather than a finding against this change.
git diff --name-only -z --diff-filter=d \
    "${AUDIT_RANGE:-origin/develop...HEAD}" -- 'tools/*.sh' | \
    xargs -0r "${SHELLCHECK}" -x

# 4. Syntax of every touched shell file. This is the only
# syntax gate the element hooks get: the pre-commit shellcheck
# deliberately excludes elements/, because that directory is
# diskimage-builder element data with its own conventions. The
# eleven hooks in it are #!/bin/bash scripts that run as root
# inside a chroot, and a typo in one is otherwise found by the
# nightly. The same directory also holds element-deps and
# package-installs.yaml files, which are data, so the shebang
# decides what is shell rather than the path -- bash -n on YAML
# passes or fails by accident -- and a file it skips is named,
# not silently passed.
#
# The shebangs it recognises are the sh family bash -n can
# actually parse, by exact basename: sh, bash, dash and ksh.
# Anything else -- a #!/bin/zsh, a versioned #!/usr/bin/ksh93, a
# non-shell interpreter -- is named as unchecked rather than
# handed to bash -n, which would fail it on syntax bash does not
# share and so report a defect that is not there. Nothing in the
# tree carries a non-bash shebang today, so a named shell file
# here is the change's.
#
# A file that parses is named too, not only a file that is
# skipped. Every path the loop sees comes out of it on one line or
# the other, so the output is a census rather than a list of
# exceptions: a shebang grep that stopped matching routes
# everything to the else branch, which is loud, but the quiet
# direction -- a pathspec or a `--diff-filter` that stopped
# selecting -- shows only as parsed lines that are no longer
# there. This is the rule the wave-1 preamble states for every
# check that reads a file whole.
#
# There is deliberately almost no pathspec: a script added
# anywhere else -- a new top-level file, a .github/ helper, a
# tools/ file without the .sh suffix -- is otherwise never
# parsed, and only the shebang can tell which. Everything else
# the diff touches is either parsed or named as skipped, so the
# list is longer than the three locations gave but nothing
# vanishes from it. The two exclusions are the plans, and
# diskimage-builder-patches for the reason check 14 gives: it is
# carried upstream text this repository does not author, and a
# diff that touches a patch file would otherwise name it as
# unchecked on every audit.
git diff --name-only -z --diff-filter=d \
    "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- . ':(exclude)docs/plans' ':(exclude)diskimage-builder-patches' | \
    while IFS= read -r -d '' f; do
        if head -n1 "${f}" | grep -qE '^#!.*[/ ](ba|da|k)?sh([[:space:]]|$)'; then
            bash -n "${f}" && echo "${f}: parsed"
        else
            echo "${f}: no shell shebang, not syntax-checked"
        fi
    done

# 5. A new "# shellcheck disable" and the lines above it. The
# reason goes on the preceding line, as build.sh's two do, or
# after the directive, as tools/'s do; a suppression with
# neither is a blanket disable in disguise, and the reason is
# what a later reader needs in order to tell a deliberate
# word-split from a quoting bug. -U3 and a three-line buffer
# rather than -U1: a multi-line rationale sits two or three
# unchanged lines above the directive, and with one line of
# context such a suppression prints a blank or unrelated line and
# reads as reason-free, which costs a re-derivation against the
# file every time. The diff's own headers are not buffered, and
# they also empty the buffer. Skipping a header without clearing
# it leaves the previous hunk's -- or the previous file's -- last
# three lines in p, so a directive that is the first added line of
# a new hunk prints those as its rationale: a reason-free
# suppression reading as a reasoned one, which is the -U1
# misreading inverted and worse, because it points at real code.
# Every hunk body is preceded by an @@ line, so clearing there is
# what makes the buffer empty at every boundary rather than at the
# ones a reader thought of. Whole-array delete is a GNU awk
# extension, which the preamble already requires.
#
# The two file-header alternatives carry their path prefixes
# because a bare `+++ ` or `--- ` is not only a header in this
# stream. A removed line whose own text begins `-- ` renders with
# the diff's minus as `--- `, and an added line beginning `++ `
# as `+++ `, so the loose form let content clear the buffer and a
# directive three lines below such a line printed as reason-free
# -- the -U1 misreading again, in the direction that cries wolf
# rather than the one that passes. Nothing in the tree has that
# shape today. @@, diff and index stay unanchored: a context line
# starts with a space and an added or removed one with its sign,
# so none of the three can occur as content at column zero, and
# the @@ before every hunk body is what keeps the buffer empty at
# the boundaries. A real header is followed by one anyway.
git diff -U3 "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- 'build.sh' 'tools/*.sh' 'elements/*' | \
    awk '/^(@@|diff |index )/ || /^(\+\+\+|---) (a\/|b\/|\/dev\/null)/ { delete p; next }
         /^\+.*# shellcheck disable/ {
             for (i = 1; i <= 3; i++) if (p[i] != "") print p[i]
             print
             print "--"
         }
         { p[1] = p[2]; p[2] = p[3]; p[3] = $0 }'
```

### 6: a release paired with the wrong element

This is the defect that published three images built from
bullseye while naming them Debian 12, for two years, and nothing
noticed because `DIB_RELEASE`, the element list and the image all
agreed with each other -- the only thing they disagreed with was
the name on the tin.

Each dispatch block at the end of `build.sh` sets an output path
under `/srv/sf-images/output/<label>/` and then calls
`build "${output}" <release> <python> "<elements>" [agent]`.
Three things in that pair of lines have to agree: the version in
the **label**, the **release** codename passed as the second
argument, and the **extras element** named in the element list.
The check below prints all three for every block and then
asserts the one invariant that holds without a hardcoded table.
It has two halves, keyed differently, and the difference is the
point:

* **A release determines the label version**, across every
  distro family. `bullseye` is version 11 whether the label is
  `debian`, `debian-docker`, `debian-gnome` or `debian-xfce`, and
  a numeric release is its own version. This is the half that
  catches the historical defect -- `bullseye` appearing with
  version 11 in one block and version 12 in another -- and
  keying it on the release alone is what makes it catch that
  defect even when the two blocks are in different families,
  which is the shape a variant drifting from its base would
  take.
* **A distro and release together determine the extras
  element.** The distro has to be in this key because the RHEL
  derivatives' release is a bare number rather than a codename:
  `rocky:9` is release `9`, and a second family sharing the
  number -- an `almalinux:9` with its own extras element -- is
  two correct blocks. Keyed on the release alone this half would
  print `MISMATCH` for them, and a check that fires on a correct
  block is the one an auditor learns to wave through.

The historical defect breaks both halves at once, which is what
its control below prints: `bullseye` with versions 11 and 12, and
`debian`/`bullseye` with both `debian-old-extras` and
`debian-12-extras`.

It reads `build.sh` whole rather than the diff, because the
property is a relation between blocks and a diff that touches
one block does not show the others.

```
# 6. Label version, release codename and extras element for
# every dispatch block, and any codename that pairs with more
# than one of either. A build call with no output= of its own
# since the previous one is reported as UNPAIRED rather than
# borrowing the previous block's label, which would print a
# plausible row and test the invariant against the wrong version.
# A line naming two extras elements is reported as MULTIPLE and
# keyed into neither half, for the same reason: the row would
# show only the first, and keying the distro|release -> extras
# half on a value the check has just said it cannot determine
# would either name the wrong element in a MISMATCH or suppress
# a real one by claiming agreement. A label with no :version is
# reported as UNVERSIONED and keyed into neither half either:
# keying the invariant on the empty string it derives would
# print a MISMATCH naming an empty version, which reads as the
# check malfunctioning rather than as what it found. All three
# malformed-input reports therefore behave the same way -- say
# what is wrong with the line, and do not let it vote.
#
# The END block walks the keys in the order the file first showed
# them, not awk's hash order, so the MISMATCH lines and the two
# values of a pair come out the same way on every host and the
# control's expected output below is comparable literally.
#
# The first argument is a floor on how many blocks the awk has to
# parse before its verdict means anything. If the build-call
# pattern stops matching -- a rename to build "${out}", a wrapper
# function, a different indent -- the awk records no rows, nothing
# is UNPAIRED because nothing was paired, and the END block prints
# the clean verdict having read nothing at all. That is a false
# clean on the one defect this check exists for, and the control
# cannot catch it: the control proves the awk still parses the
# shape the control hardcodes, not the shape build.sh has now.
# build.sh holds 34 dispatch blocks today, so its floor is 30; the
# control's own input is five well-formed blocks, so it passes 0
# and reads its census line instead.
check6() {
    # A non-numeric first argument means the floor was left off the
    # call, and the awk would then read stdin and hang rather than
    # report anything at all.
    case "$1" in '' | *[!0-9]*)
        echo "check6: the first argument is the floor, a number" >&2
        return 2 ;;
    esac
    # Exactly one file after the floor. Everything the awk carries is
    # per file and nothing resets it at a file boundary: the pending
    # label, the row count the floor is checked against, and the two
    # invariant tables. Two files would check one floor against their
    # sum, pair a release in one against a label version in the other,
    # and report it with an FNR and no FILENAME to say which file. A
    # second file is a caller error, not a wider audit.
    if [ "$#" -ne 2 ]; then
        echo "check6: exactly one file, or -, after the floor" >&2
        return 2
    fi
    # local, because wave 1 is run as a sequence of pasted blocks in
    # one interactive shell: a bare floor= here writes to the
    # auditor's own namespace. check7's loop variable is declared for
    # the same reason, and those two are every assignment wave 1
    # makes from inside a function body that could reach the
    # auditor's shell -- audit_private_hits assigns n inside a while
    # loop on the right of a pipe, which bash runs in a subshell, so
    # it cannot, and audit_gitleaks assigns nothing.
    local floor="$1"
    shift
    awk -v floor="${floor}" '
        /^ *output="\/srv\/sf-images\/output\// {
            label = $0
            sub(/^ *output="\/srv\/sf-images\/output\//, "", label)
            sub(/\/.*/, "", label)
            next
        }
        /^ *build "\$\{output\}"/ {
            if (label == "") {
                printf "UNPAIRED: build call at line %d has no output= of its own\n", FNR
                bad = 1
                next
            }
            release = $3
            extras = "none"
            if (match($0, /[a-z0-9-]+-extras/)) extras = substr($0, RSTART, RLENGTH)
            if (gsub(/[a-z0-9-]+-extras/, "&") > 1) {
                printf "MULTIPLE: build call at line %d names more than one extras element\n", FNR
                bad = 1
                label = ""
                next
            }
            distro = label
            sub(/:.*/, "", distro)
            if (label !~ /:/) {
                printf "UNVERSIONED: build call at line %d has label %s, which carries no :version\n", FNR, label
                bad = 1
                label = ""
                next
            }
            version = label
            sub(/^[^:]*:/, "", version)
            printf "%-22s %-10s %-18s %s\n", label, release, extras, version
            rows++
            skey = distro "|" release "|" version "|" extras
            if (!(skey in seen)) {
                seen[skey] = 1
                order[++n] = skey
            }
            label = ""
        }
        END {
            print ""
            printf "%d dispatch block(s) parsed.\n", rows
            if (rows < floor) {
                printf "EXTRACTION FAILED: %d parsed against a floor of %d; the awk no longer matches the file\n", \
                    rows, floor
                bad = 1
            }
            for (i = 1; i <= n; i++) {
                split(order[i], f, "|")
                if (!(f[2] in rv)) rv[f[2]] = f[3]
                else if (rv[f[2]] != f[3]) {
                    printf "MISMATCH: release %s pairs with label versions %s and %s\n", \
                        f[2], rv[f[2]], f[3]
                    bad = 1
                }
            }
            for (i = 1; i <= n; i++) {
                split(order[i], f, "|")
                key = f[1] "|" f[2]
                if (!(key in re)) re[key] = f[4]
                else if (re[key] != f[4]) {
                    printf "MISMATCH: distro %s release %s pairs with extras elements %s and %s\n", \
                        f[1], f[2], re[key], f[4]
                    bad = 1
                }
            }
            if (!bad)
                print "Every release pairs with one label version, and with one extras element per distro."
            exit (bad ? 1 : 0)
        }
    ' "$@"
}
check6 30 build.sh

# The control: the historical defect, a build call with no
# output= of its own, one naming two extras elements, a label
# with no :version, and two distro families sharing the bare
# release number 9. It must print, in this order, one UNPAIRED,
# one MULTIPLE, one UNVERSIONED, then a census of five dispatch
# blocks parsed, then two MISMATCH lines for the historical
# defect -- release bullseye with versions 11 and 12,
# then distro debian release bullseye with debian-old-extras and
# debian-12-extras -- and nothing at all for release 9 or for
# trixie, which are the two negative halves. A MISMATCH on
# release 9 means the extras key has lost its distro and the
# check now fires on correct blocks. A MISMATCH on debian trixie
# means the MULTIPLE line was keyed into the invariant on its
# first extras element after all: the second debian:13 block is
# a correct one, and it is there so that the exclusion is
# observed rather than assumed -- without it the MULTIPLE line
# is the only block of its distro and release, and the half it
# must not vote in has nothing to disagree with. The order is
# part of the expectation because the END block walks the keys
# as the file showed them; if it varies between runs, that
# ordering has been lost. The printed table has a row for every
# well-formed block and none for the three malformed ones.
# A clean verdict here means the awk has stopped matching
# build.sh's shape, and its clean verdict above means nothing.
# check6 exits non-zero on any of these, so it is called last in
# its pipeline and its status is expected.
printf '%s\n' \
    '    output="/srv/sf-images/output/debian:11/debian-11.qcow2"' \
    '    build "${output}" bullseye 3 "utilities debian-old-extras debian"' \
    '    output="/srv/sf-images/output/debian:12/debian-12.qcow2"' \
    '    build "${output}" bullseye 3 "utilities debian-12-extras debian"' \
    '    build "${output}" bookworm 3 "utilities debian-12-extras debian"' \
    '    output="/srv/sf-images/output/debian:13/debian-13.qcow2"' \
    '    build "${output}" trixie 3 "debian-12-extras debian-13-extras debian"' \
    '    output="/srv/sf-images/output/debian:13/debian-13-gnome.qcow2"' \
    '    build "${output}" trixie 3 "utilities debian-13-extras gnome-desktop"' \
    '    output="/srv/sf-images/output/rocky:9/rocky-9.qcow2"' \
    '    build "${output}" 9 3 "utilities rocky-extras debian"' \
    '    output="/srv/sf-images/output/almalinux:9/almalinux-9.qcow2"' \
    '    build "${output}" 9 3 "utilities alma-extras debian"' \
    '    output="/srv/sf-images/output/debian/debian.qcow2"' \
    '    build "${output}" sid 3 "utilities debian"' | \
    check6 0 -
```

Read the printed table as well as the verdict: 34 rows today, and
the census line above the verdict says how many the awk actually
parsed, which is what the floor is checked against. The invariant
cannot catch a block that is the only one of its release -- a new
distro added wrong is wrong consistently -- so for anything the
diff adds or changes, check the codename against the version by
hand. `verify-release` catches it at build time by comparing the
built image's `os-release` against the label, which is the other
half of this control; this is the half that catches it before a
build runs.

A `MISMATCH` is a question, not a verdict. If an image ever
deliberately pairs a codename with a second extras element -- a
variant that leaves the extras out, say -- that is recorded as an
accepted exception in a comment above the dispatch block it
belongs to, naming this check, so the next auditor can tell it
from a regression. The awk cannot read that comment, so the exit
condition below says what accepting one takes. Neither editing the
awk mid-audit nor waving the line through is the answer: the second
is how a real one gets past later.

### 7 and 8: values that do not survive to where they are read

```
# 7. An assignment whose value interpolates a variable assigned
# further down the same scope. The value is empty at that point
# and nothing says so, which is how an exported Loki URL came to
# be built from a variable set thirty lines later (#8, #22). Two
# scopes are read: the top level, and each function body as its
# own ordered scope.
#
# Reading only unindented lines was this check's own blind spot
# until now, because indentation is not function scope. Every
# export in build.sh is indented, inside build_one(), which is
# where this file's convention puts them and where its own
# comment says ${cwd} can only be known -- so the shape this
# check exists for could recur in the one region it never read.
# A planted export interpolating a variable assigned a hundred
# lines later, both inside build_one(), exits 0 on the scan this
# replaced.
#
# Inside a function body the order of the lines is the order of
# execution, but a function also reads variables its caller sets
# per call, and that is not a defect. So a function-scope finding
# needs both halves: the reference precedes the assignment, and
# the name is assigned nowhere else in the file. A name the top
# level or another function also assigns is skipped, which is the
# blind spot chosen here and why LOKI_URL and stop_reason -- each
# read inside a function and also assigned at the top level --
# and LOKI_JOB, read in push_log_to_loki() and set as an
# environment prefix by finish_run(), report nothing. The
# converse is skipped too, an in-function read of a name assigned
# only later at the top level, because whether the function runs
# before that line is not something the text says. trap bodies
# are skipped for the same reason. So are heredoc bodies, which are another language --
# build.sh's Loki shipper is Python at column zero, and its
# data=payload would otherwise read as a shell assignment -- and
# comment lines, where a $name is prose. A heredoc is recognised
# by its opener even on an indented line, which is where
# build.sh's is. Shipped scripts only -- a test fixture's heredoc
# is not this defect.
#
# Whether the opener was << or <<- decides where the terminator
# may sit: bash strips leading tabs before the terminator only
# for <<-, and for a plain << the word has to be at column zero.
# Accepting a tab-indented terminator for both would end the skip
# early on a heredoc body that happens to contain the word, and
# resume reading the body -- Python, in build.sh's case -- as
# shell, which is the false-positive class the skips exist for.
#
# The first two arguments are floors on how much the awk read,
# for the reason check 6 has one. This check's pass output used
# to be silence, which is also what it prints if its scan stops
# reading usefully -- a top level that became indented, or a
# heredoc skip that swallows the remainder -- and as with check 6
# the controls exercise their own input rather than build.sh's
# shape. So it always prints a census of what it read, one line
# per function body and one for the file, and fails outright
# below either floor.
#
# There are two floors rather than one because a single floor on
# the sum could be met by the function bodies alone while the top
# level read nothing, which is this wave's failure class wearing
# the census as cover. build.sh yields 15 top-level assignments
# and 11 references, and 133 across its eight function scopes, so
# its floors are 20 and 120; the touched tools/ scripts and the
# controls are too small and too various for either, and get 0, 0
# and their census lines.
#
# Three further reports exist because a scan that silently stops
# scoping functions is the same silence as a pass. A line that
# looks like a function opener but was not scoped fails the
# check: the loose count and the strict one are derived
# separately, so a drift in the strict pattern is reported rather
# than inferred. A function body never closed at column zero
# fails too, because its lines were read and never checked. A
# one-line function at column zero reports as never closed, which
# is loud and wrong rather than quiet and wrong; nothing here has
# one. The converse is the blind spot left: a column-zero } inside
# a function body that is not its closer ends the scope early, and
# the rest of the body is then read as top level. Only heredocs
# put one there today and those are skipped, and the function-body
# floor is what would notice, because an early close moves lines
# out of the count rather than into it.
#
# The assignment scan removes quoted spans and anchors each name
# to a word boundary, so --preserve-env=A does not record an
# assignment of env and "net.ifnames=0" does not record ifnames.
# It still reads a leading export, declare, local, readonly or
# typeset, the A=1 B=2 cmd prefix chain, and an assignment inside
# a compound command such as `if ! staging=$(mktemp -d)`. A false
# name here is not loud: it would mask a later real finding for
# that name, which is why the anchoring is worth the lines. It
# reports no findings today, so anything beyond the census lines
# is the change's.
check7() {
    # A non-numeric floor means one was left off the call, and the
    # awk would then read stdin and hang rather than report anything
    # at all. The loop variable is local for check 6's reason: a bare
    # a= here would outlive the pasted block in the auditor's shell.
    local a
    for a in "$1" "$2"; do
        case "${a}" in '' | *[!0-9]*)
            echo "check7: the first two arguments are floors, both numbers" >&2
            return 2 ;;
        esac
    done
    # Exactly one file after the floors. With the file left off, the
    # awk is handed -v F= and an empty file name, and gawk ignores an
    # empty argument and reads stdin instead: `check7 20 120` hangs at
    # a terminal, and inside an audit whose stdin is a file or a pipe
    # it reports a census of whatever that was, under an empty file
    # name. Measured on GNU Awk 5.2.1 -- it does not fail on the empty
    # name, so this is check 6's reason for the same guard rather than
    # a tidier error message. A second file is the other half: this
    # awk names "$3" in every line it prints and resets nothing at a
    # file boundary, so the second would go unread while the census
    # line spoke as though it had covered the pair.
    if [ "$#" -ne 3 ]; then
        echo "check7: exactly one file after the two floors" >&2
        return 2
    fi
    awk -v F="$3" -v floor="$1" -v fnfloor="$2" '
        # One scope per call: "" for the top level, the function name
        # inside a body. References and assignments are recorded
        # against the scope, and owner/nscope track whether a name is
        # assigned in more than one of them.
        function scan(line, scope,    s, n) {
            s = line
            while (match(s, /\$\{?[A-Za-z_][A-Za-z0-9_]*/)) {
                n = substr(s, RSTART, RLENGTH); gsub(/[$\{]/, "", n)
                if (!((scope, n) in ref)) { ref[scope, n] = FNR; nref[scope]++ }
                s = substr(s, RSTART + RLENGTH)
            }
            # Quoted spans go before the assignment scan so that a
            # value cannot contribute names: see the comment above on
            # net.ifnames=0. References were taken from the whole
            # line above, so an interpolation inside a quoted value
            # still counts.
            s = line
            while (sub(/"[^"]*"?/, " ", s) || sub(/\047[^\047]*\047?/, " ", s))
                ;
            while (match(s, /(^|[ \t;&|(!])[A-Za-z_][A-Za-z0-9_]*=/)) {
                n = substr(s, RSTART, RLENGTH - 1)
                sub(/^[ \t;&|(!]/, "", n)
                if (!((scope, n) in asgn)) {
                    asgn[scope, n] = FNR
                    nasgn[scope]++
                    # Recorded in the order the file showed them, for
                    # the reason check 6 records its own: a bare
                    # for (k in asgn) walks the gawk hash order, so a
                    # file with two or more findings reports them in a
                    # different order on each host and each run, and
                    # the expected output of a control could not then
                    # be compared strictly. Both controls below plant
                    # a single finding, so nothing here would have
                    # noticed.
                    aorder[++na] = scope SUBSEP n
                }
                if ((n in owner) && owner[n] != scope) nscope[n] = 2
                else if (!(n in nscope)) nscope[n] = 1
                owner[n] = scope
                s = substr(s, RSTART + RLENGTH)
            }
        }
        in_doc { if ($0 ~ (dash ? "^\t*" term "$" : "^" term "$")) in_doc = 0; next }
        /^[ \t]*#/ { next }
        !/\(\(/ && match($0, /(^|[^<])<<-?[ \t]*["\047]?[A-Za-z_][A-Za-z0-9_]*/) {
            term = substr($0, RSTART, RLENGTH)
            dash = (term ~ /<<-/)
            sub(/^[^<]*<<-?[ \t]*["\047]?/, "", term)
            in_doc = FNR
        }
        # Matched loosely on purpose, and below the heredoc and comment
        # skips so that neither can inflate it: this is the independent
        # half of the opener cross-check in END, independent in the
        # pattern rather than in what it reads. The two differ in
        # anchoring and in requiring a name, not in paren spacing: the
        # strict pattern accepts `foo ( ) {`, so a loose pattern
        # wanting the parens adjacent would count a correctly scoped
        # function at zero and fail the cross-check with a message
        # saying the scoping had drifted when it had not. Nothing in
        # the tree is written that way today, and the direction is the
        # loud one, but it would send the next auditor to debug the
        # wrong thing.
        /\([ \t]*\)[ \t]*\{/ { loose++ }
        match($0, /^(function[ \t]+)?[A-Za-z_][A-Za-z0-9_]*[ \t]*\([ \t]*\)[ \t]*\{/) {
            if (fn != "") {
                printf "%s: function %s() opened at line %d is still open at line %d\n", \
                    F, fn, fnline, FNR
                bad = 1
            }
            fn = $0
            sub(/^function[ \t]+/, "", fn)
            sub(/[ \t]*\(.*$/, "", fn)
            fnline = FNR
            scopes++
            next
        }
        fn != "" && /^\}/ {
            printf "%s: %s(): %d assignment(s) and %d reference(s) read\n", \
                F, fn, nasgn[fn], nref[fn]
            fnbodies += nasgn[fn] + nref[fn]
            fn = ""
            next
        }
        fn != "" {
            if ($0 ~ /^[ \t]*trap /) next
            scan($0, fn)
            next
        }
        /^[ \t]/ || /^[ \t]*trap / { next }
        { scan($0, "") }
        END {
            if (fn != "") {
                printf "%s: function %s() opened at line %d is never closed at column zero; its body was read but never checked\n", \
                    F, fn, fnline
                bad = 1
            }
            printf "%s: %d top-level assignment(s) and %d reference(s) read, plus %d across %d function scope(s)\n", \
                F, nasgn[""], nref[""], fnbodies, scopes
            if (loose != scopes) {
                printf "%s: EXTRACTION FAILED: %d line(s) look like a function opener but %d scope(s) were entered\n", \
                    F, loose, scopes
                bad = 1
            }
            if (nasgn[""] + nref[""] < floor) {
                printf "%s: EXTRACTION FAILED: %d read at the top level against a floor of %d; the awk no longer matches the file\n", \
                    F, nasgn[""] + nref[""], floor
                bad = 1
            }
            if (fnbodies < fnfloor) {
                printf "%s: EXTRACTION FAILED: %d read inside function bodies against a floor of %d; the awk no longer matches the file\n", \
                    F, fnbodies, fnfloor
                bad = 1
            }
            if (in_doc) {
                printf "%s: heredoc opened at line %d is never closed by %s; nothing after it was read\n", \
                    F, in_doc, term
                bad = 1
            }
            for (i = 1; i <= na; i++) {
                split(aorder[i], p, SUBSEP)
                if (!((p[1], p[2]) in ref)) continue
                if (ref[p[1], p[2]] >= asgn[p[1], p[2]]) continue
                # At the top level the order is the order. Inside a
                # function body it is only a finding if no other
                # scope assigns the name, because a caller that sets
                # it per call is correct.
                if (p[1] == "") {
                    printf "%s: %s is used at line %d and first assigned at line %d\n", \
                        F, p[2], ref[p[1], p[2]], asgn[p[1], p[2]]
                    bad = 1
                } else if (nscope[p[2]] == 1) {
                    printf "%s: %s is used at line %d and first assigned at line %d, both inside %s()\n", \
                        F, p[2], ref[p[1], p[2]], asgn[p[1], p[2]], p[1]
                    bad = 1
                }
            }
            exit (bad ? 1 : 0)
        }
    ' "$3"
}
check7 20 120 build.sh
# -z and read -d '' for the same reason as checks 3 and 4: an
# unquoted $(git diff ...) splits a path on whitespace and
# glob-expands it.
git diff --name-only -z --diff-filter=d \
    "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- 'tools/*.sh' ':(exclude)tools/test-*.sh' | \
    while IFS= read -r -d '' f; do
        check7 0 0 "${f}"
    done

# The control: the #22 shape, then a heredoc body and a comment
# that each mention a variable assigned further down, then a
# plain << body holding a tab-indented copy of its own
# terminator -- which bash does not treat as the terminator, so
# the skip has to run on to the column-zero one. It must report
# its census line, then BAR used at line 1 and first assigned at
# line 2, and nothing else: a report of late or patch means the heredoc or the
# comment is being read as shell, and a report of sneak means an
# indented terminator ended a non-dash heredoc early. check7
# exits non-zero when it reports anything, so this call's status
# is expected too.
control="$(mktemp -d)"
printf '%s\n' \
    'export FOO="${BAR}/push"' \
    'BAR=1' \
    '    python3 << "PYEOF" || true' \
    'print("$late")' \
    'PYEOF' \
    '# a comment that mentions $patch' \
    'python3 << "PYTAB" || true' \
    'print("$sneak")' \
    $'\tPYTAB' \
    'print("$sneak")' \
    'PYTAB' \
    'late=1' \
    'patch=1' \
    'sneak=1' > "${control:?mktemp failed}/control.sh"
check7 0 0 "${control}/control.sh"

# The second control: the shape above moved inside a function
# body, which is the region the indentation skip used to hide,
# next to a global the caller sets and the body defaults. It must
# report its two census lines, then laterv used at line 3 and
# first assigned at line 4, both inside f(), and nothing else. A
# report of GLOBAL means the "assigned nowhere else" half of the
# function-scope test has gone, and so has the reason function
# bodies can be read at all. Silence altogether means they are
# not being scoped, which is what this check did before. check7
# exits non-zero when it reports anything, so this call's status
# is expected too.
printf '%s\n' \
    'GLOBAL=""' \
    'function f() {' \
    '    export DIB_X="file://${laterv}/x"' \
    '    laterv=$(pwd)' \
    '    if [ -z "${GLOBAL}" ]; then' \
    '        GLOBAL=default' \
    '    fi' \
    '}' > "${control:?mktemp failed}/control-fn.sh"
check7 0 0 "${control}/control-fn.sh"
rm -rf "${control:?}"

# 8. A sudo invocation that assumes an environment variable
# survives into it. sudo resets the environment, so every
# variable build.sh reads has to be named in --preserve-env or
# it is simply absent, and absent is not an error: with no
# publish target a publishing run refuses, and with no Loki URL
# the run ships nothing and says so once. The first three
# commands list what build.sh needs from the environment and the
# fourth every `sudo` followed by an argument in any tracked text
# file outside the plans, the extensionless element hooks
# included; compare by hand. A --no-push build legitimately needs
# none of them.
#
# "Followed by an argument" is the claim the pattern supports, and
# not the wider one that it finds every invocation: the trailing
# space is required, so a line-final `sudo \` continuation and an
# indirection such as `SUDO=sudo; $SUDO ...` are shapes it does
# not find. Neither occurs in the tree today. Widening the pattern
# to cover them costs more false positives than the two shapes are
# worth here, and an auditor who knows what the inventory does not
# cover can look; an auditor told it is complete cannot.
#
# The plans, this file and PLAN-TEMPLATE.md are excluded from the
# fourth command and from the fifth, because a runbook, a plan or
# a plan template describing the check is not an invocation of it.
# PLAN-TEMPLATE.md describes these same three failure modes and
# escapes the pattern today only because its "a `sudo` call" has a
# backtick where the pattern wants a space, which is not a
# property to rely on. All three need the exclusion, not just the
# inventory: run over a range that adds this file -- which is the
# range the first real audit of it uses -- the diff grep otherwise
# reports six of its own comment lines and its own git grep
# command, and a check that fires on its own source is the kind an
# auditor learns to wave through.
#
# The fourth is git grep, not grep -r, because grep -r walks the
# working directory rather than the tracked tree. On a host where
# the auditor has built before, a local diskimage-builder
# checkout, a venv or build output under the repository root
# floods the check with third-party hits and the baseline below
# does not survive the first such run. The audit is pre-push, so
# everything in scope is committed anyway, and git grep keeps the
# pathspec discipline the rest of the file uses. Both forms print
# the same nine lines on a clean checkout today.
#
# The first is the naming convention: SF_IMAGES_*, plus RSYNC_RSH,
# which build.sh never reads -- rsync does -- so only a name can
# find it. The convention is written down nowhere, so the second
# finds candidates without it: every upper-case name build.sh
# reads and never assigns. Today that is the three SF_IMAGES_
# names plus bash's own BASH_COMMAND, LINENO and PIPESTATUS, and
# a name outside both lists is the finding. The third covers what
# the second subtracts, a name assigned from itself -- X="${X:-d}"
# reads X from the environment even though the file assigns it.
# Its \2 is a GNU grep back-reference, which is the one command
# here that goes quiet rather than loud on a non-GNU grep: see the
# preamble.
# Today it prints line 241, where LOKI_URL is handed to the Loki
# shipper's environment, which is not an environment read.
grep -oE 'SF_IMAGES_[A-Z_]+|RSYNC_RSH' build.sh | sort -u
comm -23 \
    <(grep -oE '\$\{?[A-Z_][A-Z0-9_]*' build.sh | tr -d '${' | sort -u) \
    <(grep -oE '(^|[^A-Za-z0-9_])[A-Z_][A-Z0-9_]*=' build.sh | \
        grep -oE '[A-Z_][A-Z0-9_]*' | sort -u)
grep -nE '(^|[^A-Za-z0-9_])([A-Z_][A-Z0-9_]*)="?\$\{?\2([^A-Za-z0-9_]|$)' build.sh
git grep -nI -E '(^|[^a-z])sudo ' \
    -- . ':(exclude)docs/plans' ':(exclude)PUSH-AUDIT.md' \
    ':(exclude)PLAN-TEMPLATE.md'

# Added sudo invocations that preserve nothing, which is the
# shape to look at first. Counted per invocation, not per line:
# the filter this replaced dropped the whole line if
# --preserve-env appeared anywhere on it, so
# `sudo apt-get update && sudo --preserve-env=X ./build.sh` was
# suppressed although its first sudo is unguarded, and that
# two-sudo shape is already in the tree at gitleaks.yml. The
# match lets sudo be the first thing on the added line, which is
# what a top-level script line or a README command looks like.
# -E guards as well as --preserve-env does. What it still cannot
# see: a sudo whose environment dependency is on a continuation
# line, and whether the names given to --preserve-env are the
# ones the command actually reads -- check that by hand against
# the inventory above. Same pathspec as that inventory, for the
# reason given there.
git diff "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- . ':(exclude)docs/plans' ':(exclude)PUSH-AUDIT.md' \
    ':(exclude)PLAN-TEMPLATE.md' | \
    awk '/^\+/ {
        s = $0; n = 0
        while (match(s, /(^|[^a-z])sudo /)) {
            s = substr(s, RSTART + RLENGTH)
            if (s !~ /^(-E([ \t]|$)|--preserve-env)/) n++
        }
        if (n) printf "%d: %d unguarded sudo(s): %s\n", NR, n, $0
    }'
```

### 9 to 13: the workflow and the secrets

```
# 9. The trigger set of every workflow, and a trigger added to
# any of them. image-build.yml is the one that must stay
# dispatch-only: its header rules out every other trigger, now or
# later -- it names push, pull_request and schedule, and the
# reason it gives rules out pull_request_target and workflow_run
# with them. That reason is in the header: the job runs build.sh
# as root on a self-hosted VM whose runner holds a key reaching
# every node in the CI mesh, so code a fork can get onto one
# reaches the whole mesh. It is dispatch-only, which means only
# someone with write access can start it.
#
# The first command is the one to believe. It parses the files
# whole, not the diff, because a trigger that was already there
# is just as wrong, and it reads each trigger set as YAML rather
# than as text, so on: push, on: [push, workflow_dispatch] and a
# one-line mapping are all the same answer. PyYAML reads the bare
# key on as the boolean true, which is why both are looked up. A
# missing or empty trigger set is reported rather than crashing,
# and anything forbidden exits non-zero as well as saying so.
#
# It reads every workflow rather than image-build.yml alone for
# two reasons. pull_request_target and workflow_run are the two
# triggers that hand code from a fork a write-scoped context, so
# either is a finding wherever it sits -- and a diff grep can
# only see one that this range added, not one that landed before
# the baseline. And the inventory it prints is what a hit from
# the diff grep below is read against: which files already run on
# push, pull_request, schedule or issue_comment is a property of
# the tree, so the check derives it at run time instead of this
# file restating a list that goes stale on the next landing. The
# figure to compare against is the one the command printed, not a
# number written here.
#
# A FORBIDDEN on pull_request_target or workflow_run is a verdict
# wherever the trigger sits, and there is no false positive today:
# no workflow carries either. Should one ever legitimately need
# workflow_run -- a post-CI reporting workflow on a hosted runner,
# say -- that is recorded as an accepted exception in a comment
# above the trigger, naming this check, exactly as check 6's
# MISMATCH is, so the next auditor can tell it from a regression.
# Editing this Python mid-audit is not the answer; without the
# comment, wave 1 hard-fails with nothing saying why. The Python
# cannot read the comment either, so the exit condition states what
# accepting the FORBIDDEN takes.
#
# The diff grep then says which file gained a trigger in this
# range. In image-build.yml that is the first command's verdict
# restated. Elsewhere it is a question: a new workflow, in which
# case the whole trigger set is what to read, or a trigger added
# to a file that did not carry it, in which case the inventory
# above says what the file carried before. Check 10's diff grep
# already reads this directory whole for permissions keys.
#
# workflow_call is in the grep but not in FORK_WRITABLE, and the
# asymmetry is the point. It is the third route fork-authored code
# takes to a job -- a reusable workflow runs with its caller's
# trigger and context, so a workflow_call added to a file that
# touches the self-hosted runner is reachable from whatever
# triggers that file's callers -- but it is not forbidden in
# itself, because ci.yml legitimately calls one. So a hit is a
# question rather than a verdict, and the question is which
# workflows may now invoke the file: read the hit against the
# trigger inventory the first command printed, and if any caller
# carries a fork-writable trigger the gate is that caller, not
# this line. image-build.yml needs none of this, its dispatch-only
# test being an equality against ["workflow_dispatch"], so what
# the grep covers is the other workflows.
#
# Both suffixes are globbed. GitHub runs a workflow named .yaml as
# readily as one named .yml, so a *.yml glob left the one trigger
# gate in wave 1 blind to a legal file name -- and an empty glob
# is a finding in its own right, because no files at all is what a
# wrong working directory looks like and is also what a clean
# inventory looks like. The printed count is the census the
# preamble's rule asks of a check that reads files whole.
#
# DISPATCH_ONLY is asserted present before the loop, and that
# assertion is the point rather than a formality. The rule is
# keyed on a path, not on the runner-and-root property that earns
# it: the gate fires inside a test for the name, so a rename, or a
# deletion, would leave the glob still reading every other
# workflow, the inventory still printing their trigger sets,
# nothing FORBIDDEN
# and an exit of zero -- the strongest gate in wave 1 retired with
# no line of output to say so, which is this wave's whole failure
# class. The assertion makes its absence as loud as an empty
# directory. The other half of keying on a path is that a second
# workflow running build code as root under another name is not
# covered: add its path to the tuple, which is also what check 10
# needs and the only edit either takes. That conditional was the
# one silent case in wave 1. The rest of the name-keyed readers
# fail loudly where the name stops resolving -- check 10 opens its
# path outright and raises FileNotFoundError, and check 2, 3, 6, 7
# and 8 pass build.sh and tools/run-tests.sh to shellcheck, awk
# and grep, which error on a path that is not there.
#
# The other half of the trigger question is which branch the build
# may publish from, and it is asked here because it is asked nowhere
# else. image-build.yml gates publishing five times -- the
# images-publish environment the build job takes, the step that
# writes the credentials, the PUBLISH variable build.sh is handed,
# the step that removes the credentials, and the job that files
# issues for failed images -- and every one of them is an equality
# against one branch name. Nothing in this repository reads that
# name: not the trigger inventory above, not actionlint, not CodeQL,
# and not the diff grep below, which reported nothing over the
# landing that rewrote all five of these expressions and four
# branches: lists at once. The dangerous direction is a gate
# narrowed off the branch the nightly runs on. That run goes green
# and silent: environment evaluates to the empty string so no
# protection rule fires and the job takes no secrets, every publish
# step is skipped as a condition that was false, and the only
# detector left is the seventy-two hour freshness watchdog, which
# says the images are stale three days later rather than that the
# gate is wrong.
#
# So the branch is read out of the file and compared against the one
# git says the remote defaults to, rather than against a name
# written here -- a name here would be the baseline this file keeps
# arguing against, and it would have to be edited by the same change
# that moved the default. Three answers are findings: no gate at
# all, more than one branch named across the five, and one branch
# that is not the default. A fourth, an unreadable
# refs/remotes/origin/HEAD, is reported as UNCOMPARED and fails as
# well, because a clone with no default-branch pointer cannot answer
# the question and there is no third verdict between right and
# unread. git remote set-head origin -a writes it. What the
# comparison cannot see is a sixth publishing step added with no
# gate on it at all, so the number of gates found is printed beside
# the branch they name rather than only the verdict.
#
# The gate scan reads the file as text, not as YAML, because these
# expressions sit in five different places in the document -- a job
# key, two step keys, an env value and a job if -- and a reader that
# walked the structure would have to know all five to find them. It
# matches github.ref and github.ref_name, with or without the
# refs/heads/ prefix, so a gate rewritten into the other spelling is
# still read. The quotation marks around the branch are matched as
# any single character, because the program is inside a single-quoted
# shell string and cannot hold one: the cost is that a comparison
# against something which is not a quoted literal can be read as a
# branch name, which surfaces as an extra name and a FORBIDDEN rather
# than as a silence.
AUDIT_DEFAULT_BRANCH="$(git symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null)"
AUDIT_DEFAULT_BRANCH="${AUDIT_DEFAULT_BRANCH#origin/}"
echo "AUDIT_DEFAULT_BRANCH=${AUDIT_DEFAULT_BRANCH:-UNREADABLE}"
"${PYTHON}" -I -c '
import glob, re, sys, yaml

FORK_WRITABLE = ("pull_request_target", "workflow_run")
DISPATCH_ONLY = (".github/workflows/image-build.yml",)
# The branch the remote defaults to, read by the shell above, and the
# shape of a gate expression. The quotes around the branch are matched
# as any one character: this program is inside a single-quoted shell
# string, so it cannot contain one.
DEFAULT_BRANCH = sys.argv[1] if len(sys.argv) > 1 else ""
GATE = re.compile(r"github\.ref(?:_name)?[ ]*==[ ]*.(?:refs/heads/)?([A-Za-z0-9._/-]+).")
paths = sorted(glob.glob(".github/workflows/*.yml")
               + glob.glob(".github/workflows/*.yaml"))
print("workflows read: %d" % len(paths))
if not paths:
    sys.exit("FORBIDDEN: no workflow files found; wrong working directory?")
bad = False
for name in DISPATCH_ONLY:
    if name not in paths:
        print("FORBIDDEN: %s was not among the workflows read; its "
              "dispatch-only gate did not run" % name)
        bad = True
for path in paths:
    doc = yaml.safe_load(open(path)) or {}
    # PyYAML reads the bare key "on" as the boolean True.
    on = doc.get("on", doc.get(True))
    if isinstance(on, str):
        names = [on]
    elif isinstance(on, (list, dict)):
        names = sorted(on)
    elif on is None or on == {} or on == []:
        names = []
    else:
        # Not a trigger set this can read. Say so rather than raise:
        # a traceback halts the loop and the workflows after this one
        # go unread, which is the silent half of a loud failure.
        print("FORBIDDEN: %s has a trigger set this check cannot read: %r"
              % (path, on))
        bad = True
        continue
    print("%s: %s" % (path, " ".join(names) if names else "NO TRIGGER SET"))
    if not names:
        print("FORBIDDEN: %s has no trigger set at all" % path)
        bad = True
        continue
    if path in DISPATCH_ONLY and names != ["workflow_dispatch"]:
        print("FORBIDDEN: %s must be triggered by workflow_dispatch alone"
              % path)
        bad = True
    reachable = [n for n in names if n in FORK_WRITABLE]
    if reachable:
        print("FORBIDDEN: %s is triggered by %s" % (path, " ".join(reachable)))
        bad = True
for name in DISPATCH_ONLY:
    # A file that is not there was reported above; reporting it twice
    # would read as two findings.
    if name not in paths:
        continue
    gates = GATE.findall(open(name).read())
    branches = sorted(set(gates))
    print("%s: %d publish gate(s) naming %s" % (
        name, len(gates), " ".join(branches) if branches else "NO BRANCH"))
    if not gates:
        print("FORBIDDEN: %s gates publishing on no branch at all" % name)
        bad = True
    elif len(branches) > 1:
        print("FORBIDDEN: %s gates publishing on %d branches: %s"
              % (name, len(branches), " ".join(branches)))
        bad = True
    elif not DEFAULT_BRANCH:
        print("UNCOMPARED: %s gates publishing on %s, and"
              " refs/remotes/origin/HEAD could not be read, so nothing says"
              " that is the branch the nightly runs on" % (name, branches[0]))
        bad = True
    elif branches[0] != DEFAULT_BRANCH:
        print("FORBIDDEN: %s gates publishing on %s, not on %s, the branch"
              " the remote defaults to" % (name, branches[0], DEFAULT_BRANCH))
        bad = True
sys.exit(1 if bad else 0)
' "${AUDIT_DEFAULT_BRANCH}"
git diff "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- '.github/workflows/*' | \
    grep -nE '^\+([[:space:]]*(-[[:space:]]+)?(push|pull_request|pull_request_target|workflow_run|workflow_call|schedule|issue_comment)\b|on:)'

# Then the branch lists, which neither of the two commands above
# reads. A branches: list decides which pushes and which pull
# requests a workflow runs on at all, and narrowing one is how a
# workflow stops running without failing: the landing that moved this
# repository off its old default rewrote four of them, and nothing
# here reported it. Both sides of the diff are matched, because the
# interesting half of such a rewrite is the name that left. Both
# shapes are matched too: the key, which carries the names when the
# list is written flow style on one line, and a bare sequence item,
# which is where they sit in the block form -- there the key does not
# change at all, so a grep for it alone would read the rewrite as
# clean. The sequence alternative over-matches every plain scalar
# item in every list in the diff, which makes this a report to read
# against the trigger inventory above rather than a verdict, the way
# the grep before it reads. What none of this can print is a branch
# list that names no branch this repository has: that workflow simply
# never runs again, and a workflow that never runs reports nothing.
git diff "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- '.github/workflows/*' | \
    grep -nE '^[-+][[:space:]]*(branches(-ignore)?:|-[[:space:]]*[^[:space:]:]+[[:space:]]*$)'

# 10. Which job of image-build.yml can reach an issue-writing
# token -- that workflow and no other, which is a decision and not
# the reach of the question; the paragraph below the parse says
# what the rest of .github/workflows/ grants and why this check
# does not read it.
# The answer today is one job, report-build-failures, which
# runs on a hosted runner, runs no build code and needs only the
# automatic token. The build job runs untrusted upstream code --
# dib pulled from master nightly, plus distro packages -- as root
# on a self-hosted runner whose key reaches every node in the CI
# mesh, and an issue-writing token must not be reachable from it.
#
# It parses the YAML rather than grepping it, for the reason
# check 9 does. A grant written as a flow mapping --
# permissions: {issues: write} -- matches neither an anchored
# issues: key nor a write-all on the permissions line, so the grep
# this replaces printed its clean one-line baseline over a build
# job that had just been handed the token. That is the blind spot
# on: [push, workflow_dispatch] had in check 9, in the one wave-1
# check standing between that token and a root shell. Parsing also
# drops the grep's requirement that job keys be indented exactly
# two spaces.
#
# And it compares rather than only reporting, which the grep could
# not. A job's permissions: key overrides the top level outright,
# so the effective grants are the job's own where it has them and
# the top level's where it does not -- which is how a grant that
# moves up to the top level reaches the build job, and this says so
# by name rather than printing "(top level)" and leaving the
# inference to the reader. An issues: key, or a permissions: value
# this cannot reduce to a mapping of scope to level, is FORBIDDEN
# and exits non-zero on a job that runs anywhere but a
# GitHub-hosted runner, and GRANTED on one that does. The level is
# not the gate: issues: read on the build job is still the question
# this asks, and so is permissions: read-all, which grants it.
#
# A label it cannot recognise counts as self-hosted -- a runner
# group, a ${{ }} expression, a bare name. That direction is the
# deliberate one, so the check is loud about a shape it could not
# classify rather than clearing a job it never read, and it is the
# blind spot stated: a self-hosted runner carrying a label that
# looks hosted would read as hosted.
#
# The parse is scoped to image-build.yml, deliberately and not as
# an oversight: that is the workflow which runs untrusted upstream
# code as root. What that leaves out is written down here rather
# than left to be inferred from the scope, because a check titled
# for one file and read as covering a directory is the way a grant
# elsewhere stays unexamined.
#
# issues: write is granted five times in this repository. Two are
# at job level on a job this check or its reasoning already
# covers: image-build.yml's report-build-failures, which is the
# GRANTED line below, and image-freshness.yml's, which runs on
# ubuntu-latest and would read the same way. One is ci.yml's
# automated_reviewer, which has no runs-on at all because it is a
# `uses:` call of a reusable workflow. The last two,
# pr-re-review.yml and pr-retest.yml, grant it at workflow level,
# so every job of theirs inherits it, and both run on self-hosted
# labels -- and pr-retest.yml grants actions: write beside it,
# which is the scope that starts a workflow run. On the shape this
# check tests, those four jobs are exactly what it forbids.
#
# They are not findings, and the reason is a property of their
# trigger rather than of their permissions: both run on
# issue_comment, and GitHub runs an issue_comment workflow from
# the default branch's own copy of the file, whatever branch the
# comment is on. Fork-authored code cannot reach that token
# through them. So the control on those two is in check 9's
# territory -- a trigger added to either is what would break it --
# and it is check 9 that reads every workflow whole.
#
# Widening this parse to match is a change of its own rather than a
# glob: it would report those four jobs FORBIDDEN, all four
# legitimately, and automated_reviewer as SELF-HOSTED on a
# `uses:` call that has no runner at all. Doing that honestly
# needs a runner category for a reusable-workflow call and a third
# accepted-exception route on top of the two the exit condition
# below deliberately limits itself to. So the parse stays on the
# one file, the list above is what it does not read, and the diff
# grep below reports a permissions line added or moved anywhere in
# .github/workflows/. The gap that leaves is a grant that landed
# in one of those files before the audit range, which is what the
# list above closes by hand. That list is a hand-maintained
# baseline of the kind this file argues against, so it is written
# as names and reasons rather than as a count, and the one command
# that re-derives it is
# `git grep -n 'issues: write' -- .github/workflows/`: five hits,
# or the list is out of date.
#
# Today it prints the job census, the top level's contents: read,
# a line for each of the three jobs, and one GRANTED for
# report-build-failures on ubuntu-latest. No FORBIDDEN, no
# UNSCOPED, exit zero.
"${PYTHON}" -I -c '
import sys, yaml

PATH = ".github/workflows/image-build.yml"
HOSTED = ("ubuntu-", "windows-", "macos-")


def grants(node):
    # A permissions: value is a mapping of scope to level, or one of
    # the read-all/write-all words, or absent. Flow and block style
    # read the same once parsed, which is the point of parsing.
    if not isinstance(node, dict) or "permissions" not in node:
        return None
    p = node["permissions"]
    if isinstance(p, str):
        return {"(all)": p}
    if isinstance(p, dict):
        return dict(p)
    return {"(unreadable)": repr(p)}


def render(g):
    if g is None:
        return "no permissions key"
    return ", ".join("%s: %s" % (k, g[k]) for k in sorted(g)) or "(empty)"


def labels(job):
    r = job.get("runs-on")
    if isinstance(r, str):
        return [r]
    if isinstance(r, list):
        return [str(x) for x in r]
    if isinstance(r, dict):
        return [str(x) for v in r.values()
                for x in (v if isinstance(v, list) else [v])]
    return []


def hosted(job):
    labs = labels(job)
    return bool(labs) and all(lab.startswith(HOSTED) for lab in labs)


doc = yaml.safe_load(open(PATH)) or {}
jobs = doc.get("jobs")
print("%s: %d job(s) read" % (PATH, len(jobs) if isinstance(jobs, dict) else 0))
if not isinstance(jobs, dict) or not jobs:
    sys.exit("FORBIDDEN: %s has no readable jobs; wrong file, or YAML this cannot parse?" % PATH)
top = grants(doc)
print("(top level): %s" % render(top))
bad = False
for name in sorted(jobs):
    job = jobs[name] if isinstance(jobs[name], dict) else {}
    own = grants(job)
    eff = top if own is None else own
    print("%s: runs-on %s (%s), %s: %s" % (
        name, " ".join(labels(job)) or "(unstated)",
        "hosted" if hosted(job) else "SELF-HOSTED",
        "inherited" if own is None else "its own", render(eff)))
    if eff is None:
        # No permissions key on the job and none at the top level, so
        # the job carries the repository default token scope, which
        # this parse cannot read and which can include issues: write.
        # Continuing would exit zero on the one state where the
        # verdict depends on reading the census above rather than on
        # the exit status, which is what this check is built not to
        # do. It cannot fire while the top level grants contents:
        # read, so it says UNSCOPED rather than FORBIDDEN: what is
        # known is that the scope is unread, not that it is wrong.
        print("UNSCOPED: %s has no explicit permissions, so it carries the"
              " repository default token scope" % name)
        bad = True
        continue
    # An issues: key is reach whatever its level, because the level
    # is not the gate. So is either shape grants() could not reduce
    # to a mapping of scope to level: the blanket string form, where
    # read-all grants issues: read exactly as write-all does, and a
    # value that is neither a mapping nor a string at all. Keyed on
    # the two synthetic names grants() gives those shapes rather
    # than on a list of words, so a blanket word GitHub adds, or a
    # value this cannot read, is reach with no edit here. That is
    # the direction the runner classifier above already takes -- be
    # loud about a shape it could not classify rather than clear a
    # job it never read -- and a word list was the blind spot:
    # read-all exited zero over a build job it had just granted
    # issues: read, which is the whole failure class of this wave,
    # in the check whose own comment says the level is not the gate.
    reach = sorted(k for k in eff if k == "issues")
    reach += sorted("%s: %s" % (k, eff[k]) for k in eff
                    if k in ("(all)", "(unreadable)"))
    if not reach:
        continue
    if hosted(job):
        print("GRANTED: %s is granted %s and runs no build code" % (name, ", ".join(reach)))
    else:
        print("FORBIDDEN: %s is granted %s on a self-hosted runner" % (name, ", ".join(reach)))
        bad = True
sys.exit(1 if bad else 0)
'
# Matched on shape rather than on a list of scope names. The
# list this replaced held seven, and GitHub has more: it did not
# name security-events, which codeql-analysis.yml grants as
# write, nor checks, deployments, statuses, discussions, pages,
# attestations or repository-projects, so a scope added to an
# existing permissions: block in a workflow this check does not
# parse was reported by nothing. The second alternative
# over-matches any key: read|write|none mapping anywhere in the
# diff, which is a report to read against the inventory above and
# not a verdict, the same way check 9's diff grep reads.
git diff "${AUDIT_RANGE:-origin/develop...HEAD}" -- '.github/workflows/*' | \
    grep -nE '^\+[[:space:]]*(permissions:|[a-z-]+:[[:space:]]*(read|write|none)[[:space:]]*$)'

# 11. set -x, or an echo of a secret, anywhere near the
# publishing credentials. tools/publish-credentials.sh writes a
# private key and a pinned host key into the job's temporary
# directory and hands the next steps RSYNC_RSH and the rsync
# destination through GITHUB_ENV; none of it is ever an argument,
# because arguments show in a process listing. Under set -x the
# shell echoes the expanded value of every one of those, into a
# log -- and 2d's brief records that the build log is published
# beside the image with no masking.
#
# build.sh is in scope as well, because it is where
# publish_target is expanded into the rsync invocation and the
# prune listing, and because set -x is already an established
# idiom there, so another one would not look out of place. It
# holds one legitimate pair, lines 708 and 733 around
# disk-image-create, and that pair is the baseline: a third
# set -x in build.sh is the finding.
#
# elements/ is in scope for a sharper reason, and was not until
# this was written down. The disk-image-create call at build.sh:730
# runs under env -u of SF_IMAGES_PUBLISH_TARGET and RSYNC_RSH,
# which is two of the four variables image-build.yml:153 preserves
# through sudo: SF_IMAGES_LOKI_URL and SF_IMAGES_LOKI_TENANT stay
# in the environment every element hook and chroot scriptlet
# inherits, and check 12 treats the Loki destination as a private
# name on exactly the grounds that make it worth not tracing. There
# is already a pair in there -- elements/sf-agent/install.d/
# 80-sf-agent lines 39 and 115, around the venv build and the
# systemd unit -- so excluding the directory left a real xtrace
# region out of the inventory while checks 4, 5, 14, 15 and 16 all
# read it. Those two lines are part of the baseline, not a finding.
#
# So the first command prints seven lines today: two comments, the
# build.sh pair, the sf-agent pair, and the entry in
# tools/test-push-audit.sh's UNCOVERED array that records this check
# as one the suite does not exercise. That last one is the suite
# being matched by the check it documents: the reason it gives has to
# name the command to be a reason at all. It is not shell that runs.
# The array is bash, but its elements are check numbers and the
# pattern sits in the comment beside one of them, so there is no
# xtrace region and nothing for a credential to be traced through.
# It is carried in the baseline rather than excluded from the grep,
# because an exclusion keyed on that path would also hide a real
# set -x added to that suite -- which plants defects and runs
# commands extracted from this file, so it is a plausible place for
# one. An eighth line is the finding. The comments both say this
# must not happen, which is the answer.
#
# The scope is all of tools/, all of .github/workflows/ and all of
# elements/, not the three files the credentials pass through.
# tools/build-failure-issue.sh and tools/freshness-issue.sh each
# document "Requires GH_TOKEN in the environment" and run in jobs
# with issues: write, so a set -x added to either is the class
# this check exists for; neither interpolates the token into a
# command today, but a check scoped away from them cannot say so,
# because it never reads them. Widening is free -- the baseline
# above is unchanged -- and the diff grep gains two test-suite
# occurrences: tools/test-build-arguments.sh echoes publish_target
# out of a fixture and tools/test-publish-credentials.sh cats a
# fixture known_hosts, both against planted values rather than a
# secret. git grep rather than grep for the reason check 8 gives,
# and the whole of .github/workflows/ rather than a suffix glob,
# because GitHub reads .yaml as well as .yml.
#
# The diff grep's echo pattern carries publish_target in
# build.sh's own lower case as well as the environment's upper
# case. That has one accepted occurrence today, build.sh:836, the
# publish-failure message -- it reaches the Actions job log,
# where the secret is a registered one and masked, and not the
# published ${output}.log, which disk-image-create's tee writes
# under an env -u of the variable. A diff that touches
# publish_image reports it; a second occurrence, or one anywhere
# the masking does not reach, is the finding.
git grep -nI -E 'set [-+]x' \
    -- 'tools/*.sh' '.github/workflows/*' 'build.sh' 'elements/*'
git diff "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- 'tools/*.sh' '.github/workflows/*' 'build.sh' 'elements/*' | \
    grep -nE '^\+.*(set [-+]x|echo[^|]*(KEY|KNOWN_HOSTS|PUBLISH_TARGET|publish_target|SSH_KEY)|cat .*(KEY|known_hosts))'

# 12. A private hostname or IP address entering the diff. This
# repository is public and the deployment that consumes it is
# not, which is why the publish target and the Loki settings are
# read from the environment with no defaults. #15 was exactly
# this: the homelab deployment host, named in the README. The two
# patterns below cannot be complete, because a private name looks
# like any other string, so the names your own deployment uses go
# in the third command's pattern file.
#
# No private name may be written into this file -- not into a
# pattern, not as an example -- so all three commands read this
# file like any other. Excluding it would make the runbook the
# one place check 12 cannot see, which is where a private name
# committed to a public repository would then be invisible to the
# check that exists to stop exactly that; gitleaks (check 13)
# reads this file but does not match hostnames. Being in scope
# constrains how the patterns and the examples below are written:
# the addresses are escaped dots and bounded quantifiers, which
# cannot match their own source text, and the host-name examples
# are written as sfyow.<domain> and <host>.stillhq.com, which
# have no host-shaped label before the dot and so cannot either.
# An example that does match is the finding, not a false
# positive. The deployment's own names go in the third command's
# pattern file, which is read by path from outside the repository
# for the same reason.
#
# What a hit from this check is allowed to leave the auditor's
# machine is the path and a count. The matched text is the
# private name, and the audit record ends up in a pull request on
# a public repository, so the report carries where to look and
# how many, never the matching line -- which is why check 13
# passes gitleaks --redact.
#
# All three commands go through audit_private_hits, which counts
# the matching diff lines per path and prints only that. The
# reduction is in the command and not in the instruction on
# purpose: this file does not ask an auditor to remember to
# redact a paste, any more than check 13 asks them to redact
# gitleaks by hand. Triaging a hit needs the matched text, and
# re-running the grep without the wrapper is how to see it --
# a local-only step, like every other look at a private name.
#
# It diffs one path at a time, so a hit carries a path at all:
# grep over a whole-range diff numbers the patch stream, and a
# patch line number is not somewhere to look. A real file is
# passed for -f rather than a process substitution, because the
# loop runs grep once per path and the first grep would read a
# process substitution to end of file, leaving the rest of the
# paths checked against no patterns -- which is a clean report
# from a check that stopped reading. The cost is three git diffs
# per changed path, and the range rules run the diff greps once
# per merge on a many-merge plan audit, so over a dozen merges and
# a few hundred touched paths this is the slowest thing in wave 1.
# Prefiltering with one whole-range grep for candidate paths and
# re-diffing only those would cut it, and is recorded here rather
# than done, so that the next reader does not re-derive the trade
# the per-path form buys.
#
# grep exits 1 and prints 0 when it finds nothing, which is a
# result, and exits 2 printing nothing when the pattern will not
# compile -- which an auditor's own pattern file can cause. The
# two are told apart rather than both read as zero, because a
# path skipped for an unusable regex and a path with no private
# name in it are the same output otherwise.
audit_private_hits() {
    git diff --name-only -z "${AUDIT_RANGE:-origin/develop...HEAD}" | \
        while IFS= read -r -d '' f; do
            n="$(git diff "${AUDIT_RANGE:-origin/develop...HEAD}" -- "${f}" | \
                grep -c "$@")" || true
            case "${n}" in
                '' | *[!0-9]*)
                    printf 'ERROR: grep would not run on %s; it was NOT checked\n' "${f}"
                    continue
                    ;;
            esac
            if [ "${n}" -gt 0 ]; then
                printf '%s: %s matching diff line(s)\n' "${f}" "${n}"
            fi
        done
}

# The optional group in the first pattern is what lets an address
# be the first thing on the added line.
#
# The second pattern matches host-shaped names only, because
# some bare names are accepted existing usage: sfyow, the Loki
# tenant and the publish host, is named deliberately in
# ARCHITECTURE.md, docs/nightly-build.md, PLAN-TEMPLATE.md and
# block-device-compat.yaml, and a diskimage-builder patch carries
# its author's stillhq.com address. Matching those would fire on
# every change that touches the operator's runbook, which check 17
# asks for, and a check that always fires is one an auditor learns
# to wave through. The finding is a new host name, address or
# path -- sfyow.<domain>, <host>.stillhq.com -- not a new mention
# of a name the repository already publishes.
audit_private_hits -E '^\+(.*[^0-9.])?(10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3})'
audit_private_hits -iE '^\+.*([a-z0-9-]+\.(home|lan|internal|local|localdomain)\b|[a-z0-9-]+\.stillhq\.com\b|\b(sfyow|sfcbr)\.[a-z])'

# The deployment's own names, one extended regex per line, read
# from a file outside the repository: ~/.sf-audit-private-names,
# or wherever SF_AUDIT_PRIVATE_NAMES points. Never a file in the
# tree -- committing it is the leak.
#
# Two kinds of line are dropped before the file reaches grep -f.
# A blank or whitespace-only line would match every line of the
# diff and report the whole patch as a finding. A "#" line is a
# comment, because commenting a pattern out is the obvious thing
# to do with a file of one regex per line, and an uncommented
# comment is used as a live ERE against the diff and counted in
# the line below -- noise rather than a false clean, but noise
# from the one command whose patterns nobody else can review.
#
# A missing, empty or all-comment file is reported loudly rather
# than skipped, because this check prints nothing when it passes:
# an unreadable pattern file would otherwise be indistinguishable
# from a clean diff, which is the defect class this whole file is
# organised around.
SF_AUDIT_PRIVATE_NAMES="${SF_AUDIT_PRIVATE_NAMES:-${HOME}/.sf-audit-private-names}"
private_file="$(mktemp)"
grep -e '[^[:space:]]' "${SF_AUDIT_PRIVATE_NAMES}" 2>/dev/null | \
    grep -v '^[[:space:]]*#' > "${private_file:?mktemp failed}" || true
if [ -s "${private_file}" ]; then
    printf 'private-name patterns: %s from %s\n' \
        "$(wc -l < "${private_file}")" "${SF_AUDIT_PRIVATE_NAMES}"
    audit_private_hits -iE -f "${private_file}"
else
    echo "NO PATTERN FILE: ${SF_AUDIT_PRIVATE_NAMES} holds no patterns, so"
    echo "the deployment's own names were not checked. The two patterns above"
    echo "still ran; write the file to close the rest, and record this gap."
    echo "A path under /root means this audit is running under sudo, which"
    echo "resets HOME: the file is then not the invoking user's, and"
    echo "SF_AUDIT_PRIVATE_NAMES is how to point at theirs."
fi
rm -f "${private_file:?}"

# 13. gitleaks over the history reachable from HEAD, which is
# what the secret-scanning workflow runs. --log-opts=HEAD scopes
# it to this branch and its history; without it gitleaks scans
# every ref and misattributes what it finds. It needs the whole
# history: a shallow clone scans the commits it happens to have
# and reports cleanly on the rest. Run the second command too --
# a scan of a directory holding a known test key. "no leaks
# found" and "the binary did nothing" look identical, and that
# control is what tells them apart. The control key is assembled
# from two halves rather than written out: a literal AKIA followed
# by sixteen characters is what the rule matches, so spelling it in
# this file would make this repository's own secret scan report a
# leak on the runbook that describes the scan -- and gitleaks.yml
# runs on every push. The shell joins the halves, so the file that
# gets scanned still holds a real detectable key.
#
# Record the version that ran. The check was calibrated against
# 8.16.0, which is what Debian 13 packages and so what
# gitleaks.yml installs; another release ships another default rule
# set, which the control below cannot see, because it only proves
# the binary found something.
#
# The first two commands are the shallow-clone test, not
# bookkeeping. A shallow clone is the one condition under which
# this check reports cleanly having read almost nothing, and it
# is invisible in the output -- "no leaks found" over twelve
# commits and over the whole history read identically. So the
# condition is asked about directly, rather than inferred: a true
# from --is-shallow-repository fails check 13 rather than passing
# it.
#
# The count is --no-merges because that is the figure gitleaks'
# own "N commits scanned" line is comparable to: gitleaks reads
# commit diffs, and a merge has none to read. What is invariant is
# the gap, not either number -- they agree exactly once this
# repository's one empty root commit is allowed for, so the count
# should come out one above what gitleaks scanned, and a wider gap
# in either direction is the signal. Neither figure is written
# down here. Both are properties of HEAD, so they move with every
# commit a branch adds, and unlike the rest of this file's
# baselines they could not have been measured at the merge base
# even in principle: a figure here would have rotted on the next
# commit of the branch that wrote it. Record both beside the
# version.
git rev-parse --is-shallow-repository
git rev-list --count --no-merges HEAD
gitleaks version
gitleaks detect --source . --log-opts=HEAD --redact --verbose --no-banner

control="$(mktemp -d)"
printf 'aws_access_key_id = %s%s\n' 'AKIA' 'IOSFODNN7EXAMPLE' \
    > "${control:?mktemp failed}/control.txt"
gitleaks detect --no-git --source "${control}" --redact --no-banner
rm -rf "${control:?}"
```

Where the host has no `gitleaks` -- it is packaged from Debian 13
onward, and the workflow installs it with apt -- the pinned
upstream container does the same job. A git worktree's `.git` is
a file pointing at the main clone, so the common git directory
has to be mounted as well or the scan sees no history at all.
Both mounts are read-only, because a scanner needs nothing more,
and the image is pinned by digest as well as by tag, because a tag
can be moved.

The control has to be run in the container too, and it needs its
own mount: the control directory comes from `mktemp -d` outside
the repository, so a container that mounts only the repository
cannot see it and the scan fails with `no such file or
directory`. Running the fallback without the control is the one
substitution that loses the thing the control exists for -- on a
host with no `gitleaks` the container is the only binary there
is, so it is also the only one whose silence is unproven:

```
audit_gitleaks() {
    docker run --rm \
        -v "$(git rev-parse --path-format=absolute --git-common-dir):$(git rev-parse --path-format=absolute --git-common-dir):ro" \
        -v "$(pwd):$(pwd):ro" -w "$(pwd)" \
        "$@"
}
audit_gitleaks \
    zricethezav/gitleaks:v8.16.0@sha256:3a96a8a11de886924ff87fe6295ca89535959fe0ac7d416adbbf0006b2b42f31 \
    detect --source . --log-opts=HEAD --redact --verbose --no-banner

control="$(mktemp -d)"
printf 'aws_access_key_id = %s%s\n' 'AKIA' 'IOSFODNN7EXAMPLE' \
    > "${control:?mktemp failed}/control.txt"
audit_gitleaks -v "${control}:${control}:ro" \
    zricethezav/gitleaks:v8.16.0@sha256:3a96a8a11de886924ff87fe6295ca89535959fe0ac7d416adbbf0006b2b42f31 \
    detect --no-git --source "${control}" --redact --no-banner
rm -rf "${control:?}"
```

### 14 to 18: size, hygiene, and what to report but not judge

```
# 14. Touched files long enough for the size question to be
# worth asking: 800 lines to ask it, 1,500 past which a file may
# not grow without a reviewed edit to a baseline. build.sh is
# already 1,219, so any growth in it is raisable however small
# the branch's own addition -- which is the point, because
# per-diff review is how slow growth gets past. Every touched
# file counts, Markdown and this file included; the exclusions
# are the plans, being records rather than something a change
# keeps re-reading, and diskimage-builder-patches, which is
# carried upstream text this repository does not author.
# Every touched file is measured rather than a list of
# extensions, because selecting by extension left a long file of
# any other type unmeasured. wc measures each touched file whole,
# not the branch's hunks. This repository has
# not adopted the size ratchet that would check this on every
# commit, so the auditor applies the rule by hand and 2a judges
# what this prints. -z/-0 because a path with a space in it would
# otherwise split; --diff-filter=d keeps a deleted path out of
# wc's argv; the awk drops wc's own total line, of which a long
# argument list produces several.
git diff --name-only -z --diff-filter=d \
    "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- . ':(exclude)docs/plans' ':(exclude)diskimage-builder-patches' | \
    xargs -0r wc -l | sort -rn | awk '$1 > 800 && $2 != "total"'

# 15. Added shell lines over 120 characters. Expect hits: the
# dispatch table and the default image list are deliberately long
# single lines, and a diff that touches a dispatch block reports
# one per block. That is the useful part -- a hit here is where
# check 6 and check 15 look at the same line -- so read what the
# long line is rather than counting them. A new long line that is
# not one of those should wrap. The second grep drops the diff's
# own +++ header lines, rather than refusing every added line
# that starts with a plus.
git diff "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- 'build.sh' 'tools/*.sh' 'elements/*' | \
    grep -nE '^\+.{121,}' | grep -vE '^[0-9]+:\+\+\+ (b/|/dev/null)'

# 16. TODO / FIXME / HACK / XXX, and any new suppression of any
# kind -- a shellcheck disable, an actionlint ignore, an
# "audit-ok" marker that stands a fleet check down. The pathspec
# is checks 4's and 14's, and deliberately not an exclusion of
# Markdown: the `audit-ok` marker this check names is appended to
# lines in README.md and docs/ by the plan-phase-references block
# 2c carries, so excluding `*.md` made the one suppression named
# here the one the check could never see -- and took a TODO added
# to docs/nightly-build.md, the operator's incident runbook, with
# it. The plans are excluded because they discuss suppressions as
# a subject, and diskimage-builder-patches for the reason check 14
# gives.
#
# This file is in scope, like any other, and so it reports itself.
# Until the tenth review round it was excluded from both greps,
# because the heading above spells all four markers out, and two of
# the suppression forms with them. That made the runbook the one
# file where a marker, or a new suppression, could be added with no
# check reporting it -- which is the ground check 12 reads this file
# on, constraining how its own patterns are written rather than
# looking away. Check 8's exclusion stays, on a reason that does
# not carry here: a `sudo ` in prose is not an invocation of one,
# while a marker in prose is still a marker. The prose above and
# below is written to spell the patterns no more often than it has
# to, which is the same constraint check 12 accepted.
#
# So, a baseline, the way check 8 records its nine sudo lines and
# check 11 its seven `set -x` lines. Over a range that adds this file
# -- which is the range its own first audit uses -- each grep
# reports four lines of it, and no other file. The marker grep:
# this check's heading, the sentence above about the operator's
# incident runbook, this check's own first grep, and 2a's
# mechanical-sweep sentence. The suppression grep: check 5's
# heading and the awk pattern under it, this check's second grep,
# and 2c's `audit-ok` block. A fifth line from this file in either,
# or any line from another file, is the finding. That fourth line
# of the suppression baseline sits inside the
# `plan-phase-references` block, which 6b copies byte for byte and
# may not edit, so a fleet bump that rewords its `audit-ok`
# sentence moves this baseline through a path nobody in this
# repository controls: re-derive it from the canonical block rather
# than reporting it. The pathspec is
# written out in both commands rather than held in a variable,
# because each check here is run and read on its own.
git diff "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- . ':(exclude)docs/plans' ':(exclude)diskimage-builder-patches' | \
    grep -nE '^\+.*\b(TODO|FIXME|HACK|XXX)\b'
git diff "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- . ':(exclude)docs/plans' ':(exclude)diskimage-builder-patches' | \
    grep -nE '^\+.*(# shellcheck disable|# noqa|audit-ok:|actionlint-ignore)'

# 17. Documentation touched at all, plans aside. If this prints
# nothing and the diff changes behaviour, that is the warning:
# docs/nightly-build.md is the operator's runbook for the build
# and goes stale silently, because the only reader who notices is
# someone working an incident.
git diff --name-only "${AUDIT_RANGE:-origin/develop...HEAD}" \
    -- 'docs' '*.md' ':(exclude)docs/plans'

# 18. The retention arithmetic and the publish label path,
# touched at all. REPORT ONLY -- 2d judges it, and nothing here
# decides anything. Retention keeps the seven newest images of
# each label and deletes the rest through an rsync --delete
# driven by a listing of the far end, so a wrong answer deletes
# published images that cannot be rebuilt as they were. The
# label path is how an image gets published under a name: output
# path, outdir, label, and the destination they are joined into.
# The optional group lets a name be the first thing on the
# changed line, which is where a function definition sits.
#
# temp.qcow2 is in the list because it is the name the build writes
# before the transcode, and the one the published name is not.
# build_one removes it before disk-image-create runs and checks that
# the removal worked, because the cleanup after the transcode is
# skipped by every failure between the two and by a run killed part
# way: without that, a build that exits zero without writing its
# output publishes the previous image under this one's name, which is
# the one shape of defect here that cannot be recovered from. That
# was #22. A change that moves, conditions or removes the cleanup is
# this check's subject as much as the retention arithmetic is, and
# the token was missing from a list that already carried every other
# name on that path.
git diff "${AUDIT_RANGE:-origin/develop...HEAD}" -- 'build.sh' | \
    grep -nE '^[-+]([^-+].*)?(prune_published|publish_image|keepers|sorted|saw_latest|start=|--delete|temp\.qcow2|latest\.qcow2|publish_target|/srv/sf-images/output)'
```

Exit condition: wave 1 passes when the root recorded in the setup
is the repository being audited and equals `PWD`, the range totals
recorded there are non-zero and match the range being audited,
`pre-commit` is clean, checks 2, 6 and 7 report a census at or
above their floors -- eleven suite markers, 34 dispatch blocks, and
15 assignments with 11 references at the top level plus 133 across
eight function scopes today, which is what the floors of 11, 30, 20
and 120 are set under. Check 7 carries two of those four and fails
below either one on its own, because a single floor on their sum
could be met by the function bodies while the top level read
nothing. Check 2's census prints two figures
and the floor of eleven is checked against the first, the marker
count: the second is how many of those markers reached a verdict
line, and a marker that did not is named on its own line and fails
the check through the verdict exit rather than through the floor.
`tools/run-tests.sh` reports an
exit of 0 and check 2 a verdict exit of 0, with a total of 282 or
an explained fall, check 13 reports a non-shallow
repository, checks 3, 4, 6, 7, 8, 9, 10, 11 and 14 report what
they report today, the controls in checks 6, 7 and 13 report the
defect they plant, check 12's pattern-file line is recorded either
way, and every grep has either no hits or hits the management
session has looked at and accepted.

That list of checks is the wave-1 preamble's enumeration of the
ones that read a file whole, as a sorted set, less 2 and 13,
which are gated above on their own clauses instead -- 2 on the
suite condition, 13 on `--is-shallow-repository`. The two lists are
meant to be diffable by eye, and a check added to either belongs
in the other: they exist because these are the checks whose
silence cannot be told from a pass, which is as true of check 8's
three inventories and its nine sudo lines, and of check 11's
seven-line `set -x` baseline, as of the six that were named here
before.

The suite condition is two things because 282 moves. A total that
falls without a suite being deleted means an extraction stopped
matching, which is the defect worth gating on, and that is what
"or an explained fall" covers -- but the invariant underneath it
is that no suite is silently testing nothing, and a suite
reporting 0 passed says so without reference to any recorded
figure -- which check 2 now names itself, and fails on, rather
than leaving it to be noticed in the scroll. A shallow repository fails rather than passes for the
same reason: check 13 cannot tell a clean history from a history
it never read. A check 12
that says `NO PATTERN FILE` does not fail wave 1 -- its first two
patterns, which are the ones that would have caught #15, still
ran -- but it is a stated gap in the report rather than a silent
pass, and writing the file is the way to close it. Checks 2, 6, 7, 9 and 10 signal through their
exit status as well as their output, so a verdict taken from them
does not depend on reading their text -- but each of their controls
is expected to exit non-zero, because a control that found nothing
is the failure.

Two of those non-zero exits can be accepted rather than fixed, and
only these two. Check 6 asks for a deliberate second extras element
to be recorded as an accepted exception in a comment above the
dispatch block, and check 9 for a legitimate `workflow_run` to be
recorded the same way above the trigger. But both parse their input
and a parser discards comments, so the comment cannot reach the
exit status and the check would hard-fail every audit after it
regardless -- an escape hatch that does not open. So: where the
exception comment the check asks for exists, names the check, and
is quoted in the report, the management session accepts that
`MISMATCH` or `FORBIDDEN` and records the exit as expected, on the
same footing as hits it has looked at and accepted. Nothing else
clears either, and editing the awk or the Python mid-audit is still
not the answer. Without the totals, an empty grep cannot be told from a
grep that read nothing. The greps report; they do not block.

Once wave 1's findings are settled -- a fix re-runs the checks it
touched, which needs the venv -- remove it:

```
rm -rf "${AUDIT_VENV:?}"
```

## Wave 2: Deeper review

Only run wave 2 after wave 1 passes. Substitute the concrete range
into each brief before handing it over, rather than passing the
expansion: each of the four opens with a `<RANGE>` line for exactly
that, so a brief that reaches an agent unsubstituted says so in the
first thing the agent reads.

### 2a. Code quality

| Setting | Value |
|---------|-------|
| Model | sonnet |
| Effort | medium |

**Brief for sub-agent:**

The range you are reviewing is `<RANGE>`, and every figure you
state is measured over it. `<RANGE>` is a placeholder: if it is
still here, this brief was handed over unsubstituted, and the
answer is to say so and stop rather than to pick a range.

The mechanical sweep has already extracted the TODO comments,
the new suppressions, the touched files over 800 lines and the
added lines over 120 characters. Take that report as input and
triage each: blocking or advisory, and why. Read each file over
800 lines whole, not only its hunks.

Then the judgment-level review of the diff. The question running
through all of it is whether the change belongs where it is.

- **The errexit contract in `build.sh`.** The script runs under
  `set -o errexit` at the top level, and `build_one()` runs with
  errexit **off** -- bash disables it for the whole of a function
  invoked from the condition of an `if`, which is how `build()`
  calls it, and that is deliberate so one image failing does not
  take the other thirteen with it. The consequence is that every
  fallible command inside `build_one`, `publish_image`,
  `prune_published` and `prune_published_in` is checked by hand
  and returns non-zero itself. An unchecked command added to any
  of them is the finding, and it is the class that publishes
  whatever happened to be on disk. Read the header comment on
  `build_one` before judging anything inside it.
- **Where the change belongs.** `build.sh` decides what is built
  and publishes it; `elements/` change what is inside an image;
  `tools/` holds the things that have to run away from the build
  host -- the freshness watchdog, the matrix builder, the
  issue filing -- and is the only code with unit suites. A check
  written inline in `build.sh` that could have gone in `tools/`
  has no test and never will; an image change written in
  `build.sh` instead of an element applies to every image rather
  than the ones that want it.
- **No second copy of the image list.** The freshness watchdog
  and the workflow's build matrix both read
  `build.sh --list-images` rather than keeping their own list,
  because a second copy stops covering anything added to the real
  one and says so to nobody. A new consumer with its own list is
  a blocking finding, and the flag is handled before the
  root-only preamble precisely so an unprivileged caller can use
  it.
- **What must not be exported into the build.** The
  `disk-image-create` call runs under
  `env -u SF_IMAGES_PUBLISH_TARGET -u RSYNC_RSH`, because every
  element hook and chroot scriptlet inherits the build's
  environment, and the build log is published beside the image
  with no masking. A variable added to the build's environment is
  a variable an element can print into a public log.
- **Quoting versus deliberate word splitting.** Where an
  unquoted expansion is meant to become several arguments -- a
  DIB element list, a bindep package list -- the suppression is
  per line and carries its reason. A file-top blanket disable, or
  a reason-free one, is a finding.
- **Duplicated logic.** The dispatch blocks resemble each other
  by design and the resemblance is the point: each is one image's
  record, readable on its own. Do not propose collapsing them
  into a loop over a table; that trade was considered and the
  per-block form is what lets a reviewer see one image's
  arguments without holding a data structure in their head. Flag
  duplication elsewhere.
- **Comment proportion, read against this repository.** Large
  parts of `build.sh` are more comment than code, and most of
  that is deliberate: the comments carry why a check exists,
  which outage produced it, and what happens if it is removed.
  That is exactly what the block below says earns its length, so
  the bar for cutting one here is high -- a comment explaining
  which failure a line prevents is the most valuable thing in the
  file. Apply the block to what the diff *adds*, and treat a diff
  that shortens the file by deleting that reasoning as a finding
  rather than a win.

<!-- shared-block: comment-proportion v1 -->
Comment proportion (shared block; do not edit -- the canonical
copy lives in shakenfist/development at
`templates/shared-blocks/comment-proportion.md`):

- A comment or docstring earns its length by saying what the code
  cannot: the contract, the units, the failure modes, the reason a
  surprising choice is correct. Restating the code in prose is not
  documentation.
- Treat as candidates any added comment or docstring that is longer
  than the code it documents, and any comment block over roughly
  fifteen lines attached to a body under ten. These are candidates,
  not verdicts -- a subtle algorithm, a public API contract, or a
  hard-won bug explanation can justify the length.
- Where the length is not justified the finding is advisory, and
  the fix is to cut the restatement rather than delete the comment:
  keep the why, drop the line-by-line narration of the what.
- Prose that documents user-visible behaviour rather than the
  implementation usually belongs in `docs/`, with the comment
  reduced to a pointer.
<!-- shared-block-end -->

<!-- shared-block: source-file-size v2 -->
Source file size (shared block; do not edit -- the canonical
copy lives in shakenfist/development at
`templates/shared-blocks/source-file-size.md`):

- Where a repository tracks whole-file human review, a file's cost
  is its length times how often it is touched: every change
  discards the review of the whole file, and the next session
  re-reads all of it. That, rather than taste, is why length is
  worth raising in review at all.
- Treat a source file over roughly 800 lines as a candidate to
  split, and one over roughly 1,500 as wanting a stated reason to
  stay whole. These hold whether or not a repository tracks review
  per file: tracking is what makes the cost repeat and become
  measurable, not what makes a long file expensive to read.
- There is no cap, and no file is ever forced to split: a file
  already over 1,500 lines may stay exactly that long. What it may
  not do is grow, and no file may cross 1,500, without a reviewed
  edit to the repository's baseline of oversize files -- the
  ratchet in shakenfist/development's
  `templates/source-size-ratchet/` checks that on every commit.
  Raising an entry is allowed: it is the stated reason, asked for
  where a reviewer cannot scroll past it. Where a repository has
  not adopted the ratchet, the push auditor applies the same rule
  by hand.
- The push auditor reads the files the diff touches, not only the
  diff. A branch that grows a file already over 800 lines is a
  finding to raise even when its own addition is small, because
  per-diff review is how slow growth gets past: every step looks
  reasonable on its own. Under 1,500 the finding opens a question
  rather than recording a defect. A raised baseline entry is
  reviewed as the decision it is, and its reason belongs in the
  pull request description.
- Generated files, vendored trees and protocol or data tables are
  exempt: they are not read the way source is, and a tool that
  counts them -- the ratchet included -- is measuring the wrong
  thing, so they belong in its exclusion list, not its baseline.
- Split along a seam that already exists -- one module's public
  entry point, one check, one subcommand, one endpoint -- so that
  a later change touches one of the pieces rather than all of
  them. A file split at a line number rather than at a seam is
  worse than the long file it replaced.
- Length is never reduced by deleting the comments and docstrings
  that explain why the code is the way it is. Those are what make
  a long file reviewable, and trading them for a line count makes
  the review worse while making the number better. A diff that
  shrinks a baselined file by deleting rationale comments or
  docstrings is a finding, not a win: the ratchet counts lines and
  cannot tell the difference, so the reviewer has to. Cut
  duplicated scaffolding first; see `comment-proportion` for what
  earns its length.
<!-- shared-block-end -->

On `source-file-size` in this repository: `build.sh`, at the
length check 14 prints, is in the range where growth is raisable,
and there is no size ratchet here to check it on commit, so you
are the ratchet. Say what the diff does to that number and
whether a seam exists that a split would follow. The honest
answer today is that the obvious seam -- the dispatch table at
the end -- is the part that least wants moving, because the
suites extract it from this file by its first and last lines.

<!-- shared-block: plan-references-in-code v2 -->
Plan references in code (shared block; do not edit -- the
canonical copy lives in shakenfist/development at
`templates/shared-blocks/plan-references-in-code.md`):

- Code, comments, docstrings, test names, fixture descriptions and
  configuration describe the software as it is now. Which plan,
  phase, step or decision produced a line is history, and the plan
  and the commit log already keep it. Do not write "added in phase
  5", "per decision 3", "pending step 5f" or "the phase-4 leaks
  pass": a reader of the code has not read the plan, and the
  number tells them nothing.
- A bare plan label is the same defect as the spelled-out citation:
  `D13`, `P7` (where a phase plan renumbers its decisions to avoid
  colliding with its master plan's), `F5` and `N1` (a survey's
  findings and its census). The citing file usually does not name its
  plan on the same line, so the pointer does not resolve even with
  every plan still in the tree. Retirement erases the referent
  silently: plan retirement rewrites `PLAN-*.md` pointers because
  they are machine-visible, but nothing machine-visible points at a
  bare `D5`.
- Where a comment cites a plan to explain why the code is the way
  it is, the explanation belongs in the comment. Write the reason
  -- the constraint, the measurement, the failure it prevents --
  and drop the citation. A pointer standing in for the reasoning
  costs every reader a detour, and rots when the plan is archived
  or renumbered.
- A plan link is acceptable only for work that is not built yet: a
  deliberate gap or refusal whose lifting is planned, where
  "deferred; see `PLAN-foo.md`" tells the reader the gap is known.
  The link comes out when the work lands. Prefer an issue link
  where one exists, and write a plan in another repository as an
  absolute URL; the `plan-source-references` audit checks that
  these links resolve.
- Plan documents and commit messages may cite phases and decisions
  freely; recording that history is their job.
- "Phase" in its ordinary sense -- a two-phase commit, a compiler's
  link phase -- is not a plan reference.
- A plan reference a diff adds to code is a finding to fix before
  pushing. References on lines the diff does not touch are backlog,
  not findings against the change.
<!-- shared-block-end -->

The grep for this one, adapted to shell and YAML, with markdown
and the plans directory excluded because a plan citing itself is
its job. The `<RANGE>` here is the same placeholder the brief opens
with, so an unsubstituted brief fails at the shell as well as
saying so in its own text -- and this is the only brief of the four
carrying a command, which is why the marker rather than the command
is the control. Any command added to a wave 2 brief follows the
same convention.

```
git diff <RANGE> \
    -- ':(exclude)*.md' ':(exclude,glob)docs/**/plans/**' | \
    grep -niE '^\+([^+].*)?(\bphases?\s+[0-9]+[a-z]*\b|\bphase-[0-9]+\b|\bdecisions?\s+[0-9]+\b|\bsteps?\s+[0-9]+[a-z]+\b|PLAN-[A-Za-z0-9._-]+\.md)'
```

A hit is a candidate, not a verdict. `build.sh`'s comments today
cite dates, pull request numbers and issue numbers, all of which
a reader can look up and none of which require the plan; that is
the form to keep.

Out of scope: fixing anything -- report, do not edit. Whether a
test would catch it belongs to 2b, documentation wording to 2c,
and the publishing and secret paths to 2d. Code on lines the diff
does not touch is backlog: name it in one line if it is relevant
to a finding, and do not raise it as a finding against this
change.

Report findings as a bullet list. For each, state the file, the
line, and whether it is blocking or advisory. State the
insertion and deletion totals you measured over the range you
were given.

### 2b. Test review

| Setting | Value |
|---------|-------|
| Model | sonnet |
| Effort | medium |

**Brief for sub-agent:**

The range you are reviewing is `<RANGE>`, and every figure you
state is measured over it. `<RANGE>` is a placeholder: if it is
still here, this brief was handed over unsubstituted, and the
answer is to say so and stop rather than to pick a range.

Review the diff for test coverage. The suites are the eleven
`tools/test-*.sh`, driven by `tools/run-tests.sh`; all are plain
bash, build their fixtures under a temporary directory and run as
a CI job of their own. Between them they also need rsync, curl,
ssh-keygen, GNU awk and grep and PyYAML; `tools/test-push-audit.sh`
asserts its own at startup. Each
extracts the region of `build.sh`, the element file or this
runbook that it tests out of the shipped file at run time rather
than carrying a copy, so that it tests what actually ships.

**Start from the lesson this repository paid for.** A shellcheck
cleanup quoted `${output}` across the dispatch table and, in an
early draft, dropped the separating space at all 34
`build ${output} <release>` sites. The release was glued onto the
output path and every later argument shifted by one, which for
the five-argument blocks still leaves a plausible-looking call.
`shellcheck`, `bash -n` and `tools/run-tests.sh` all passed,
because none of them ran those lines. Only review caught it
(#42, #43), and the verification build covered 2 of the 34 sites.

So: **a change whose static checks are green has proved less than
it looks.** The question to ask about every behaviour change in
the diff is not whether the suite passes but *which lines a
failing test would actually have to touch* -- and whether any
test touches them. If the answer is none, that is the finding,
and it is a finding about this change rather than a note for
later.

`tools/test-build-dispatch.sh` now drives all 34 sites, with a
recording stub for `build()`, and asserts the shape of every
call: the argument count, that the first argument is a path
ending in `.qcow2`, that the release is non-empty and contains no
slash, that the python marker is `-` or a number, that the
element list is non-empty, that the fifth argument is the agent
package wherever one is expected, and that the set of guard
labels equals the set of output directories. Do not assume that
closed the class. What it does not check:

- that the release codename *means* the label's version, or that
  the extras element matches either -- the two-year
  Debian-11-as-Debian-12 defect would pass this suite. Wave 1's
  check 6 is a grep over the file, not a test;
- the build itself. Nothing in the suites runs
  `disk-image-create`, qemu-img, or anything that needs root or a
  build host, so the whole path from `build_one` through the
  transcode is covered only by the nightly;
- a published image being bootable. `verify-release` compares the
  built image's `os-release` against the label as the image is
  assembled, and `tools/test-verify-release.sh` tests that
  element -- but against a fabricated `os-release` file, not a
  real image;
- most of `build_one`'s failure branches. It has ten
  "BUILD FAILED" paths, each of which pushes a Loki record and
  returns 1. Those are the lines written once and never run
  again, and they are the lines that decide whether a failure is
  reported or silent.

Then:

- Does every new or changed behaviour have a test that fails
  before the change and passes after? Name it.
- Does a new suite prove the thing it is meant to catch *fails*,
  not only that the happy path passes? A suite that asserts only
  success passes when the code under test is a no-op.
- Does a change to `build.sh` break a suite's extraction without
  breaking the suite? That is the quiet one: a `sed -n` range or
  a `grep -oE` guard pattern that stops matching leaves a suite
  that passes over nothing. `test-build-dispatch.sh` guards
  against this explicitly, by failing if it extracts fewer than
  30 labels; check whether the others would notice.
- Does any new test reach outside its fixture -- the real
  repository, the network, `gh`, a build host, root? Those pass
  here and fail on a bare runner.
- Where a gap is real but out of scope for the change in hand,
  say so plainly and record it rather than silently widening the
  change.

<!-- shared-block: functional-test-coverage v1 -->
Functional test coverage (shared block; do not edit -- the
canonical copy lives in shakenfist/development at
`templates/shared-blocks/functional-test-coverage.md`):

- The standard is "do we run the code to do the real thing, and
  does it work as intended". Every subcommand exposed on the command
  line, and every endpoint exposed by an API, should have a test
  that exercises it for real rather than against a mock of itself.
- For a change that adds or alters user-visible behaviour, the
  question to answer is which functional test would have failed
  before it and passes after. If there is none, that is the finding,
  and it is a finding about this change rather than a note for
  later.
- Unit tests are held to no coverage percentage, but a branch that
  is reachable from outside the process and has no test is worth
  naming. Error paths and argument validation are where this bites:
  they are the code most often written once and never run again.
- Mocking the system under test proves nothing. Mock the boundary --
  the network, the clock, the hypervisor -- and let the code being
  tested actually run.
- Where a gap is real but out of scope for the change in hand, say
  so plainly and record it, rather than silently widening the
  change or silently leaving it unsaid.
<!-- shared-block-end -->

Out of scope: writing the tests, and judging whether the code
itself is right -- that is 2a's. The long-standing gaps above are
context for your judgement of this change, not findings to file
against it; say which of them the change widens, if any.

Report findings as a bullet list grouped by file. State the
insertion and deletion totals you measured over the range you
were given.

### 2c. Documentation review

| Setting | Value |
|---------|-------|
| Model | sonnet |
| Effort | medium |

**Brief for sub-agent:**

The range you are reviewing is `<RANGE>`, and every figure you
state is measured over it. `<RANGE>` is a placeholder: if it is
still here, this brief was handed over unsubstituted, and the
answer is to say so and stop rather than to pick a range.

Check that the documentation matches the code as the diff leaves
it. `docs/` is the default home for anything a human would also
want: a configuration reference, a runbook, a deep dive on one
part of the build. Two files are the exception and both are
small on purpose.

**`AGENTS.md` is around 23 lines and `ARCHITECTURE.md` around
78** -- `wc -l AGENTS.md ARCHITECTURE.md` for the figures as the
diff leaves them, rather than trusting these. `AGENTS.md` is
loaded into every session, so every line it carries costs
context on every task in this repository;
`ARCHITECTURE.md` is what a reader opens first to find out what
the shape of the thing is. A diff that grows either is a finding
until it is argued, and the argument has to be that the content
could not live in `docs/` with a link left behind. Content that
could is a blocking finding, and the fix is to move it.

<!-- shared-block: readme-discipline v1 -->
README discipline (shared block; do not edit -- the canonical
copy lives in shakenfist/development at
`templates/shared-blocks/readme-discipline.md`):

- New user-visible features are documented in `docs/` (and
  `ARCHITECTURE.md` / `AGENTS.md` where appropriate), not by
  adding bullets to `README.md`.
- `README.md` is a pitch: what the project is, who it is for,
  minimal installation instructions, a small number of usage
  examples, and curated absolute links into `docs/`. It only
  changes when the pitch, the install story, or the
  documentation links change.
- README growth is itself a finding: if the diff adds README
  content that belongs in `docs/`, flag it as blocking and
  move it.
<!-- shared-block-end -->

<!-- shared-block: llm-doc-discipline v1 -->
AGENTS.md and ARCHITECTURE.md discipline (shared block; do not
edit -- the canonical copy lives in shakenfist/development at
`templates/shared-blocks/llm-doc-discipline.md`):

- `AGENTS.md` is a working guide: the conventions, invariants and
  gotchas an agent cannot infer by reading the code, plus curated
  links into `docs/`. It is loaded into every session, so every
  line costs context on every task.
- `ARCHITECTURE.md` is a map: the component inventory, how data
  moves between components, and why the shape is the way it is.
  A deep dive on one subsystem belongs in `docs/`, where humans
  benefit from it too.
- One canonical home per fact. If `docs/` covers it, link to it
  instead of restating it -- and the same rule applies between
  `AGENTS.md` and `ARCHITECTURE.md`.
- Neither file is a reference manual, a runbook, or a changelog.
  CLI flags, configuration keys, wire protocols, step-by-step
  procedures and plan history go to `docs/`.
- Growth in either file is itself a finding: if the diff adds
  content that belongs in `docs/`, flag it as blocking and move
  it.
<!-- shared-block-end -->

<!-- shared-block: diagram-discipline v1 -->
Diagram discipline (shared block; do not edit -- the canonical
copy lives in shakenfist/development at
`templates/shared-blocks/diagram-discipline.md`):

- A diagram of *structure or flow* -- components and the arrows
  between them, an ordered exchange of messages, a state machine
  -- is written as a fenced `mermaid` block, not drawn in ASCII.
  GitHub renders those natively and the mkdocs sites render them
  through `pymdownx.superfences`, so the same source is a picture
  in both places.
- Not every box of characters is a diagram. These stay as plain
  code fences, because mermaid cannot express them and would lose
  what they show: directory and file trees; memory maps, address
  space layouts and register or bit-field diagrams, where column
  alignment carries the meaning; wire-format and on-disk byte
  layouts; captured terminal output; and tables. The test is
  whether the picture is nodes and edges. Something that is a
  table with lines drawn on it is a table.
- Pick the diagram type that matches the claim: `flowchart` for
  components and data flow, `sequenceDiagram` for an ordered
  exchange between parties, `stateDiagram-v2` for a state
  machine, `erDiagram` for data relationships. A sequence drawn
  as a flowchart has thrown away the ordering it existed to show.
- A new ASCII box-and-arrow diagram in the diff is a finding.
  Converting one the diff already touches is in scope; converting
  every other diagram in the file is not, because a sweep is its
  own change and its own review.
<!-- shared-block-end -->

In this repository specifically:

- `docs/nightly-build.md` is the operator's runbook: how the
  nightly is dispatched, how to rebuild one image by hand, how to
  try a `build.sh` change before it merges, where the logs go,
  what to do when a build fails, and how the publishing
  credential works. A change to any of those belongs there, and
  it goes stale quietly -- the only reader who notices is
  somebody working an incident.
- **One canonical home per fact, and the element lists break it
  today.** `README.md` lists every custom element and so does
  `ARCHITECTURE.md`'s element-group section, in different words.
  A new element, or a changed dependency between the extras
  elements, makes both wrong at once. Do not add a third copy.
  Where the diff touches one, say whether the other is now
  wrong; where it adds an element, the description belongs in
  `docs/` with the two existing lists left as they are or
  reduced to a pointer.
- `README.md` is a pitch, and it is also public. It is where a
  deployment host name leaked once (#15), and where the
  publishing target and Loki destination are deliberately *not*
  named. A diff that names a host, a tenant or a path in it is a
  blocking finding, not a documentation improvement.
- An ASCII box-and-arrow diagram added to any of these is a
  finding under the block above. There is no diagram in this
  repository's documentation today, so the first one sets the
  convention.

<!-- shared-block: plan-phase-references v1 -->
Plan phase references (shared block; do not edit -- the canonical
copy lives in shakenfist/development at
`templates/shared-blocks/plan-phase-references.md`):

- Documentation outside plans directories describes the current
  state of the software, not the history of how it was built. Do
  not write "implemented in phase 5" or "since phase 3 of the
  two-tier CI plan": a reader wants to know whether a feature
  exists, not which phase of which plan delivered it.
- If a documented behaviour is implemented, describe it plainly.
  If it is planned but not yet implemented, link to the master
  plan in `docs/plans/` instead of citing a phase number.
- Reserve the word "phase" for plan documents. A procedural
  document describing a live multi-stage process (a release
  runbook, say) should call its stages "steps" or "stages", so
  that a phase reference in `docs/` is always a plan smell.
- The consistency audit greps `README.md` and `docs/` (excluding
  plans directories) for "phase <number>". Append
  `<!-- audit-ok: phase-reference -->` to a line only when the
  reference is genuinely not about an implementation plan.
<!-- shared-block-end -->

Plans live in `docs/plans/`, as sections inside a master plan
rather than as separate phase files, with one exception that
spanned another repository. Check that the plan the diff belongs
to still describes reality: the execution table's status matches
what landed, the record of what put each phase on `develop` is
there and takes one of the forms the range rules above accept,
deferred items are written down rather than dropped, and the row
in `docs/plans/index.md` agrees with the plan.

Out of scope: editing the documentation, code correctness, and
rewriting a plan's reasoning. You are checking that the
documentation says what is true now, not improving how it reads.

Report findings as a bullet list. "No documentation gaps found"
is a valid answer. State the insertion and deletion totals you
measured over the range you were given.

### 2d. Security and publishing

| Setting | Value |
|---------|-------|
| Model | opus |
| Effort | high |

**Brief for sub-agent:**

The range you are reviewing is `<RANGE>`, and every figure you
state is measured over it. `<RANGE>` is a placeholder: if it is
still here, this brief was handed over unsubstituted, and the
answer is to say so and stop rather than to pick a range.

Security review of the diff. Read the code, not just the diff
summary.

The threat model is worth stating because it is not a product's.
This repository has no users and holds no data. What it has is:
root on an ephemeral CI VM whose runner holds a key reaching
every node in the CI mesh; an SSH key that can write the
document root of the site every guest and every CI runner in the
fleet boots from; and a build that fetches upstream code --
diskimage-builder from master, nightly, plus whatever the distro
mirrors serve -- and runs it as root. The interesting defects
are the ones that reach out of this repository.

- **The trigger surface.** `image-build.yml` is dispatch-only,
  and `push`, `pull_request`, `pull_request_target` and
  `schedule` are forbidden in it. Anything that would let code
  from a fork, or from a pull request, reach that job is a
  critical finding. Check the environment gate too: the
  publishing secrets live in an environment only `develop` may
  deploy from, and the step conditions repeat the ref check so
  that a branch dispatch shows as skipped rather than as a failed
  environment check.
- **The publishing credential.** It is written to
  `RUNNER_TEMP`, never passed as an argument, checked before
  anything is built, shredded afterwards, and pinned to a known
  host key with ssh told to read no other `known_hosts`. Any
  change that passes it as an argument, logs it, widens the
  `StrictHostKeyChecking` settings, or replaces the pin with a
  key scan at run time is a finding.
- **Token reach.** `issues: write` exists on exactly one job,
  which runs no build code. A grant that moves to the top level,
  or onto the build job, puts an issue-writing token in a root
  shell running upstream code.
- **Untrusted input into a command run as root.** The workflow's
  image list is a dispatch input. It goes through the environment
  rather than being interpolated into a script, and
  `tools/image-matrix.sh` refuses anything but letters, digits,
  `.`, `:` and `-`, starting with a letter or digit -- the first
  character as strictly as the rest, because `build.sh` reads
  flags before its image list and a name like `--no-push` would
  be taken as a flag, leaving a job green having built nothing.
  A change that loosens that character set, or that builds a
  command from the input some other way, is a finding.

<!-- shared-block: path-traversal-review v1 -->
Path construction from outside data (shared block; do not edit --
the canonical copy lives in shakenfist/development at
`templates/shared-blocks/path-traversal-review.md`):

- Treat as a candidate any filesystem path built from a value the
  process did not choose: a request parameter, an image name, tag or
  digest, a layer path, an archive member name, a filename out of a
  configuration file or a database row.
- The question is not whether the value looks dangerous but whether
  the resulting path is *proved* to stay inside its intended base
  directory. Resolve the joined path with `os.path.realpath()` and
  verify it still starts with the base; a check on the untrusted
  component alone is defeated by symlinks and by encodings the
  check did not anticipate.
- Prefer a helper that cannot be forgotten at a call site --
  `safe_path_join()` in occystrap, or the framework's own
  (`send_from_directory` in Flask) -- over an inline guard repeated
  at each join.
- Archive extraction is the case most often missed: a member name
  inside a tarball or zip is attacker-controlled in exactly the same
  way as a request parameter.
- Where a bare join is correct because every component is
  process-chosen, say so in a comment rather than leaving the
  reader to re-derive it.
<!-- shared-block-end -->

What that block bites on here. Nothing in this repository takes
a request parameter, but two values the process did not choose
become paths. The first is the image label: it comes from a
dispatch input, is validated as above, and then becomes a
directory component twice over -- in
`/srv/sf-images/output/<label>/` on the build host, and in the
rsync destination `<target><label>/`, where the target is a
secret that may be `user@host:path`. The validation is the
guard, so a path built from a label that did not pass through it,
or a loosening of it, is the finding; a label containing a slash
or a leading `-` is what the characters exclude. The second is
the listing of the publish target that the retention sweep
parses: those names come from the far end, and they decide what
gets deleted. The parser accepts only `*.qcow2` regular files and
`latest.qcow2`, rejects a name with a space in it, and refuses to
delete anything unless the listing shows both the image just
published and `latest.qcow2`. Judge any change to that parser as
a change to a delete decision.

<!-- shared-block: python-version-discipline v1 -->
Python version and typing (shared block; do not edit -- the
canonical copy lives in shakenfist/development at
`templates/shared-blocks/python-version-discipline.md`):

- No syntax or standard library API newer than the floor in
  `requires-python`. Structural pattern matching, `X | Y` unions in
  annotations evaluated at runtime, `tomllib`, and
  `datetime.UTC` each raise on an interpreter the package still
  claims to support, and none of them fail in CI when CI runs only
  the newest version. This is the finding to look for first: it is
  a real break on a real user's machine, not a style point.
- New and modified code carries type hints, and mypy is expected to
  be clean over it. A project part way through a staged rollout is
  held to the new code, not to the whole tree.
- Prefer the walrus operator and f-strings where they make the code
  read better, subject to the floor above.
- Raising the floor in `requires-python` is a supported-platforms
  decision, not a convenience: it drops users. If it is genuinely
  right, the platforms table, `requires-python` and
  `constraints.python` in `renovate.json` all move together.
<!-- shared-block-end -->

What that block bites on here, because it is not what it looks
like. **This repository has no Python files at all.** There is no
`pyproject.toml`, no `requires-python`, no type hints and no
mypy. What there is, is inline `python3` in three places:
`build.sh`'s Loki push, `tools/image-matrix.sh` and
`tools/build-failure-issue.sh`. So:

- The floor is not declared anywhere; it is whatever `python3`
  the builder VM and the hosted runners ship. The builder is
  pinned by a runner label naming a Debian release, and that
  label is the declared builder OS -- so the floor moves when
  somebody changes a `runs-on:` line, not when somebody edits a
  packaging file.
- `build.sh`'s heredoc runs with `|| true`, so a syntax error in
  it does not fail the build: it loses the log shipping silently,
  which is this repository's characteristic failure. That is the
  finding shape to look for -- new syntax in that heredoc is not
  a style point, it is a logging path that stops reporting and
  says nothing.
- If the diff adds or changes no inline `python3`, record the
  block as not applying and say why, rather than leaving the
  reader to guess whether it was considered.

**Then the question no other runbook in the fleet asks, and the
one this brief exists for:**

> **Does a broken change publish nothing, or publish something
> wrong?**

A change that publishes nothing is recoverable: the images on the
site stay as they were, the freshness watchdog notices within
seventy-two hours, and the next night fixes it. A change that
publishes something wrong is not recoverable. It is downloaded by
every guest and every CI runner that boots from that site, for as
long as it takes somebody to notice, and the last time that
happened it was two years.

So for anything in the diff that touches the build, the
transcode, the symlink, the publish or the retention sweep, say
which of the two it fails as. The shapes to hold against it:

- **A stale artefact published under a later label.**
  `build_one` removes `temp.qcow2` before `disk-image-create`
  runs, and checks that the removal worked, because the cleanup
  after the transcode is skipped by every failure between the two
  and by a run killed part way. Without that, a build that exits
  zero and prints its success marker without writing its output
  would publish the previous image under this one's name. That
  was found in the 2026-10-08 audit and fixed in #22. Any change
  that moves, conditions or removes that cleanup is this shape.
- **`latest.qcow2` pointing at a file still in transit.** The
  symlink is sent in a second rsync of its own, after the image,
  because rsync promises nothing about the order it sends files
  in. Collapsing the two rsyncs into one is this shape.
- **The retention sweep deleting the wrong thing.** It keeps the
  seven newest images of a label and deletes the rest, and it
  cannot run `rm` at the far end, so the deletion is an
  `rsync --delete` against a staging directory naming the
  keepers. A listing that parsed as empty would turn "keep
  seven" into "keep nothing", and a deleted image cannot be
  rebuilt as it was. The refusal is the control: nothing is
  deleted unless the keep set contains both the image just
  published and `latest.qcow2`, which were both sent moments
  ago. Changes to the parse, the sort, the `start` arithmetic,
  the include filters or the refusal are all this shape, and the
  sweep is also the one failure that is deliberately not fatal,
  because the image is already published by then.
- **A failure that reports nothing.** The reporting paths are the
  ones that broke in both real outages. If the diff adds a path
  that can end the run, does it still reach the exit trap, the
  run summary and the Loki push? If it adds something that runs
  unattended, what does a human see when it fails?

Out of scope: the CI mesh, the runner images and the conductor
that dispatches the nightly, all of which live in other
repositories -- treat them as the environment this code runs in,
not as things to audit. Also out of scope: redesigning the
publishing transport, and fixing anything. Report, do not edit.

Report findings with severity (critical / high / medium / low /
informational). For each, state the file, the line, the class of
defect, and a recommended fix. For every publishing-path finding,
state explicitly whether it publishes nothing or publishes
something wrong. State the insertion and deletion totals you
measured over the range you were given.

## Management session checklist

After the agents complete:

- [ ] Wave 1 ran in full and every command's output was
      recorded, including the ones that found nothing.
- [ ] Each wave 2 brief was handed over with the concrete range
      substituted in, and each report's insertion and deletion
      totals match it. A report whose totals do not match was run
      again, not triaged.
- [ ] Wave 2 findings reviewed, and each one either fixed or
      declined **in writing**, where the next reader will find
      it.
- [ ] Blocking findings from 2a, 2b and 2c fixed, and the
      verification that proves it stated.
- [ ] Security findings from 2d assessed; critical and high are
      fixed before the push.
- [ ] Every publishing-path finding carries its answer to "fails
      closed or publishes something wrong".
- [ ] `pre-commit run --all-files` and `tools/run-tests.sh`
      clean on the final tree.
- [ ] Commit history is clean: no fixups that should be
      squashed, no accidental files, no WIP subjects.
- [ ] Branch is up to date with `develop`.
- [ ] Ready to push.

### The five questions this file has to answer

A push audit over a whole plan's work has a floor of five
questions, whatever else it asks. Each is answered somewhere
above, and this is where to confirm it:

- [ ] **1. Every recorded landing takes one of the allowed
      forms.** A merge commit with two parents, read against its
      first parent; every commit of a direct landing, or its
      `first..last` range read with the caret; a landing in
      another repository, whose own audit is cited rather than
      run again; or a statement that no range is recoverable,
      naming the paths the audit read instead. This one is about
      the plan's record rather than the diff, so it is checked
      here and not in a wave: read the plan's own record of what
      landed, confirm each entry is one of those forms, and fix
      the record if it is not. An audit cannot be scoped from a
      record that says a single non-merge commit.
- [ ] **2. Anything added that runs unattended reports its own
      failure where a human sees it.** Two things run unattended
      here. The nightly build is dispatched by the conductor and
      reports through the run summary shipped to Loki, the
      per-image logs, and the issues
      `report-build-failures` files and closes. The freshness
      watchdog runs on a GitHub schedule, deliberately off the
      fleet's own infrastructure, and reports by filing an
      issue -- and GitHub disables a scheduled workflow in a
      repository with no commits for sixty days, saying so only
      in the Actions tab, so its silence is not evidence.
      Answered by wave 1 checks 9 and 10 for the trigger and
      token surface, and by 2d's last shape for whether a new
      failure path still reaches a reporting path.
- [ ] **3. No secret or token entered the repository, and no
      private hostname or IP address entered a repository more
      public than the one it came from.** Answered by wave 1
      checks 11, 12 and 13, and by 2d's credential bullet. This
      repository is public, so "more public" means any private
      name at all.
- [ ] **4. Anything removed or renamed has no consumer left,
      checked by grep rather than by assumption, with the greps
      stated.** Name them here. The consumers that are not in
      this repository: image labels are booted by anything
      pointed at the published site, and are baked into
      another repository's CI image lists; `--list-images` is
      read by `tools/check-image-freshness.sh` and
      `tools/image-matrix.sh`; the published directory layout --
      one directory per label, dated file names, a
      `latest.qcow2` symlink, a `.log` beside each image -- is
      read by the freshness check and by every consumer of the
      site. A retired image label is a renamed interface even
      though no code changed.
- [ ] **5. Where the repository publishes something, a broken
      change fails closed.** Answered by 2d's prominent
      question, and it is the one item that must have a sentence
      written against it rather than a tick: say which way each
      publishing-path change fails.
