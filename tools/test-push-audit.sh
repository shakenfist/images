#!/bin/bash

# Execute PUSH-AUDIT.md's wave-1 commands against planted input.
#
# Those commands are fenced shell inside a Markdown runbook, so until
# now nothing ran them: pre-commit lints tools/ and build.sh, and this
# directory's other suites test the scripts rather than the runbook.
# Hand-running the wave before a push found defect after defect in the
# commands themselves, and nearly every one was a check reporting
# clean on input it should have flagged -- which is the hardest defect
# to see by reading, because a command that prints nothing looks the
# same whether it found nothing or read nothing. This suite is what
# notices.
#
# Four properties are deliberate, each answering a way an earlier
# hand-run round fooled itself:
#
# * The commands are extracted from PUSH-AUDIT.md at run time and
#   never copied here. A copy drifts, and a drifted copy that passes
#   is the same failure one level down.
# * The fixture is a git repository of its own, built under a
#   temporary directory from `git archive HEAD` and given its own
#   range. Nothing reads origin/develop: CI checks out a shallow
#   detached tree where that ref does not exist, every wave-1 check
#   reads an empty range as clean, and a suite that leaned on the
#   range would pass in CI while testing nothing. Every fixture
#   commit is guarded against landing anywhere but the fixture.
# * A case that cannot be resolved fails. A check whose text the
#   extraction no longer finds, a planted file the range does not
#   name, a mutation whose target text has moved -- each would
#   otherwise be a pass for nothing, so each is an error here.
# * Mutations are literal replacements that must match exactly once,
#   and every mutant runs under `timeout` with stdin on /dev/null. A
#   mutant that strips a guard against reading stdin hangs by design,
#   so a timeout counts as the mutant having been killed.
#
# Cases are keyed by check number -- the number the runbook's own
# headings, comments and output use -- and not by fenced block. One
# block holds up to five checks, the first builds a venv and the last
# tears it down, so a block is not a runnable unit. The block and
# check inventory is asserted separately, so an edit that splits or
# merges a fence cannot quietly stop a check being covered.
#
# The planted inputs live in tools/fixtures/push-audit/, one file per
# shape, every name ending .in because each is an input copied into a
# fixture rather than an artefact of this repository -- which also
# keeps the captured logs out of .gitignore's *.log. Two of them are
# lists of literal edits rather than inputs:
#
#   mutations.txt                    the breakages, one per record,
#                                    each of which some case must
#                                    notice
#   substitutions.txt                the edits that set a case up: a
#                                    log read from a fixture, a floor
#                                    made impossible, a shape planted
#                                    in the fixture's copy of build.sh
#                                    or image-build.yml
#   check2-run-tests-*.log.in        a real run-tests.sh run, and three
#                                    edits of it: a line beginning
#                                    "=== " inside a suite's own
#                                    output, with and without a count
#                                    under it, and a run that lost
#                                    suites rather than gaining markers
#   check7-*.sh.in                   the shapes check 7 reads: a late
#                                    export, four findings in one file,
#                                    a spaced function opener, an
#                                    opener the strict pattern cannot
#                                    see, and the same late export
#                                    inside a function body with and
#                                    without a top-level assignment of
#                                    the same name
#   check9-added-triggers.yml.in     every trigger the diff grep must
#   check9-list-triggers.yml.in      name, as keys and as a sequence,
#                                    with two near-miss names beside
#                                    them
#   check9-planted-triggers.diff.in  the same trigger set as it reached
#                                    the hand-run round, which as a
#                                    file is not YAML at all
#
# This file is past the 800 lines at which PUSH-AUDIT.md's embedded
# source-file-size block asks whether a file should be split, and check
# 14 of that runbook reports it on any branch that touches it. The
# figure is not restated here, for the reason the runbook gives for not
# restating its own: a file that measures itself carries one baseline
# nothing updates. What follows is the statement of reason the block
# asks for.
#
# The length is two halves of about the same size. The first is the
# machinery: extracting the runbook's fences and numbered checks,
# building the fixture repository and refusing to commit anywhere else,
# the literal-edit engine behind mutations.txt and substitutions.txt,
# and the assertion helpers. The second is the cases, in blocks by
# check number. About a third of all the lines are comments, and they
# are the part that cannot be cut: each one records how an earlier
# hand-run round fooled itself, and whether a case proves anything or
# merely prints is not visible from the code that asserts it.
#
# The seam a split would follow is between those two halves, and it is
# not taken, for three reasons. tools/run-tests.sh globs tools/test-*.sh,
# so a second file under that name becomes another suite: one holding
# only helpers prints no count line, which check 2 then reports as a
# suite that went unread, and one holding only cases moves check 2's
# floor. A name outside the glob avoids both but is not a suite, cannot
# be run on its own, and would be the first shared library under
# tools/, where every suite is self-contained. And the halves are
# read together: this suite's whole claim is that no case passes for
# nothing, which is a property of the assertion helper a case calls, so
# moving the helpers away makes the one review this file exists to
# support the harder one.
#
# That holds while the file stays in the band where length is a
# question rather than a defect. Past roughly 1,500 lines, which this
# file is, the block wants a reason to grow rather than a reason to
# stay. The one growth taken past it is check 6's case against the
# build.sh that ships: every case here ran the checks against planted
# input, so the check written for this repository's two-year defect
# was never pointed at the file that defect would be in, and a case
# that only finds a planted defect in a copy is the vacuous pass this
# suite exists to rule out. The next growth takes the split above
# instead, to a name run-tests.sh does not glob.
#
# Needs no network, no audit range and no root, but not "anywhere":
# the commands it runs are the runbook's, and PUSH-AUDIT.md's preamble
# records that they assume a GNU userland, naming a BSD grep reading
# check 8's back-reference as a literal and so reporting clean as the
# worst case. A suite that inherits that assumption and does not state
# it would report those commands broken on a host they were never
# written for. The preconditions are therefore asserted, not assumed,
# and each one dies naming what to install -- see "preconditions"
# below for what and why:
#
#   tools/test-push-audit.sh

set -o errexit
set -o nounset
set -o pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RUNBOOK="${HERE}/PUSH-AUDIT.md"
FIXTURES="${HERE}/tools/fixtures/push-audit"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

# The runbook's own controls call mktemp, so point it at the work
# directory: their scratch is then cleaned up with everything else.
export TMPDIR="${WORK}"

# Checks 9 and 10 parse YAML through "${PYTHON}", which the runbook's
# setup builds as a venv with PyYAML in it. Building that venv needs
# the network, so the system python3 stands in for it here. The import
# is asserted below rather than left to fail inside the checks: it is
# right that a check which cannot run does not read as clean, but
# roughly twenty cases failing on the same traceback says the
# environment is wrong in twenty places rather than once.
export PYTHON="${PYTHON:-python3}"

# How long a single wave-1 command gets. Generous -- the point is that
# a hung mutant ends the run rather than the suite waiting on it.
RUN_TIMEOUT=120

# The inventory the extraction must find. These are assertions, not
# configuration: if the runbook grows a check or a fence, the number
# changes here in the same commit that changes the runbook, and until
# then the mismatch is a failure rather than a smaller run.
WANT_BLOCKS=10
WANT_WAVE1_BLOCKS=9
WANT_CHECKS=18

passed=0
failed=0

ok()   { printf '  ok    %s\n' "$1"; passed=$(( passed + 1 )); }
fail() { printf '  FAIL  %s\n' "$1"; failed=$(( failed + 1 )); }

# An error in the harness itself, as opposed to a finding about the
# runbook. Everything this reports means the suite stopped measuring
# what it claims to measure, so it stops the run.
die() {
    printf 'FATAL: %s\n' "$1" >&2
    shift
    [ "$#" -eq 0 ] || printf '  %s\n' "$@" >&2
    exit 1
}

# --- preconditions --------------------------------------------------

# Everything the suite needs from the host, asserted once at the top
# rather than discovered inside a case. A missing precondition is not
# a finding about the runbook, so each of these is a die: the whole
# argument of this file is that a command which could not run must not
# be read as a command that found nothing, and that applies to the
# harness as much as to the checks it runs.
#
# GNU grep and GNU awk because PUSH-AUDIT.md's preamble says the
# commands assume a GNU userland and names what goes wrong quietly
# without one -- a BSD grep reads check 8's ERE back-reference as a
# literal '2', matches nothing, and reports clean. Two things here
# depend on gawk in particular: the literal-edit engine below slurps a
# whole file with RS = "\0", which busybox awk reads as the empty
# string and so splits into paragraphs, corrupting the file it writes;
# and mutations.txt's 'hash-order-forced' record injects
# PROCINFO["sorted_in"], which only gawk honours, so under any other
# awk that mutant survives and is reported as the case having passed
# with the check broken. (Debian's mawk 1.3.4 handles RS = "\0" the
# way gawk does, so mawk is not the implementation that breaks it --
# but it does not honour PROCINFO either.)
# Each banner is read into a variable rather than piped into grep: an
# implementation that does not know --version may say so on stdout and
# exit non-zero, and one that does not know it at all must not be left
# reading this suite's stdin, so stdin comes from /dev/null and a
# non-zero exit is not fatal by itself -- the absence of GNU in the
# banner is what decides.
gnu_banner() {
    # $1 the program to ask
    local banner
    banner="$("$1" --version < /dev/null 2>/dev/null || true)"
    case "${banner}" in *GNU*) return 0 ;; *) return 1 ;; esac
}

gnu_banner awk || \
    die "this suite needs GNU awk (gawk)." \
        "PUSH-AUDIT.md's preamble records that the wave-1 commands assume a" \
        "GNU userland, and mutations.txt injects PROCINFO, which only gawk" \
        "honours: under another awk that mutant survives and is reported as" \
        "the case having passed with the check broken. Install gawk, or put" \
        "it first on PATH."
gnu_banner grep || \
    die "this suite needs GNU grep." \
        "A BSD grep reads check 8's ERE back-reference as a literal and" \
        "reports clean, which PUSH-AUDIT.md names as its worst failure class."
"${PYTHON}" -c 'import yaml' < /dev/null 2>/dev/null || \
    die "${PYTHON} cannot import yaml, which checks 9 and 10 parse with." \
        "The runbook builds a venv for this; here the system python3 stands" \
        "in for it. Install python3-yaml, or point PYTHON at an interpreter" \
        "that has PyYAML."
ok 'the host has GNU awk, GNU grep and a python3 that imports yaml'

# --- extract the runbook --------------------------------------------

