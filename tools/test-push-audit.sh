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
# keeps the captured logs out of .gitignore's *.log. Some are not read
# yet: they were recovered from the hand-run rounds that found the
# defects, they cost weeks to re-derive, and the cases that read them
# are being written in the order the checks are numbered.
#
#   check7-late-export.sh.in         check 7, the shape below
#   check7-multi-finding.sh.in       check 7, four findings in one
#                                    file, the only input that can
#                                    tell a walk in file order from
#                                    one in hash order
#   check7-mutations.txt             check 7, the literal mutations
#   check2-run-tests-*.log.in        check 2, a real run-tests.sh log
#                                    and two mutations of it whose own
#                                    output carries a line beginning
#                                    "=== ", which inflates the suite
#                                    count the floor is checked against
#   check9-planted-triggers.diff.in  check 9, a workflow trigger set
#                                    with every shape it must flag
#
# Runs anywhere, needs no network, no audit range and no root:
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

# Every commit this suite makes goes through here, and this refuses to
# commit anything that is not the fixture. The suite plants defects
# for a living, and a defect committed to the checkout by a wrong
# variable would be indistinguishable from the developer's own work.
fixture_commit() {
    # $1 fixture directory, $2 message
    local dir="$1" msg="$2" top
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
    fixture_git "${dir}" add -A
    fixture_git "${dir}" commit --quiet --no-verify -m "${msg}"
}

fixture_git "${FIXTURE_BASE}" init --quiet --initial-branch=fixture-base .
fixture_commit "${FIXTURE_BASE}" 'the tree under audit'
FIXTURE_ORIGIN="$(fixture_git "${FIXTURE_BASE}" rev-parse HEAD)"

# A private copy of the base for one case. Copied rather than reset,
# so a case can leave its fixture behind for the next one to read and
# nothing has to be restored.
new_fixture() {
    # $1 case name
    local dir="${WORK}/case-$1"
    cp -a "${FIXTURE_BASE}" "${dir}"
    printf '%s\n' "${dir}"
}

# A planted file is only planted if the range names it. An empty range
# is what every wave-1 check reads as clean, so a case that does not
# assert its own input is in range is the vacuous pass this suite
# exists to rule out.
assert_in_range() {
    # $1 fixture directory, $2 range, $3 path that must be in it
    local dir="$1" range="$2" path="$3"
    fixture_git "${dir}" diff --name-only "${range}" | grep -qxF -- "${path}" || \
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
    counts="$(CENSUS_PATH="${path}" awk '
        BEGIN { p = ENVIRON["CENSUS_PATH"] ": " }
        index($0, p) == 1 {
            s = substr($0, length(p) + 1)
            if (s ~ /^[0-9]+ top-level assignment\(s\) and [0-9]+ reference\(s\) read, plus [0-9]+ across [0-9]+ function scope\(s\)$/) {
                gsub(/[^0-9]+/, " ", s)
                print s
                exit
            }
        }
    ' "${out}")"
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

# --- mutating a check -----------------------------------------------

# A literal replacement, from the mutation list beside this suite.
# Literal and not a parameter substitution or a sed: both read their
# pattern as a pattern, so a mutation whose target text has moved
# applies to nothing, exits zero, and leaves a mutant identical to the
# original -- which the case then "kills" without having tested
# anything. This matches the text exactly once or fails the run.
MUTATIONS="${FIXTURES}/check7-mutations.txt"

mutate() {
    # $1 source text, $2 destination, $3 mutation name
    local src="$1" dst="$2" name="$3" record from to hits
    record="$(awk -F'|' -v want="$3" '$1 == want { print; exit }' "${MUTATIONS}")"
    [ -n "${record}" ] || die "no mutation named '${name}' in ${MUTATIONS}."
    from="$(printf '%s' "${record}" | cut -d'|' -f2)"
    to="$(printf '%s' "${record}" | cut -d'|' -f3)"
    [ -n "${from}" ] || die "mutation '${name}' has no text to find."

    hits="$(FROM="${from}" awk '
        BEGIN { from = ENVIRON["FROM"]; n = length(from) }
        { s = $0
          while ((i = index(s, from)) > 0) { hits++; s = substr(s, i + n) } }
        END { print hits + 0 }
    ' "${src}")"
    [ "${hits}" -eq 1 ] || \
        die "mutation '${name}' matched ${hits} times in check 7's text, expected 1." \
            "The command it mutates has moved or changed, so the mutant would" \
            "be identical to the original and its case would pass for nothing." \
            "Re-read the check and update ${MUTATIONS}."

    FROM="${from}" TO="${to}" awk '
        BEGIN { from = ENVIRON["FROM"]; to = ENVIRON["TO"]; n = length(from) }
        !done { i = index($0, from)
                if (i > 0) { $0 = substr($0, 1, i - 1) to substr($0, i + n); done = 1 } }
        { print }
    ' "${src}" > "${dst}"
    cmp -s "${src}" "${dst}" && \
        die "mutation '${name}' changed nothing."
    return 0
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
# What the check prints is the assertion, not what it exits with: a
# fenced block is a paste into an auditor's shell and its status is
# whatever its last line returned, which here is a cleanup. A status of
# 124 or more is different -- the run was killed or never started -- and
# that is a failure of this suite rather than a finding about the check.
if [ "${rc}" -ge 124 ]; then
    fail "check 7 timed out or could not be run (exit ${rc})"
    sed 's/^/          /' "${WORK}/check7.out"
else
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

echo
echo "${passed} passed, ${failed} failed."
[ "${failed}" -eq 0 ]