# Every fenced block in the file, in file order, plus a note of which
# of them are wave 1. Wave 1 is bounded by its own heading and the
# next one at the same level; a block is wave 1 if its opening fence
# falls inside that span. The fences are bare ``` with no info string,
# which is what makes a one-line awk enough.
mkdir -p "${WORK}/blocks"
awk -v outdir="${WORK}/blocks" -v manifest="${WORK}/blocks/wave1.list" '
    /^## / { wave = ($0 ~ /^## Wave 1/) ? 1 : 0 }
    /^```$/ {
        if (inblock) { inblock = 0; next }
        inblock = 1
        n++
        out = sprintf("%s/block-%02d.sh", outdir, n)
        if (wave) printf "%02d\n", n > manifest
        next
    }
    inblock { print > out }
    END { if (inblock) exit 3 }
' "${RUNBOOK}" || die "PUSH-AUDIT.md has an unclosed fenced block."

blocks=("${WORK}"/blocks/block-*.sh)
[ "${#blocks[@]}" -eq "${WANT_BLOCKS}" ] || \
    die "extracted ${#blocks[@]} fenced blocks from PUSH-AUDIT.md, expected ${WANT_BLOCKS}." \
        "A fence was added, removed, split or merged. Re-read the runbook," \
        "fix the counts at the top of this suite, and check that every case" \
        "below still exercises the check it names."

[ -s "${WORK}/blocks/wave1.list" ] || die "found no fenced blocks under the wave 1 heading."
mapfile -t wave1 < "${WORK}/blocks/wave1.list"
[ "${#wave1[@]}" -eq "${WANT_WAVE1_BLOCKS}" ] || \
    die "wave 1 holds ${#wave1[@]} fenced blocks, expected ${WANT_WAVE1_BLOCKS}."

ok "wave 1 is ${#wave1[@]} of ${#blocks[@]} fenced blocks in PUSH-AUDIT.md"

# Each numbered check, as its own runnable fragment. A check begins at
# its own comment header at column zero -- '# 7. ' -- and runs to the
# next such header or to the end of its block. The trailing space in
# the pattern is load-bearing: the runbook also carries lines such as
# '# 8.16.0, which is what Debian 13 packages', and a pattern without
# it would read that as the header for check 8 and hand the wrong text
# to every case keyed on it.
mkdir -p "${WORK}/checks"
wave1_files=()
for n in "${wave1[@]}"; do
    wave1_files+=("${WORK}/blocks/block-${n}.sh")
done
# One awk over all of wave 1's blocks rather than one per block, so
# that the order the checks are numbered in is read across the whole
# wave. A check never spans a fence, so each block starts with no
# check open.
awk -v outdir="${WORK}/checks" -v order="${WORK}/checks/order" '
    FNR == 1 { out = "" }
    match($0, /^# [0-9]+\. /) {
        num = $2
        sub(/\./, "", num)
        out = sprintf("%s/check-%02d.sh", outdir, num)
        print num > order
    }
    out { print > out }
' "${wave1_files[@]}"

mapfile -t found < "${WORK}/checks/order"
[ "${#found[@]}" -eq "${WANT_CHECKS}" ] || \
    die "found ${#found[@]} numbered checks in wave 1, expected ${WANT_CHECKS}."
want=1
for n in "${found[@]}"; do
    [ "${n}" -eq "${want}" ] || \
        die "wave 1's checks are numbered out of order: saw ${n} where ${want} was expected."
    want=$(( want + 1 ))
done
ok "wave 1's ${#found[@]} checks are numbered 1 to ${#found[@]} in file order"

# Which of the eighteen have cases below, and which deliberately do
# not. The count assertions above say the extraction found every
# check; these say what was decided about each one. Without them a
# nineteenth check is covered by bumping WANT_CHECKS, with no case and
# no complaint -- which is the shape of the defect this phase found in
# check 2's own floor, a figure that stayed green while the thing it
# measured went slack. The lists are what make the boundary derivable
# rather than remembered, so adding a check forces a line in one of
# them.
#
# The exemptions are not a backlog ordered by how easy each is: the
# reason each one is here is what a later reader needs, because it is
# what tells them whether their change has made the reason untrue.
COVERED=(2 6 7 9 10)
UNCOVERED=(
    1   # pre-commit over the whole tree; runs the real hooks
    3   # the pinned shellcheck; runs the real shellcheck
    4   # bash -n over the tree; nothing to plant that it would miss
    5   # a new 'shellcheck disable' with no reason above it
    8   # the sudo-that-assumes-an-exported-variable shape
    11  # set -x near tools/publish-credentials.sh
    12  # a private hostname or IP entering the diff
    13  # gitleaks, which needs the binary or the container
    14  # touched files over 800 lines
    15  # long lines
    16  # TODO / FIXME / HACK and new suppressions
    17  # documentation touched alongside code
    18  # the retention arithmetic
)
decided=("${COVERED[@]}" "${UNCOVERED[@]}")
[ "${#decided[@]}" -eq "${WANT_CHECKS}" ] || \
    die "${#decided[@]} of wave 1's ${WANT_CHECKS} checks are listed as covered or exempt." \
        "A check was added, removed or renumbered. Put it in COVERED with a" \
        "case below, or in UNCOVERED with the reason it has none."
for n in "${found[@]}"; do
    seen=0
    for d in "${decided[@]}"; do
        [ "${d}" = "${n}" ] && { seen=1; break; }
    done
    [ "${seen}" -eq 1 ] || \
        die "check ${n} is in neither COVERED nor UNCOVERED." \
            "Nothing below exercises it and nothing says that is deliberate."
done
ok "each of wave 1's ${WANT_CHECKS} checks is covered (${#COVERED[@]}) or exempt with a reason (${#UNCOVERED[@]})"

# The text of one check, or a hard failure. A check whose fragment is
# missing or empty is a case that would otherwise pass silently.
check_text() {
    # $1 check number
    local path
    path="$(printf '%s/checks/check-%02d.sh' "${WORK}" "$1")"
    [ -s "${path}" ] || \
        die "check $1 has no command text in PUSH-AUDIT.md." \
            "Either the check was removed or its '# $1. ' header changed shape."
    printf '%s\n' "${path}"
}

# --- the fixture repository -----------------------------------------

# One base fixture, built once: the committed tree of this checkout,
# in a repository of its own, with a single commit to range against.
# git archive rather than a copy of the working tree, so the fixture
# is the same whether or not the developer has edits in flight -- and
# it works in CI's detached checkout, where HEAD is all there is.
FIXTURE_BASE="${WORK}/fixture-base"
mkdir -p "${FIXTURE_BASE}"
git -C "${HERE}" archive HEAD | tar -x -C "${FIXTURE_BASE}" || \
    die "could not archive HEAD of ${HERE} into a fixture."
[ -f "${FIXTURE_BASE}/build.sh" ] || \
    die "the fixture archive has no build.sh; several checks read it by name."

# Commit author and committer are supplied per command rather than
# written into the fixture's config, because a CI runner may have no
# identity at all and must not be given one.
fixture_git() {
    # $1 fixture directory, then git arguments
    local dir="$1"; shift
    git -C "${dir}" \
        -c user.name='push audit fixture' \
        -c user.email='fixture@invalid' \
        -c commit.gpgsign=false \
        -c core.hooksPath=/dev/null \
        "$@"
}

# The guard every commit this suite makes passes first: it refuses
# anything that is not the fixture. The suite plants defects for a
# living, and a defect committed to the checkout by a wrong variable
# would be indistinguishable from the developer's own work. It is a
# helper of its own rather than the first half of fixture_commit
# because one case has to commit without `git add -A` -- an index-only
# mode change that an add would undo -- and the header's claim that
# every fixture commit is guarded has to be true by construction for
# that case too, not true because the directory it was handed happened
# to come from new_fixture.
fixture_guard() {
    # $1 fixture directory
    local dir="$1" top
    top="$(fixture_git "${dir}" rev-parse --show-toplevel)" || \
        die "${dir} is not a git work tree."
    top="$(cd "${top}" && pwd -P)"
    # The checkout first, because it is the one that would matter: a
    # planted defect committed here is indistinguishable from the
    # developer's own work. Then anything else outside the temporary
    # directory, which catches the rest.
    [ "${top}" != "$(cd "${HERE}" && pwd -P)" ] || \
        die "refusing to commit: ${top} is this checkout, not a fixture."
    case "${top}/" in
        "$(cd "${WORK}" && pwd -P)"/*) ;;
        *) die "refusing to commit: ${top} is outside the fixture directory ${WORK}." ;;
    esac
}

fixture_commit() {
    # $1 fixture directory, $2 message
    local dir="$1" msg="$2"
    fixture_guard "${dir}"
    fixture_git "${dir}" add -A
    fixture_git "${dir}" commit --quiet --no-verify -m "${msg}"
}

fixture_git "${FIXTURE_BASE}" init --quiet --initial-branch=fixture-base .
fixture_commit "${FIXTURE_BASE}" 'the tree under audit'
FIXTURE_ORIGIN="$(fixture_git "${FIXTURE_BASE}" rev-parse HEAD)"

# The clone-shaped refs check 9's publish-gate assertion reads. A
# repository with no refs/remotes/origin/HEAD answers UNCOMPARED,
# which is the right verdict for such a clone and the wrong input for
# every other case here, so the fixture carries the pointer a clone
# has. The name is the whole of what the assertion compares against,
# and it is written here rather than derived: deriving it from the
# gates in the fixture's own image-build.yml would compare the file
# against itself, and CI's checkout has no origin/HEAD to read. The
# cost is that renaming this repository's default branch turns the
# clean case below red until this line follows -- which is the same
# edit the workflow's five gates need, in the same change.
FIXTURE_DEFAULT_BRANCH=develop
fixture_git "${FIXTURE_BASE}" update-ref \
    "refs/remotes/origin/${FIXTURE_DEFAULT_BRANCH}" HEAD
fixture_git "${FIXTURE_BASE}" symbolic-ref refs/remotes/origin/HEAD \
    "refs/remotes/origin/${FIXTURE_DEFAULT_BRANCH}"

# A private copy of the base for one case. Copied rather than reset,
# so a case can leave its fixture behind for the next one to read and
# nothing has to be restored.
new_fixture() {
    # $1 case name
    local dir="${WORK}/case-$1"
    cp -a "${FIXTURE_BASE}" "${dir}"
    printf '%s\n' "${dir}"
}

# A fixture carrying one planted shell script under tools/, which is
# the path check 7's range-driven half walks -- and deliberately not
# tools/test-*.sh, which that half excludes, because a test fixture's
# own defect is not this defect.
plant_script() {
    # $1 case name, $2 fixture input file, $3 path inside the fixture
    local name="$1" input="$2" path="$3" dir
    [ -f "${FIXTURES}/${input}" ] || die "no fixture input named '${input}'."
    dir="$(new_fixture "${name}")"
    mkdir -p "${dir}/$(dirname "${path}")"
    cp "${FIXTURES}/${input}" "${dir}/${path}"
    chmod +x "${dir}/${path}"
    fixture_commit "${dir}" "plant ${name}"
    assert_in_range "${dir}" "${FIXTURE_ORIGIN}..HEAD" "${path}"
    printf '%s\n' "${dir}"
}

# A planted file is only planted if the range names it. An empty range
# is what every wave-1 check reads as clean, so a case that does not
# assert its own input is in range is the vacuous pass this suite
# exists to rule out.
assert_in_range() {
    # $1 fixture directory, $2 range, $3 path that must be in it
    local dir="$1" range="$2" path="$3" changed
    # Capture, then grep a herestring: `git ... | grep -q` can leave git
    # dead of SIGPIPE, which pipefail turns into a false failure.
    changed="$(fixture_git "${dir}" diff --name-only "${range}")" || changed=""
    grep -qxF -- "${path}" <<<"${changed}" || \
        die "${path} is not in the fixture range ${range}; the case would prove nothing."
}

# --- running a check against a fixture ------------------------------

# Run one check's extracted text in a fixture repository. stdin is
# /dev/null because several of these commands end in an awk that reads
# stdin when an argument is missing, and under timeout because that is
# the shape a mutant turns into.
run_check() {
    # $1 check number, $2 fixture directory, $3 range, $4 output file,
    # optionally $5 a replacement for the check's text
    local num="$1" dir="$2" range="$3" out="$4" text="${5:-}"
    local rc=0
    [ -n "${text}" ] || text="$(check_text "${num}")"
    ( cd "${dir}" && AUDIT_RANGE="${range}" \
        timeout "${RUN_TIMEOUT}" bash "${text}" ) < /dev/null > "${out}" 2>&1 || rc=$?
    printf '%s\n' "${rc}"
}

# A signature the run must carry, or the case fails. Fixed strings:
# these are the sentences the runbook promises to print, and a regex
# would quietly tolerate a command that prints something adjacent.
expect_signature() {
    # $1 case name, $2 output file, $3.. signatures
    local name="$1" out="$2" missing=()
    shift 2
    local sig
    for sig in "$@"; do
        grep -qF -- "${sig}" "${out}" || missing+=("${sig}")
    done
    if [ "${#missing[@]}" -eq 0 ]; then
        ok "${name}"
        return 0
    fi
    fail "${name}: unresolved signature"
    printf '          wanted: %s\n' "${missing[@]}"
    sed 's/^/          /' "${out}"
    return 1
}

# Whether a run happened at all. What a check prints is the assertion
# and not what it exits with -- a fenced block is a paste into an
# auditor's shell and its status is whatever its last line returned,
# which is often a cleanup -- but a status of 124 or more is different:
# the run was killed or never started, and that is this suite failing
# to measure rather than a finding about the check.
assert_ran() {
    # $1 case label, $2 exit status, $3 output file
    if [ "$2" -ge 124 ]; then
        fail "$1 timed out or could not be run (exit $2)"
        sed 's/^/          /' "$3"
        return 1
    fi
    return 0
}

# The four counts out of the census line a check printed for one file,
# space-separated, or nothing if the line is absent or not that shape.
# One parser, because assert_census and assert_read differ only in the
# floor they then apply: a change to the census line's format that
# missed one copy would leave that helper unable to parse and
# reporting the absence as "nothing says the check read it" -- a
# finding about the runbook that is really a defect in the helper.
census_counts() {
    # $1 output file, $2 the file the census is for
    CENSUS_PATH="$2" awk '
        BEGIN { p = ENVIRON["CENSUS_PATH"] ": " }
        index($0, p) == 1 {
            s = substr($0, length(p) + 1)
            if (s ~ /^[0-9]+ top-level assignment\(s\) and [0-9]+ reference\(s\) read, plus [0-9]+ across [0-9]+ function scope\(s\)$/) {
                gsub(/[^0-9]+/, " ", s)
                print s
                exit
            }
        }
    ' "$1"
}

# The census line a check prints for a file it walked, asserted as a
# shape with a floor of one rather than as the counts it printed
# today. The line is the proof that the check read the tree it was
# pointed at: a range that names nothing prints no census at all, and
# a file the walk never entered prints zeroes, which is the vacuous
# pass this suite exists to rule out. The counts themselves are a
# measurement of a file that is still being worked on, so an equality
# here would be a baseline guaranteed to rot -- the next ordinary
# assignment added to build.sh would turn this suite red while the
# check it covers was working perfectly, and the finding it reported
# printed fine. Shape and floor catch the symptom; equality would
# only catch the calendar.
assert_census() {
    # $1 case name, $2 output file, $3 the file the census is for
    local name="$1" out="$2" path="$3" counts
    counts="$(census_counts "${out}" "${path}")"
    if [ -z "${counts}" ]; then
        fail "${name}: no census line for ${path}, so nothing says the check read it"
        sed 's/^/          /' "${out}"
        return 1
    fi
    local -a nums=()
    read -r -a nums <<< "${counts}"
    if [ "${#nums[@]}" -ne 4 ]; then
        fail "${name}: ${path}'s census does not carry four counts: ${counts}"
        return 1
    fi
    local n
    for n in "${nums[@]}"; do
        if [ "${n}" -le 0 ]; then
            fail "${name}: ${path}'s census reads zero somewhere: ${nums[*]}"
            sed 's/^/          /' "${out}"
            return 1
        fi
    done
    ok "${name} (${path}: ${nums[0]} assignments and ${nums[1]} references at the top level, ${nums[2]} across ${nums[3]} function scopes)"
    return 0
}

# --- literal edits: mutations, substitutions and plants -------------

# Two lists, one engine. mutations.txt breaks a command, so every
# record in it is something a case has to notice. substitutions.txt
# sets a case up instead: it points a check at a planted log rather
# than at a nested run of this suite, makes a floor impossible, or
# plants a shape in the fixture's copy of a file the checks read by
# name. Breaking and arranging are kept apart by which list a name
# comes from, because a mutation that is really a substitution is a
# case asserting that a defect is still there.
#
# Every edit is literal and must match exactly once. Not a parameter
# substitution and not a sed: both read their pattern as a pattern, so
# an edit whose target text has moved applies to nothing, exits zero,
# and leaves the file identical -- which the case then passes over
# without having tested anything.
MUTATIONS="${FIXTURES}/mutations.txt"
SUBSTITUTIONS="${FIXTURES}/substitutions.txt"
TAB="$(printf '\t')"

literal_edit() {
    # $1 list file, $2 edit name, $3 source file, $4 destination file
    local list="$1" name="$2" src="$3" dst="$4" record from to hits
    record="$(awk -F'\t' -v want="${name}" '$1 == want { print; exit }' "${list}")"
    [ -n "${record}" ] || die "no edit named '${name}' in ${list}."
    from="$(printf '%s' "${record}" | cut -d"${TAB}" -f2)"
    to="$(printf '%s' "${record}" | cut -d"${TAB}" -f3)"
    [ -n "${from}" ] || die "edit '${name}' has no text to find."

    # The whole file as one record, so an edit can span lines, with \N
    # standing for a newline in the list. The commands themselves carry
    # pipes and \n and \t written out as two characters inside awk
    # programs, which is why the fields are separated by a tab and the
    # only escape is a capital N.
    hits="$(FROM="${from}" awk '
        BEGIN { RS = "\0" }
        { from = ENVIRON["FROM"]; gsub(/\\N/, "\n", from); n = length(from)
          s = $0
          while ((i = index(s, from)) > 0) { hits++; s = substr(s, i + n) }
          print hits + 0 }
    ' "${src}")"
    [ "${hits}" -eq 1 ] || \
        die "edit '${name}' matched ${hits} times in ${src}, expected 1." \
            "The text it edits has moved or changed, so the edit would leave the" \
            "file as it was and its case would pass for nothing. Re-read what it" \
            "points at and update ${list}."

    FROM="${from}" TO="${to}" awk '
        BEGIN { RS = "\0" }
        { from = ENVIRON["FROM"]; to = ENVIRON["TO"]
          gsub(/\\N/, "\n", from); gsub(/\\N/, "\n", to)
          i = index($0, from)
          printf "%s", substr($0, 1, i - 1) to substr($0, i + length(from)) }
    ' "${src}" > "${dst}"
    cmp -s "${src}" "${dst}" && die "edit '${name}' changed nothing."
    return 0
}

mutate() {
    # $1 source text, $2 destination, $3 mutation name
    literal_edit "${MUTATIONS}" "$3" "$1" "$2"
}

substitute() {
    # $1 source text, $2 destination, $3 substitution name
    literal_edit "${SUBSTITUTIONS}" "$3" "$1" "$2"
}

# A shape planted in the fixture's own copy of a file the checks read
# by name, so that it is read by the same walk, in the same place, as
# the thing it stands in for. Written back through cat so the file
# keeps its mode: a planted build.sh that stopped being executable
# would be a second change nobody asked for.
plant() {
    # $1 fixture directory, $2 path within it, $3 substitution name
    local dir="$1" path="$2" name="$3"
    [ -f "${dir}/${path}" ] || die "${path} is not in the fixture at ${dir}."
    literal_edit "${SUBSTITUTIONS}" "${name}" "${dir}/${path}" "${WORK}/plant.tmp"
    cat "${WORK}/plant.tmp" > "${dir}/${path}"
    rm -f "${WORK}/plant.tmp"
}

# A mutant must break the case that covers the check. If the case
# still passes, the case was not testing what it claims. A mutant that
# times out is killed: the guard it removed was a guard against
# reading stdin, and hanging is the failure, not a pass.
expect_killed() {
    # $1 mutation name, $2 exit status of the mutant, $3 output file,
    # $4.. signatures the case asserts
    local name="$1" rc="$2" out="$3"
    shift 3
    if [ "${rc}" -eq 124 ]; then
        ok "mutant '${name}' killed by timeout"
        return 0
    fi
    local sig
    for sig in "$@"; do
        if ! grep -qF -- "${sig}" "${out}"; then
            ok "mutant '${name}' killed: it stopped reporting '${sig}'"
            return 0
        fi
    done
    fail "mutant '${name}' survived: the case passed with the check broken"
    sed 's/^/          /' "${out}"
    return 1
}

# The other half of killing a mutant, for the cases that assert
# silence. A check made over-eager does not stop printing anything; it
# starts printing something, so the kill is a signature appearing
# rather than one going missing. Without this the silence cases could
# only be broken by a mutant that also broke a finding, and a silence
# assertion nobody has seen fail is indistinguishable from one wired to
# nothing.
expect_killed_by() {
    # $1 mutation name, $2 exit status of the mutant, $3 output file,
    # $4.. signatures whose appearance is the kill
    local name="$1" rc="$2" out="$3"
    shift 3
    if [ "${rc}" -eq 124 ]; then
        ok "mutant '${name}' killed by timeout"
        return 0
    fi
    local sig
    for sig in "$@"; do
        if grep -qF -- "${sig}" "${out}"; then
            ok "mutant '${name}' killed: it started reporting '${sig}'"
            return 0
        fi
    done
    fail "mutant '${name}' survived: the silence it should have broken held"
    sed 's/^/          /' "${out}"
    return 1
}

# Text a check must not print, which is the whole of what a silence
# case asserts. Fixed strings, and the strings chosen are ones only the
# half under test can produce -- a diff grep's hit carries the +
# prefix the inventory above it never prints -- so the refutation
# cannot be satisfied by the check having fallen silent altogether.
refute_signature() {
    # $1 case name, $2 output file, $3.. text that must not appear
    local name="$1" out="$2" found=()
    shift 2
    local sig
    for sig in "$@"; do
        if grep -qF -- "${sig}" "${out}"; then
            found+=("${sig}")
        fi
    done
    if [ "${#found[@]}" -eq 0 ]; then
        ok "${name}"
        return 0
    fi
    fail "${name}: reported what it must stay silent about"
    printf '          found: %s\n' "${found[@]}"
    sed 's/^/          /' "${out}"
    return 1
}

# A check read a file, asserted without pinning what it found there.
# The census line is the proof: a range that names nothing prints none
# at all, and a file the walk never entered prints zeroes. Weaker than
# assert_census, which can require all four counts of build.sh to be
# positive; a planted fixture with no top level or no function body
# legitimately reads zero in one column, so this asks for the shape and
# for one column above zero.
assert_read() {
    # $1 case name, $2 output file, $3 the file the census is for
    local name="$1" out="$2" path="$3" counts
    counts="$(census_counts "${out}" "${path}")"
    if [ -z "${counts}" ]; then
        fail "${name}: no census line for ${path}, so nothing says the check read it"
        sed 's/^/          /' "${out}"
        return 1
    fi
    local -a nums=()
    read -r -a nums <<< "${counts}"
    local n total=0
    for n in "${nums[@]}"; do
        total=$(( total + n ))
    done
    if [ "${total}" -le 0 ]; then
        fail "${name}: ${path}'s census is all zeroes, so the walk never entered it"
        sed 's/^/          /' "${out}"
        return 1
    fi
    ok "${name} (${path}: ${nums[*]})"
    return 0
}

# A census line of the form "<n> <tail>", with a floor of one. Same
# argument as assert_census: the number is a measurement of a file
# still being worked on, so an equality here would be a baseline
# guaranteed to rot, while a zero is the vacuous pass to rule out.
assert_counted() {
    # $1 case name, $2 output file, $3 the text after the number
    local name="$1" out="$2" tail="$3" n
    n="$(TAIL="${tail}" awk '
        BEGIN { t = ENVIRON["TAIL"] }
        match($0, /^[0-9]+ /) && substr($0, RLENGTH + 1) == t { print $1; exit }
    ' "${out}")"
    if [ -z "${n}" ]; then
        fail "${name}: nothing printed a count of ${tail}"
        sed 's/^/          /' "${out}"
        return 1
    fi
    if [ "${n}" -le 0 ]; then
        fail "${name}: counted zero ${tail}"
        sed 's/^/          /' "${out}"
        return 1
    fi
    ok "${name} (${n} ${tail})"
    return 0
}

# The names a check reported for one file, in the order it reported
# them. One finding per file cannot tell a walk in file order from a
# walk in the interpreter's hash order, because both orders agree; this
# is what reads the order out of a fixture carrying four. Scoped to the
# path, because the check's own controls report findings of their own
# after the range-driven walk has finished.
finding_order() {
    # $1 output file, $2 the path whose findings to read
    awk -v p="$2: " '
        index($0, p) == 1 && match($0, / [A-Za-z_][A-Za-z0-9_]* is used at line /) {
            s = substr($0, RSTART + 1)
            sub(/ is used at line .*/, "", s)
            print s
        }' "$1"
}

assert_order() {
    # $1 case name, $2 output file, $3 the path, $4 the expected names,
    # newline-separated
    local name="$1" out="$2" path="$3" want="$4" got
    got="$(finding_order "${out}" "${path}")"
    if [ -z "${got}" ]; then
        fail "${name}: ${path} produced no findings at all to order"
        sed 's/^/          /' "${out}"
        return 1
    fi
    if [ "${got}" = "${want}" ]; then
        ok "${name} ($(printf '%s' "${got}" | tr '\n' ' '))"
        return 0
    fi
    fail "${name}: the findings came out in the wrong order"
    printf '          wanted: %s\n' "$(printf '%s' "${want}" | tr '\n' ' ')"
    printf '          got:    %s\n' "$(printf '%s' "${got}" | tr '\n' ' ')"
    return 1
}

# A check's text sourced rather than run, with a probe for one name
# afterwards. Only one case needs this: a loop variable that is not
# declared local leaks into the shell of the auditor who pasted the
# block, and a block run as a child process cannot show that.
PROBE_SCRIPT="${WORK}/probe.sh"
cat > "${PROBE_SCRIPT}" <<'PROBE'
# Source a check's text, then say whether it left one name behind in
# the shell that sourced it. The check's text arrives as the first
# argument and the name to look for as the second, so that nothing
# here depends on the caller having expanded anything.
. "$1" >/dev/null 2>&1
probe_name="$2"
printf 'probe: %s=[%s]\n' "${probe_name}" "${!probe_name-unset}"
PROBE

run_check_probed() {
    # $1 check text, $2 fixture directory, $3 range, $4 output file,
    # $5 the variable to probe for
    local text="$1" dir="$2" range="$3" out="$4" var="$5"
    local rc=0
    ( cd "${dir}" && AUDIT_RANGE="${range}" \
        timeout "${RUN_TIMEOUT}" bash "${PROBE_SCRIPT}" "${text}" "${var}" \
    ) < /dev/null > "${out}" 2>&1 || rc=$?
    printf '%s\n' "${rc}"
}

# --- check 2: the unit suites and their counts ----------------------

# Check 2 runs tools/run-tests.sh and reads the counts it printed. The
# first half cannot run here, because this suite is one of the suites
# that runner globs and a case that ran it would run this file inside
# itself. So the log comes from a fixture instead and the half under
# test is the one the defects were in: the awk that attributes each
# count line to the suite that printed it.
#
# Three logs, all of them a real run captured from this repository and
# then edited, because what the awk reads is one suite's output running
# into the next and that is not a shape worth inventing. The planted
# pair carry a line beginning "=== " inside a suite's own output, which
# is how a marker count comes to be inflated, and the short one has
# lost suites rather than gained markers, which is the fall the floor
# exists to catch.
CASE2="$(new_fixture check2)"
RANGE2="${FIXTURE_ORIGIN}..HEAD"
substitute "$(check_text 2)" "${WORK}/check2-log.sh" c2-log-from-fixture

# The floor is then read back to the number of suites those logs were
# captured under. The logs are frozen -- only this suite edits them --
# so the alternative is a case that goes red whenever a suite is added
# to this repository, which is a baseline rotting rather than a check
# failing. What the cases below test is the floor's machinery: that a
# run which lost suites is reported against the floor and a run that
# did not is not. The floor's own value is the live suite count, and it
# is asserted against that directly, below.
substitute "${WORK}/check2-log.sh" "${WORK}/check2.sh" c2-floor-of-the-logs

# The total belongs to the captured log, not to this repository's
# suites, so asserting it is not a baseline on anything that moves:
# only this suite edits these files.
C2_TOTAL='10 suite marker(s), 10 with a verdict: 190 passed, 0 failed'

# The floor the runbook ships against the number of suites there are
# to count. Nothing else compares them: the cases run at the floor
# their captured logs were taken under, and the runbook states the
# figure in prose a reader has to believe. A floor below the count is
# slack in the one direction the floor exists to close -- delete a
# suite, and what remains still clears it, so the check reports clean
# on exactly the input it is there to flag. A floor above the count
# fails every audit instead. So adding or deleting a tools/test-*.sh
# suite moves the floor in the same commit, and this is what says so
# when it does not. Read from the committed tree rather than the
# working one, because the suites run-tests.sh globs are the ones that
# ship.
c2_floor="$(awk '
    match($0, /^awk -v floor=[0-9]+ /) {
        n++
        sub(/^awk -v floor=/, ""); sub(/ .*/, "")
        f = $0
    }
    END { if (n == 1) print f }
' "$(check_text 2)")"
[ -n "${c2_floor}" ] || \
    die "check 2 has no single 'awk -v floor=N' line at column zero." \
        "The floor is what notices a deleted suite, so a case that cannot" \
        "find it is not testing the floor at all."
mapfile -t c2_suites < <(fixture_git "${FIXTURE_BASE}" ls-files -- 'tools/test-*.sh')
if [ "${c2_floor}" -eq "${#c2_suites[@]}" ]; then
    ok "check 2's floor of ${c2_floor} is the ${#c2_suites[@]} suites there are to count"
else
    fail "check 2's floor is ${c2_floor} against ${#c2_suites[@]} committed tools/test-*.sh suites"
fi

run_check2() {
    # $1 fixture log name, $2 output file
    export AUDIT_FIXTURE_LOG="${FIXTURES}/check2-run-tests-$1.log.in"
    [ -f "${AUDIT_FIXTURE_LOG}" ] || die "no check 2 fixture log named '$1'."
    run_check 2 "${CASE2}" "${RANGE2}" "$2" "${WORK}/check2.sh"
}

rc="$(run_check2 real "${WORK}/check2-real.out")"
if assert_ran 'check 2 on a clean run' "${rc}" "${WORK}/check2-real.out"; then
    expect_signature "check 2 reads a clean run as clean" \
        "${WORK}/check2-real.out" "${C2_TOTAL}" 'All suites passed.' || true
    refute_signature "check 2 says nothing else about a clean run" \
        "${WORK}/check2-real.out" 'NO COUNT' 'EXTRA COUNTS' 'UNATTRIBUTED' \
        'ZERO:' 'EXTRACTION FAILED' || true
fi

# A suite that printed its own "=== " line and a count under it. The
# count is the suite's, not a suite of its own, so it is named rather
# than summed: the marker count stays at ten and the total does not
# move.
rc="$(run_check2 planted "${WORK}/check2-planted.out")"
if assert_ran 'check 2 on a planted marker' "${rc}" "${WORK}/check2-planted.out"; then
    expect_signature "check 2 names a second count line rather than summing it" \
        "${WORK}/check2-planted.out" \
        'EXTRA COUNTS: test-publish.sh printed 2 count lines' "${C2_TOTAL}" || true
    refute_signature "check 2 does not count a planted marker as a suite" \
        "${WORK}/check2-planted.out" 'EXTRACTION FAILED' '11 suite marker(s)' \
        '12 suite marker(s)' || true
fi

# The same shape without a count line under it, which is the one that
# used to pass: the planted marker took the next suite's verdict, the
# totals still added up, and nothing said a suite had gone unread.
rc="$(run_check2 silent "${WORK}/check2-silent.out")"
if assert_ran 'check 2 on a silent planted marker' "${rc}" "${WORK}/check2-silent.out"; then
    expect_signature "check 2 reads past a planted marker with no count of its own" \
        "${WORK}/check2-silent.out" "${C2_TOTAL}" || true
    refute_signature "check 2 stays silent about a planted marker" \
        "${WORK}/check2-silent.out" 'NO COUNT' 'EXTRA COUNTS' 'UNATTRIBUTED' \
        'EXTRACTION FAILED' '11 suite marker(s)' || true
fi

# And the floor, which is the other direction: suites that stopped
# reporting at all.
rc="$(run_check2 short "${WORK}/check2-short.out")"
if assert_ran 'check 2 on a short run' "${rc}" "${WORK}/check2-short.out"; then
    expect_signature "check 2 fails a run that lost suites" \
        "${WORK}/check2-short.out" \
        'EXTRACTION FAILED: 3 suite marker(s) against a floor of 10' || true
fi

# The mutant: the marker pattern loosened back to a bare "=== ", which
# is what counted a suite's own output as another suite. It kills both
# planted cases -- the first by the inflated count it was named for,
# the second by reporting a suite with no verdict where the shipped
# pattern reports nothing at all.
mutate "${WORK}/check2.sh" "${WORK}/check2-mutant.sh" c2-loose-marker
export AUDIT_FIXTURE_LOG="${FIXTURES}/check2-run-tests-silent.log.in"
rc="$(run_check 2 "${CASE2}" "${RANGE2}" "${WORK}/check2-mutant.out" \
    "${WORK}/check2-mutant.sh")"
expect_killed_by c2-loose-marker "${rc}" "${WORK}/check2-mutant.out" \
    'NO COUNT' '11 suite marker(s)' || true
unset AUDIT_FIXTURE_LOG

# --- check 6: release codename against label and extras -------------

# The build.sh that ships, read by the check as it ships. The clean
# verdict is the whole assertion, because nothing else the check can
# print satisfies it: a release paired with two label versions, a
# distro and release paired with two extras elements, a build call
# with no output= of its own, two extras elements on one line, a label
# carrying no version, and a parse that fell under its own floor all
# set the same flag, and that flag is what suppresses the verdict. The
# control fenced beside the check cannot supply the string either --
# the control's input is the historical defect, so its verdict is
# always a MISMATCH, which is why the planted case below asserts
# MISMATCH strings and this one asserts the sentence the control never
# reaches.
#
# It is this case that makes the planted one mean anything. The
# planted case proves the awk still finds a defect written into a
# copy; until this one nothing ran the check against the file that
# ships, so a release that disagreed with its label in build.sh
# itself left every case green -- the defect this check was written
# for passing the suite that covers it. What the case adds is bounded
# by what the check can see: the invariant is a disagreement between
# blocks, so a block that is the only one of its release is as
# invisible here as the runbook says it is, and a wrong output
# filename is not check 6's business at all. The verify-release
# element is the control for both, at build time.
#
# The base fixture is HEAD's tree, extracted by git archive at run
# time like everything else here: no copy of the dispatch table lives
# in this suite and nothing is run inside the checkout. It is HEAD and
# not the working tree, so a dispatch block edited and not yet
# committed is read by CI rather than here. Its range is empty, which
# costs nothing: check 6 reads build.sh whole and never looks at the
# range, and that is what lets the base fixture serve as a case
# without a fixture of its own.
rc="$(run_check 6 "${FIXTURE_BASE}" "${FIXTURE_ORIGIN}..HEAD" "${WORK}/check6-real.out")"
if assert_ran 'check 6 against the shipped build.sh' "${rc}" "${WORK}/check6-real.out"; then
    expect_signature "check 6 finds no mismatch in the build.sh that ships" \
        "${WORK}/check6-real.out" \
        'Every release pairs with one label version, and with one extras element per distro.' || true
    assert_counted "check 6 parsed the dispatch blocks build.sh ships" \
        "${WORK}/check6-real.out" 'dispatch block(s) parsed.' || true
fi

# This repository's own defect, and the reason check 6 exists: three
# images were built from bullseye while their labels said 12 and their
# element list said debian-12-extras, for two years, because nothing
# compared the three. Planted by moving one dispatch block's release
# back a codename in the fixture's copy of build.sh, so the parse reads
# it where it reads the real thing.
CASE6="$(new_fixture check6-release-mismatch)"
plant "${CASE6}" build.sh build-release-mismatch
fixture_commit "${CASE6}" 'build an image from the wrong Debian release'
RANGE6="${FIXTURE_ORIGIN}..HEAD"
assert_in_range "${CASE6}" "${RANGE6}" 'build.sh'
rc="$(run_check 6 "${CASE6}" "${RANGE6}" "${WORK}/check6.out")"
if assert_ran 'check 6' "${rc}" "${WORK}/check6.out"; then
    # Both halves of the comparison, because a codename moved back
    # disagrees with the label version and with the extras element, and
    # a check that noticed only one of them would have missed this
    # repository's defect in one of the two ways it was visible.
    expect_signature "check 6 reports a release paired with two label versions" \
        "${WORK}/check6.out" \
        'MISMATCH: release bullseye pairs with label versions 11 and 12' \
        'MISMATCH: distro debian-xfce release bullseye pairs with extras elements debian-old-extras and debian-12-extras' || true
    assert_counted "check 6 parsed the dispatch blocks it was pointed at" \
        "${WORK}/check6.out" 'dispatch block(s) parsed.' || true
fi

# --- check 7: a value interpolated before it is assigned ------------

# The shape the check exists for, planted in a shell script this
# change adds: an export whose value reads a variable the next line
# assigns. The planted file is a tools/ script because that is the
# path check 7's range-driven half walks, and it is deliberately not
# named tools/test-*.sh, which that half excludes.
CASE7="$(new_fixture check7-late-assignment)"
mkdir -p "${CASE7}/tools"
cp "${FIXTURES}/check7-late-export.sh.in" "${CASE7}/tools/push-log.sh"
chmod +x "${CASE7}/tools/push-log.sh"
fixture_commit "${CASE7}" 'ship the log from a URL built too early'
RANGE7="${FIXTURE_ORIGIN}..HEAD"
assert_in_range "${CASE7}" "${RANGE7}" 'tools/push-log.sh'

# Two signatures, and both have to be there. The first is the case: its
# line numbers are the planted fixture's own, which only this suite
# edits. The second is the control the runbook ships with the check,
# generated by the check's own text, so it moves only when the runbook
# moves -- and it has to be there because a check that has stopped
# skipping heredocs or comments reports more than the control's one
# line rather than fewer. Neither measures a file anyone else is
# changing; build.sh's census, which does, is asserted as a floor
# below.
SIGS7=(
    'tools/push-log.sh: LOKI_HOST is used at line 9 and first assigned at line 10'
    'control.sh: BAR is used at line 1 and first assigned at line 2'
)
rc="$(run_check 7 "${CASE7}" "${RANGE7}" "${WORK}/check7.out")"
if assert_ran 'check 7' "${rc}" "${WORK}/check7.out"; then
    expect_signature "check 7 reports a value used before it is assigned" \
        "${WORK}/check7.out" "${SIGS7[@]}" || true
    assert_census "check 7 walked the tree it was pointed at" \
        "${WORK}/check7.out" build.sh || true
fi

# And the same case against a broken check 7, to show the case can
# tell. The mutation makes the late-assignment comparison vacuous, so
# every finding disappears while the census lines stay: a check in
# exactly the state this suite exists to catch, loud about how much it
# read and silent about what it found.
mutate "$(check_text 7)" "${WORK}/check7-mutant.sh" late-comparison-vacuous
rc="$(run_check 7 "${CASE7}" "${RANGE7}" "${WORK}/check7-mutant.out" \
    "${WORK}/check7-mutant.sh")"
expect_killed late-comparison-vacuous "${rc}" "${WORK}/check7-mutant.out" "${SIGS7[@]}" || true

# Four findings in one file, which is the only input that can tell a
# walk in file order from a walk in the interpreter's hash order: with
# one finding per file the two orders agree and nothing pins either.
CASE7M="$(plant_script check7-multi-finding check7-multi-finding.sh.in tools/census-report.sh)"
ORDER7M='zulu
yankee
xray
whisky'
rc="$(run_check 7 "${CASE7M}" "${RANGE7}" "${WORK}/check7-multi.out")"
if assert_ran 'check 7 on four findings' "${rc}" "${WORK}/check7-multi.out"; then
    assert_order "check 7 reports its findings in file order" \
        "${WORK}/check7-multi.out" tools/census-report.sh "${ORDER7M}" || true
    assert_read "check 7 read the file it reported on" \
        "${WORK}/check7-multi.out" tools/census-report.sh || true
    # The shipped control's own silence, which is the twelfth round's
    # second shape: a global the caller sets and the body defaults is
    # read in the body and assigned at the top level, and reporting it
    # is how a check that reads function bodies starts reporting every
    # default a function applies.
    refute_signature "check 7 says nothing about a global the body defaults" \
        "${WORK}/check7-multi.out" 'GLOBAL is used' 'stop_reason is used' || true
fi

# The hash-order walk restored, which is what the ordered walk
# replaced. The kill is the order moving rather than a finding
# disappearing, and if this host's gawk happens to hash in insertion
# order the mutant is run again with a traversal forced -- the order
# being unspecified is the defect, so a host that happens to agree is
# not the mutant surviving.
mutate "$(check_text 7)" "${WORK}/c7-hash-a.sh" hash-order-walk-loop
mutate "${WORK}/c7-hash-a.sh" "${WORK}/c7-hash.sh" hash-order-walk-split
rc="$(run_check 7 "${CASE7M}" "${RANGE7}" "${WORK}/c7-hash.out" "${WORK}/c7-hash.sh")"
got7="$(finding_order "${WORK}/c7-hash.out" tools/census-report.sh)"
if [ "${rc}" -eq 124 ] || [ "${got7}" != "${ORDER7M}" ]; then
    ok "mutant 'hash-order-walk' killed: the findings came out in another order"
else
    mutate "${WORK}/c7-hash.sh" "${WORK}/c7-hash-forced.sh" hash-order-forced
    rc="$(run_check 7 "${CASE7M}" "${RANGE7}" "${WORK}/c7-hash-forced.out" \
        "${WORK}/c7-hash-forced.sh")"
    got7="$(finding_order "${WORK}/c7-hash-forced.out" tools/census-report.sh)"
    if [ "${got7}" != "${ORDER7M}" ]; then
        ok "mutant 'hash-order-walk' killed under a forced traversal"
    else
        fail "mutant 'hash-order-walk' survived: the order is not being pinned"
        sed 's/^/          /' "${WORK}/c7-hash-forced.out"
    fi
fi

# And the control for that mutant: the shipped walk, with the same
# traversal forced, must not move. Otherwise the kill above would only
# say that the two orders differ, not which one the check guarantees.
mutate "$(check_text 7)" "${WORK}/c7-forced.sh" hash-order-forced
rc="$(run_check 7 "${CASE7M}" "${RANGE7}" "${WORK}/c7-forced.out" "${WORK}/c7-forced.sh")"
if assert_ran 'check 7 under a forced traversal' "${rc}" "${WORK}/c7-forced.out"; then
    assert_order "check 7's order survives a forced awk traversal" \
        "${WORK}/c7-forced.out" tools/census-report.sh "${ORDER7M}" || true
fi

# The loop variable, which must not leak into the shell of the auditor
# who pasted the block. Sourced rather than run, because a block run as
# a child process cannot show a leak.
PROBE7='probe: a=[unset]'
rc="$(run_check_probed "$(check_text 7)" "${CASE7M}" "${RANGE7}" \
    "${WORK}/c7-probe.out" a)"
if assert_ran "check 7's leak probe" "${rc}" "${WORK}/c7-probe.out"; then
    expect_signature "check 7 leaves no loop variable behind" \
        "${WORK}/c7-probe.out" "${PROBE7}" || true
fi
mutate "$(check_text 7)" "${WORK}/c7-local.sh" dropped-local-a
rc="$(run_check_probed "${WORK}/c7-local.sh" "${CASE7M}" "${RANGE7}" \
    "${WORK}/c7-local.out" a)"
expect_killed dropped-local-a "${rc}" "${WORK}/c7-local.out" "${PROBE7}" || true

# A function opener with a space before or inside its parentheses is
# function scope to bash and is correctly scoped here, so the
# cross-check between openers seen and scopes entered must not fire.
# The relaxed pattern is what makes that true, and the mutant is the
# pattern that cried wolf.
CASE7S="$(plant_script check7-spaced-opener check7-spaced-opener.sh.in tools/spaced.sh)"
rc="$(run_check 7 "${CASE7S}" "${RANGE7}" "${WORK}/c7-spaced.out")"
if assert_ran 'check 7 on a spaced function opener' "${rc}" "${WORK}/c7-spaced.out"; then
    refute_signature "check 7 does not cry wolf over a spaced function opener" \
        "${WORK}/c7-spaced.out" 'tools/spaced.sh: EXTRACTION FAILED' || true
    assert_read "check 7 read the spaced opener's file" \
        "${WORK}/c7-spaced.out" tools/spaced.sh || true
fi
mutate "$(check_text 7)" "${WORK}/c7-paren.sh" adjacent-paren-loose
rc="$(run_check 7 "${CASE7S}" "${RANGE7}" "${WORK}/c7-paren.out" "${WORK}/c7-paren.sh")"
expect_killed_by adjacent-paren-loose "${rc}" "${WORK}/c7-paren.out" \
    'tools/spaced.sh: EXTRACTION FAILED' || true

# The other direction, and the reason the relaxation is not a blind
# spot: an opener the relaxed pattern can see and the strict one cannot
# is a function body the walk never entered, so the two counts
# disagree and the cross-check has to say so rather than printing a
# census over a region it did not read.
CASE7U="$(plant_script check7-unscoped-opener check7-unscoped-opener.sh.in tools/indented.sh)"
rc="$(run_check 7 "${CASE7U}" "${RANGE7}" "${WORK}/c7-unscoped.out")"
if assert_ran 'check 7 on an opener it cannot scope' "${rc}" "${WORK}/c7-unscoped.out"; then
    expect_signature "check 7 reports an opener it saw but never scoped" \
        "${WORK}/c7-unscoped.out" \
        'tools/indented.sh: EXTRACTION FAILED: 1 line(s) look like a function opener but 0 scope(s) were entered' || true
fi

# An export inside a function body whose dependency the next line of
# the same body assigns: the shape in the one region an unindented scan
# never read.
CASE7F="$(plant_script check7-fn-late-export check7-fn-late-export.sh.in tools/cache-url.sh)"
rc="$(run_check 7 "${CASE7F}" "${RANGE7}" "${WORK}/c7-fn.out")"
if assert_ran 'check 7 inside a function body' "${rc}" "${WORK}/c7-fn.out"; then
    expect_signature "check 7 reports a late assignment inside a function body" \
        "${WORK}/c7-fn.out" \
        'tools/cache-url.sh: cachedir is used at line 10 and first assigned at line 11, both inside build_one()' || true
fi

# The same shape with the name also assigned at the top level, which
# must stay silent: a function reads what its caller set, and whether
# the body runs before or after that line is not something the text
# says.
CASE7T="$(plant_script check7-fn-also-top-level check7-fn-also-top-level.sh.in tools/cache-url.sh)"
rc="$(run_check 7 "${CASE7T}" "${RANGE7}" "${WORK}/c7-top.out")"
if assert_ran 'check 7 on a name the top level also assigns' "${rc}" "${WORK}/c7-top.out"; then
    refute_signature "check 7 stays silent on a name the top level also assigns" \
        "${WORK}/c7-top.out" 'tools/cache-url.sh: cachedir is used' || true
    assert_read "check 7 read the file it stayed silent about" \
        "${WORK}/c7-top.out" tools/cache-url.sh || true
fi

# The same shape at the top level of the real build.sh rather than in a
# file invented beside it: an export of a log name reading a datestamp
# assigned hundreds of lines further down. The line numbers are not
# asserted, because they are build.sh's and build.sh moves.
CASE7B="$(new_fixture check7-build-late-datestamp)"
plant "${CASE7B}" build.sh build-late-datestamp
fixture_commit "${CASE7B}" 'name the summary log before the datestamp exists'
assert_in_range "${CASE7B}" "${RANGE7}" 'build.sh'
rc="$(run_check 7 "${CASE7B}" "${RANGE7}" "${WORK}/c7-build.out")"
if assert_ran 'check 7 on build.sh itself' "${rc}" "${WORK}/c7-build.out"; then
    expect_signature "check 7 reports a late assignment in build.sh" \
        "${WORK}/c7-build.out" 'build.sh: datestamp is used at line ' || true
    assert_census "check 7 still walked all of build.sh" \
        "${WORK}/c7-build.out" build.sh || true
fi

# Each floor on its own and then both together, which must report
# twice: a single failure line masking the other is how a top level
# that read nothing passes on the strength of the function bodies.
for floor in top fn both; do
    substitute "$(check_text 7)" "${WORK}/c7-floor-${floor}.sh" "c7-floor-${floor}"
    rc="$(run_check 7 "${CASE7}" "${RANGE7}" "${WORK}/c7-floor-${floor}.out" \
        "${WORK}/c7-floor-${floor}.sh")"
    assert_ran "check 7 under an impossible ${floor} floor" "${rc}" \
        "${WORK}/c7-floor-${floor}.out" || continue
    case "${floor}" in
        top) expect_signature "check 7 fails an impossible top-level floor" \
                "${WORK}/c7-floor-top.out" \
                'read at the top level against a floor of 200' || true ;;
        fn)  expect_signature "check 7 fails an impossible function-body floor" \
                "${WORK}/c7-floor-fn.out" \
                'read inside function bodies against a floor of 200' || true ;;
        both) expect_signature "check 7's two floors fail independently" \
                "${WORK}/c7-floor-both.out" \
                'read at the top level against a floor of 200' \
                'read inside function bodies against a floor of 200' || true ;;
    esac
done

# --- check 9: the trigger set of every workflow ---------------------

# Two planted workflows, one carrying every trigger the diff grep must
# name as a key and one carrying them as a sequence, plus the two
# shapes the grep must not name: workflow_dispatch, which is the
# trigger the runbook wants, and a key whose name merely begins with a
# trigger's. The refutations are keyed on the + prefix only the grep
# prints, so they cannot be satisfied by the check having fallen silent
# altogether.
CASE9="$(new_fixture check9-added-triggers)"
cp "${FIXTURES}/check9-added-triggers.yml.in" \
    "${CASE9}/.github/workflows/planted-triggers.yml"
cp "${FIXTURES}/check9-list-triggers.yml.in" \
    "${CASE9}/.github/workflows/planted-list-triggers.yml"
fixture_commit "${CASE9}" 'add two workflows with triggers of their own'
RANGE9="${FIXTURE_ORIGIN}..HEAD"
assert_in_range "${CASE9}" "${RANGE9}" '.github/workflows/planted-triggers.yml'
assert_in_range "${CASE9}" "${RANGE9}" '.github/workflows/planted-list-triggers.yml'
rc="$(run_check 9 "${CASE9}" "${RANGE9}" "${WORK}/check9.out")"
if assert_ran 'check 9 on added triggers' "${rc}" "${WORK}/check9.out"; then
    expect_signature "check 9 names every trigger added in the range" \
        "${WORK}/check9.out" 'workflows read: ' \
        '+on:' '+  push:' '+  pull_request:' '+  pull_request_target:' \
        '+  workflow_run:' '+  schedule:' '+  issue_comment:' \
        '+  workflow_call:' '+  - workflow_call' || true
    expect_signature "check 9 forbids a fork-writable trigger wherever it sits" \
        "${WORK}/check9.out" \
        'FORBIDDEN: .github/workflows/planted-triggers.yml is triggered by pull_request_target workflow_run' || true
    refute_signature "check 9's grep leaves dispatch and near-miss names alone" \
        "${WORK}/check9.out" '+  workflow_dispatch:' '+  workflow_callbacks: nope' || true
    # The publish gate read against the fixture's default-branch
    # pointer. The count of gates is deliberately not in the
    # signature: a sixth gated step is a legitimate change and would
    # turn this red while the check was working, which is the kind of
    # baseline this suite asserts shapes instead of.
    expect_signature "check 9 reads the publish gate out of the shipped workflow" \
        "${WORK}/check9.out" \
        'publish gate(s) naming develop' || true
    refute_signature "check 9 clears a publish gate that names the default branch" \
        "${WORK}/check9.out" \
        'FORBIDDEN: .github/workflows/image-build.yml gates publishing' \
        'UNCOMPARED: .github/workflows/image-build.yml' || true
fi
mutate "$(check_text 9)" "${WORK}/c9-dispatch.sh" c9-dispatch-in-grep
rc="$(run_check 9 "${CASE9}" "${RANGE9}" "${WORK}/c9-dispatch.out" \
    "${WORK}/c9-dispatch.sh")"
expect_killed_by c9-dispatch-in-grep "${rc}" "${WORK}/c9-dispatch.out" \
    '+  workflow_dispatch:' || true
mutate "$(check_text 9)" "${WORK}/c9-nearmiss.sh" c9-near-miss-unanchored
rc="$(run_check 9 "${CASE9}" "${RANGE9}" "${WORK}/c9-nearmiss.out" \
    "${WORK}/c9-nearmiss.sh")"
expect_killed_by c9-near-miss-unanchored "${rc}" "${WORK}/c9-nearmiss.out" \
    '+  workflow_callbacks: nope' || true

# The dispatch-only gate, in the three ways it can fail: the trigger
# set grows, the file is renamed out from under the rule, and the
# directory is not there at all.
CASE9D="$(new_fixture check9-dispatch-plus-push)"
plant "${CASE9D}" .github/workflows/image-build.yml wf-dispatch-plus-push
fixture_commit "${CASE9D}" 'let a push start the build'
assert_in_range "${CASE9D}" "${RANGE9}" '.github/workflows/image-build.yml'
rc="$(run_check 9 "${CASE9D}" "${RANGE9}" "${WORK}/c9-push.out")"
if assert_ran 'check 9 on a second trigger' "${rc}" "${WORK}/c9-push.out"; then
    expect_signature "check 9 forbids anything but dispatch on the build workflow" \
        "${WORK}/c9-push.out" \
        'FORBIDDEN: .github/workflows/image-build.yml must be triggered by workflow_dispatch alone' || true
fi

CASE9R="$(new_fixture check9-gate-renamed)"
fixture_git "${CASE9R}" mv .github/workflows/image-build.yml \
    .github/workflows/image-build-nightly.yml
fixture_commit "${CASE9R}" 'rename the build workflow'
rc="$(run_check 9 "${CASE9R}" "${RANGE9}" "${WORK}/c9-renamed.out")"
if assert_ran 'check 9 on a renamed gate' "${rc}" "${WORK}/c9-renamed.out"; then
    expect_signature "check 9 says so when the file its rule is keyed on is gone" \
        "${WORK}/c9-renamed.out" \
        'FORBIDDEN: .github/workflows/image-build.yml was not among the workflows read' || true
fi

CASE9E="$(new_fixture check9-no-workflows)"
rm -rf "${CASE9E}/.github/workflows"
fixture_commit "${CASE9E}" 'remove every workflow'
rc="$(run_check 9 "${CASE9E}" "${RANGE9}" "${WORK}/c9-empty.out")"
if assert_ran 'check 9 on an empty directory' "${rc}" "${WORK}/c9-empty.out"; then
    expect_signature "check 9 reads no workflows as a finding, not as clean" \
        "${WORK}/c9-empty.out" 'FORBIDDEN: no workflow files found' || true
fi

# A fork-writable trigger on a workflow the dispatch-only rule says
# nothing about, which is why the parse reads every file rather than
# the one the rule names.
CASE9F="$(new_fixture check9-fork-writable-elsewhere)"
plant "${CASE9F}" .github/workflows/ci.yml ci-fork-writable
fixture_commit "${CASE9F}" 'run CI on a fork-authored pull request'
assert_in_range "${CASE9F}" "${RANGE9}" '.github/workflows/ci.yml'
rc="$(run_check 9 "${CASE9F}" "${RANGE9}" "${WORK}/c9-fork.out")"
if assert_ran 'check 9 on another workflow' "${rc}" "${WORK}/c9-fork.out"; then
    expect_signature "check 9 forbids pull_request_target outside the build workflow" \
        "${WORK}/c9-fork.out" \
        'FORBIDDEN: .github/workflows/ci.yml is triggered by pull_request_target' || true
fi

# The trigger set as the hand-run round planted it, read as a file
# rather than as a diff: every forbidden trigger in one workflow,
# with the near-miss name below them folding into a plain scalar the
# way YAML says it does. Named to sort first in the glob, because a
# file that stopped the loop would take every workflow after it with
# it, and the inventory line for image-build.yml is what says the loop
# ran on.
#
# A workflow that is not YAML at all is deliberately not a case here:
# pre-commit's check-yaml runs over every .yml in this repository, so
# that file cannot reach a range the audit reads.
CASE9P="$(new_fixture check9-planted-round-input)"
sed -e '1d' -e 's/^+//' "${FIXTURES}/check9-planted-triggers.diff.in" \
    > "${CASE9P}/.github/workflows/aa-planted-triggers.yml"
fixture_commit "${CASE9P}" 'add the planted trigger set as a workflow'
assert_in_range "${CASE9P}" "${RANGE9}" '.github/workflows/aa-planted-triggers.yml'
rc="$(run_check 9 "${CASE9P}" "${RANGE9}" "${WORK}/c9-planted.out")"
if assert_ran 'check 9 on the planted trigger set' "${rc}" "${WORK}/c9-planted.out"; then
    expect_signature "check 9 forbids the planted set and reads the workflows after it" \
        "${WORK}/c9-planted.out" \
        'FORBIDDEN: .github/workflows/aa-planted-triggers.yml is triggered by pull_request_target workflow_run' \
        '.github/workflows/image-build.yml: workflow_dispatch' || true
fi

# The publish gate: the half of check 9 that no diff grep sees, and
# the half a landing has already walked through once. These cases
# assert the verdict line rather than the exit status, as the rest of
# the suite does, and they do not assert that their input is in the
# range: the gate is read at the tip, so the census line is what says
# the check read anything, exactly as it is for check 7's build.sh.
CASE9G="$(new_fixture check9-gate-split)"
plant "${CASE9G}" .github/workflows/image-build.yml wf-gate-off-default
fixture_commit "${CASE9G}" 'publish from a second branch as well'
rc="$(run_check 9 "${CASE9G}" "${RANGE9}" "${WORK}/c9-gate-split.out")"
if assert_ran 'check 9 on a gate naming two branches' "${rc}" \
        "${WORK}/c9-gate-split.out"; then
    expect_signature "check 9 forbids a publish gate split across branches" \
        "${WORK}/c9-gate-split.out" \
        'FORBIDDEN: .github/workflows/image-build.yml gates publishing on 2 branches: develop master' || true
fi

# The direction that reads as green: the gates did not move, the
# default branch did. Nothing is committed here, so the range is
# empty and the diff greps print nothing -- which is the state this
# whole wave mistrusts, and the reason the verdict comes from the tip
# read instead.
CASE9M="$(new_fixture check9-default-moved)"
fixture_git "${CASE9M}" update-ref refs/remotes/origin/main HEAD
fixture_git "${CASE9M}" symbolic-ref refs/remotes/origin/HEAD \
    refs/remotes/origin/main
rc="$(run_check 9 "${CASE9M}" "${RANGE9}" "${WORK}/c9-moved.out")"
C9_MOVED='FORBIDDEN: .github/workflows/image-build.yml gates publishing on develop, not on main, '
C9_MOVED+='the branch the remote defaults to'
if assert_ran 'check 9 on a moved default branch' "${rc}" "${WORK}/c9-moved.out"; then
    expect_signature "check 9 forbids a gate the default branch has left behind" \
        "${WORK}/c9-moved.out" \
        "${C9_MOVED}" || true
fi
mutate "$(check_text 9)" "${WORK}/c9-gate-eq.sh" c9-gate-equality-inverted
rc="$(run_check 9 "${CASE9M}" "${RANGE9}" "${WORK}/c9-gate-eq.out" \
    "${WORK}/c9-gate-eq.sh")"
expect_killed c9-gate-equality-inverted "${rc}" "${WORK}/c9-gate-eq.out" \
    "${C9_MOVED}" || true

# A repository with no default-branch pointer, which is what CI's own
# checkout is: the comparison cannot be made, and saying so is the
# verdict rather than a silence.
CASE9H="$(new_fixture check9-no-origin-head)"
fixture_git "${CASE9H}" symbolic-ref -d refs/remotes/origin/HEAD
rc="$(run_check 9 "${CASE9H}" "${RANGE9}" "${WORK}/c9-no-head.out")"
if assert_ran 'check 9 with no default-branch pointer' "${rc}" \
        "${WORK}/c9-no-head.out"; then
    expect_signature "check 9 reports a gate it could not compare" \
        "${WORK}/c9-no-head.out" \
        'UNCOMPARED: .github/workflows/image-build.yml gates publishing on develop' || true
fi

# No gate at all, which is what a refactor leaves behind: the trigger
# set is still the one the dispatch-only rule wants, and every publish
# step now runs from whatever branch the dispatch came from. A
# replacement file rather than an edit, because taking five
# expressions out of one file is five literal edits that each have to
# keep matching.
CASE9U="$(new_fixture check9-ungated-publish)"
cp "${FIXTURES}/check9-ungated-build.yml.in" \
    "${CASE9U}/.github/workflows/image-build.yml"
fixture_commit "${CASE9U}" 'take the publish gates out'
rc="$(run_check 9 "${CASE9U}" "${RANGE9}" "${WORK}/c9-ungated.out")"
if assert_ran 'check 9 on an ungated publish' "${rc}" "${WORK}/c9-ungated.out"; then
    expect_signature "check 9 forbids a publish nothing gates" \
        "${WORK}/c9-ungated.out" \
        'FORBIDDEN: .github/workflows/image-build.yml gates publishing on no branch at all' || true
fi

# A branch list rewritten in the block form, where the branches: key
# does not change and only the names under it do. That is the shape of
# the landing the trigger grep read as clean, so both sides of it are
# asserted: the name that arrived and the name that left.
CASE9B="$(new_fixture check9-branch-list-rewritten)"
plant "${CASE9B}" .github/workflows/gitleaks.yml wf-branch-list-rewritten
fixture_commit "${CASE9B}" 'scan a different branch'
assert_in_range "${CASE9B}" "${RANGE9}" '.github/workflows/gitleaks.yml'
rc="$(run_check 9 "${CASE9B}" "${RANGE9}" "${WORK}/c9-branches.out")"
if assert_ran 'check 9 on a rewritten branch list' "${rc}" \
        "${WORK}/c9-branches.out"; then
    expect_signature "check 9 names both sides of a rewritten branch list" \
        "${WORK}/c9-branches.out" '-      - develop' '+      - master' || true
fi
mutate "$(check_text 9)" "${WORK}/c9-branch-key.sh" c9-branch-list-key-only
rc="$(run_check 9 "${CASE9B}" "${RANGE9}" "${WORK}/c9-branch-key.out" \
    "${WORK}/c9-branch-key.sh")"
expect_killed c9-branch-list-key-only "${rc}" "${WORK}/c9-branch-key.out" \
    '+      - master' || true

# --- check 10: which job can reach an issue-writing token -----------

# Thirteen shapes of a permissions: value, planted in the fixture's own
# copy of image-build.yml so that the parse reads them where it reads
# the real thing. Flow style for the planted ones and block style left
# to the shipped file, because reading both the same way is what
# parsing buys over grepping.
#
# The fixture it built comes back in LAST_FIXTURE rather than on
# stdout, because stdout is where this suite reports and a case whose
# result was captured by a command substitution would be counted and
# never read.
check10_case() {
    # $1 case label, $2 substitution name or - for none, $3 assertion,
    # $4.. signatures
    local label="$1" edit="$2" kind="$3"
    shift 3
    local dir out
    dir="$(new_fixture "check10-${label}")"
    LAST_FIXTURE="${dir}"
    out="${WORK}/check10-${label}.out"
    if [ "${edit}" != '-' ]; then
        plant "${dir}" .github/workflows/image-build.yml "${edit}"
        fixture_commit "${dir}" "plant ${label} in image-build.yml"
        assert_in_range "${dir}" "${FIXTURE_ORIGIN}..HEAD" \
            '.github/workflows/image-build.yml'
    fi
    local rc
    rc="$(run_check 10 "${dir}" "${FIXTURE_ORIGIN}..HEAD" "${out}")"
    assert_ran "check 10 on ${label}" "${rc}" "${out}" || return 0
    if [ "${kind}" = refute ]; then
        refute_signature "check 10 stays silent on ${label}" "${out}" "$@" || true
    else
        expect_signature "check 10 on ${label}" "${out}" "$@" || true
    fi
    return 0
}

# The shipped tree: one job granted issues, on a hosted runner, running
# no build code. Nothing forbidden and nothing unscoped, which is the
# baseline every other case is a departure from.
LAST_FIXTURE=''
check10_case baseline - expect \
    'GRANTED: report-build-failures is granted issues and runs no build code'
check10_case baseline-quiet - refute 'FORBIDDEN' 'UNSCOPED'

# The blanket words, at the top level and on the job, including one the
# parse has never heard of: read-all grants issues: read, and so does
# whatever GitHub adds next, so the shape rather than a list of words
# is what has to be reach.
check10_case top-read-all wf-top-read-all expect \
    'FORBIDDEN: build is granted (all): read-all on a self-hosted runner'
check10_case top-write-all wf-top-write-all expect \
    'FORBIDDEN: build is granted (all): write-all on a self-hosted runner'
check10_case build-read-all wf-build-read-all expect \
    'FORBIDDEN: build is granted (all): read-all on a self-hosted runner'
C10READALL="${LAST_FIXTURE}"
check10_case build-unknown-word wf-build-unknown-word expect \
    'FORBIDDEN: build is granted (all): read-everything on a self-hosted runner'

# A value that is neither a mapping nor a word. A grant the parse
# cannot read must not clear the job it could not read it for.
check10_case build-unreadable-list wf-build-unreadable-list expect \
    'FORBIDDEN: build is granted (unreadable)'
C10UNREADABLE="${LAST_FIXTURE}"
check10_case build-unreadable-scalar wf-build-unreadable-scalar expect \
    'FORBIDDEN: build is granted (unreadable)'

# The shapes that already worked, kept so a fix cannot regress them --
# including the flow mapping that defeated the grep this check
# replaced.
check10_case build-issues-read wf-build-issues-read expect \
    'FORBIDDEN: build is granted issues on a self-hosted runner'
check10_case build-issues-write wf-build-issues-write expect \
    'FORBIDDEN: build is granted issues on a self-hosted runner'
check10_case build-empty wf-build-empty expect \
    'build: runs-on self-hosted vm debian-13 m (SELF-HOSTED), its own: (empty)'
check10_case build-empty-quiet wf-build-empty refute 'FORBIDDEN' 'UNSCOPED'
check10_case top-absent wf-top-absent expect \
    'UNSCOPED: build has no explicit permissions'
check10_case hosted-read-all wf-hosted-read-all expect \
    'GRANTED: report-build-failures is granted (all): read-all'
check10_case hosted-read-all-quiet wf-hosted-read-all refute 'FORBIDDEN'
check10_case no-jobs wf-no-jobs expect \
    'FORBIDDEN: .github/workflows/image-build.yml has no readable jobs'

# The mutant: reach keyed on a list of words again, which is what
# exited zero over a build job it had just granted issues: read. Run
# against both halves of the shape it missed.
mutate "$(check_text 10)" "${WORK}/c10-words.sh" c10-word-list
rc="$(run_check 10 "${C10READALL}" "${FIXTURE_ORIGIN}..HEAD" \
    "${WORK}/c10-words-all.out" "${WORK}/c10-words.sh")"
expect_killed c10-word-list "${rc}" "${WORK}/c10-words-all.out" \
    'FORBIDDEN: build is granted (all): read-all on a self-hosted runner' || true
rc="$(run_check 10 "${C10UNREADABLE}" "${FIXTURE_ORIGIN}..HEAD" \
    "${WORK}/c10-words-unreadable.out" "${WORK}/c10-words.sh")"
expect_killed c10-word-list "${rc}" "${WORK}/c10-words-unreadable.out" \
    'FORBIDDEN: build is granted (unreadable)' || true

# The diff grep that reads the rest of the directory, which the parse
# deliberately does not. A scope added to an existing permissions:
# block is the shape a list of seven scope names missed, and the
# near-miss beside it is what the anchored level keeps out.
CASE10D="$(new_fixture check10-new-scopes)"
plant "${CASE10D}" .github/workflows/ci.yml ci-new-scopes
fixture_commit "${CASE10D}" 'grant CI two more scopes'
assert_in_range "${CASE10D}" "${FIXTURE_ORIGIN}..HEAD" '.github/workflows/ci.yml'
rc="$(run_check 10 "${CASE10D}" "${FIXTURE_ORIGIN}..HEAD" "${WORK}/c10-scopes.out")"
if assert_ran 'check 10 on an added scope' "${rc}" "${WORK}/c10-scopes.out"; then
    expect_signature "check 10 reports a scope added to an existing block" \
        "${WORK}/c10-scopes.out" '+  security-events: write' || true
    refute_signature "check 10's grep leaves a near-miss level alone" \
        "${WORK}/c10-scopes.out" '+  pages: writeish' || true
fi
mutate "$(check_text 10)" "${WORK}/c10-loose.sh" c10-diff-unanchored
rc="$(run_check 10 "${CASE10D}" "${FIXTURE_ORIGIN}..HEAD" "${WORK}/c10-loose.out" \
    "${WORK}/c10-loose.sh")"
expect_killed_by c10-diff-unanchored "${rc}" "${WORK}/c10-loose.out" \
    '+  pages: writeish' || true

# The element hooks must be committed executable. diskimage-builder runs
# the files in an element's *.d directories and skips, without a word,
# any that lack the execute bit: the build exits zero and the image is
# published without that configuration. The mode that matters is the one
# in the index, because that is what a clone gets, so it is read with
# git ls-files -s and not from the working tree, which can be executable
# when the commit is not. A tree with no hooks in it is reported as a
# failure and not as a clean one, for the same reason every case above
# asserts its input: nothing read is not nothing wrong.
hook_modes() {
    # $1 fixture directory, $2 output file
    local dir="$1" out="$2" mode path n=0
    : > "${out}"
    while read -r mode _ _ path; do
        n=$(( n + 1 ))
        [ "${mode}" = '100755' ] || printf 'NOT EXECUTABLE: %s (%s)\n' "${path}" "${mode}" >> "${out}"
    done < <(fixture_git "${dir}" ls-files -s -- 'elements/*/*.d/*')
    printf 'hooks read: %s\n' "${n}" >> "${out}"
    [ "${n}" -gt 0 ] || printf 'NOT EXECUTABLE: no hooks found under elements/*/*.d/\n' >> "${out}"
}

CASE64="$(new_fixture hooks-executable)"
hook_modes "${CASE64}" "${WORK}/hooks-clean.out"
expect_signature 'element hooks: the tree reads at least one hook' \
    "${WORK}/hooks-clean.out" 'hooks read: ' || true
refute_signature 'element hooks: every committed hook is executable' \
    "${WORK}/hooks-clean.out" 'NOT EXECUTABLE' || true

# The planted defect, in the shape the issue describes: a hook added
# without the bit. chmod before the commit, so the index records 100644.
# mapfile and not `| head -n 1`: under pipefail a producer killed by
# SIGPIPE when head exits makes the substitution 141, and errexit then
# ends the run with no message at all -- a silent exit from a suite
# whose point is that silence cannot pass for a result.
mapfile -t hooks < <(fixture_git "${CASE64}" ls-files -- 'elements/*/*.d/*')
HOOK="${hooks[0]:-}"
[ -n "${HOOK}" ] || die "the fixture holds no element hook to plant a mode on."
chmod -x "${CASE64}/${HOOK}"
fixture_commit "${CASE64}" 'commit a hook without the execute bit'
hook_modes "${CASE64}" "${WORK}/hooks-plain.out"
expect_signature 'element hooks: a hook committed 100644 is reported' \
    "${WORK}/hooks-plain.out" "NOT EXECUTABLE: ${HOOK} (100644)" || true

# The same defect with the working tree left executable, which is what a
# check reading the file system would call clean. Only the index is
# wrong here, and only an index read can see it.
# The commit here cannot go through fixture_commit, whose `git add -A`
# would read the executable working-tree copy back over the index
# change this case is about -- so it calls the guard itself rather
# than being the one commit in the suite that is unguarded.
CASE64B="$(new_fixture hooks-index-only)"
fixture_git "${CASE64B}" update-index --chmod=-x -- "${HOOK}"
fixture_guard "${CASE64B}"
fixture_git "${CASE64B}" commit --quiet --no-verify -m 'commit a hook without the execute bit'
[ -x "${CASE64B}/${HOOK}" ] || die "the working tree copy of ${HOOK} is not executable."
hook_modes "${CASE64B}" "${WORK}/hooks-index.out"
expect_signature 'element hooks: a hook wrong only in the index is reported' \
    "${WORK}/hooks-index.out" "NOT EXECUTABLE: ${HOOK} (100644)" || true

echo
echo "${passed} passed, ${failed} failed."
[ "${failed}" -eq 0 ]
