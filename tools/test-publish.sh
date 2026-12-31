#!/bin/bash

# Exercise build.sh's publishing and retention.
#
# Publishing has to work when the site is on another host, where the
# only tool is rsync, so both halves are written as rsync and nothing
# else. That is what lets this drive them against a temporary
# directory standing in for the site: the code is the same whether the
# target is a local path or user@host:path.
#
# Three failures are worth testing for: a stale temp.qcow2 transcoded
# and published under a later image's label, a latest.qcow2 that
# points at an image still in transit, and a retention sweep that
# deletes published images because it misread what was there. The
# first and the last are the ones nobody can undo, so most of the
# cases are about them.
#
# The publish target handling and the publishing functions are
# extracted from build.sh at run time rather than copied here, so this
# tests what actually runs. rsync is wrapped in a shim that records
# each call and what the label's directory held after it.
#
# Runs anywhere, needs no build host and no root:
#
#   tools/test-publish.sh

set -o errexit
set -o nounset
set -o pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD="${HERE}/build.sh"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT

passed=0
failed=0

# --- the code under test --------------------------------------------

# Each function runs from its "function name () {" line to the first
# closing brace in column zero, which is its own: everything nested
# inside it is indented.
extract_function() {
    sed -n "/^function $1 () {\$/,/^}\$/p" "${BUILD}"
}

CODE="${WORK}/code.sh"
{
    # Set as the argument parser would have, for the check that
    # refuses a publishing run with no target. tools/test-build-arguments.sh
    # covers that refusal; here the target is always set.
    echo 'do_not_push=0'
    sed -n '/^publish_target=/,/^# end of the publish target check$/p' "${BUILD}"
    # The lists publish_image writes its record into, taken from
    # build.sh rather than declared here so that renaming them there
    # leaves the record empty, which the cases below read as a
    # failure, instead of leaving the record unwatched.
    grep -E '^(published|unannounced)_images=' "${BUILD}"
    extract_function publish_image
    extract_function prune_published
    extract_function prune_published_in
} > "${CODE}"

if ! grep -q '^publish_target=' "${CODE}" \
        || ! grep -q '^published_images=' "${CODE}" \
        || ! grep -q '^unannounced_images=' "${CODE}" \
        || ! grep -q '^function publish_image () {$' "${CODE}" \
        || ! grep -q '^function prune_published () {$' "${CODE}" \
        || ! grep -q 'rsync --list-only' "${CODE}" \
        || ! grep -q -- '--delete' "${CODE}"; then
    echo "FAIL: could not extract the publishing code from ${BUILD}."
    echo "If it was renamed or reindented, fix the extraction above rather"
    echo "than deleting this test."
    exit 1
fi

# --- an rsync that says what it did ---------------------------------

REAL_RSYNC="$(command -v rsync)"
mkdir -p "${WORK}/bin"
cat > "${WORK}/bin/rsync" << 'EOF'
#!/bin/bash
# One CALL line per invocation, with its arguments, then an AFTER line
# listing what the watched directory held once it finished.
#
# RSYNC_SHIM_FAIL_CALL=n makes the nth call fail without doing
# anything, the way a dropped connection would. RSYNC_SHIM_EMPTY_LISTING
# makes --list-only succeed and print nothing. RSYNC_SHIM_LIST_LINKS
# adds -l to --list-only, which makes rsync show a symlink with its
# target, as "latest.qcow2 -> image.qcow2". What a --list-only
# printed is copied to the log as LISTED lines.
count=$(( $(grep -c '^CALL' "${RSYNC_SHIM_LOG}" 2>/dev/null || true) + 1 ))
{
    printf 'CALL'
    printf ' %q' "$@"
    echo
} >> "${RSYNC_SHIM_LOG}"
if [ "${RSYNC_SHIM_FAIL_CALL:-0}" = "${count}" ]; then
    echo "rsync shim: failing call ${count}" >&2
    exit 12
fi
rc=0
case " $* " in
    *' --list-only '*)
        if [ -n "${RSYNC_SHIM_EMPTY_LISTING:-}" ]; then
            exit 0
        fi
        if [ -n "${RSYNC_SHIM_LIST_LINKS:-}" ]; then
            set -- -l "$@"
        fi
        "${REAL_RSYNC}" "$@" > "${RSYNC_SHIM_LOG}.out" || rc=$?
        cat "${RSYNC_SHIM_LOG}.out"
        sed 's/^/LISTED /' "${RSYNC_SHIM_LOG}.out" >> "${RSYNC_SHIM_LOG}"
        exit "${rc}"
        ;;
esac
"${REAL_RSYNC}" "$@" || rc=$?
echo "AFTER $(ls -A "${RSYNC_SHIM_WATCH}" 2>/dev/null | tr '\n' ' ')" >> "${RSYNC_SHIM_LOG}"
exit "${rc}"
EOF
chmod +x "${WORK}/bin/rsync"

SITE="${WORK}/site"
LABEL_DIR="${SITE}/debian:13"
OUTPUT_DIR="${WORK}/output/debian:13"
SHIM_LOG="${WORK}/rsync.log"

reset() {
    rm -rf "${SITE}" "${WORK}/output" "${WORK}/tmp" "${SHIM_LOG}" "${SHIM_LOG}.out"
    mkdir -p "${SITE}" "${OUTPUT_DIR}" "${WORK}/tmp"
}

# Call one of the functions the way build_one does: from the condition
# of an "if", which turns errexit off inside it, under a shell started
# with -e as build.sh's shebang is. The target is given without its
# trailing slash, so the normalisation is exercised every time.
run() {
    # $1 function, $2 output filename
    #
    # The call runs in a child shell, so what it recorded in
    # published_images and unannounced_images is written out before
    # that shell exits; recorded() reads it back.
    local rc=0
    rm -f "${WORK}/record"
    SF_IMAGES_PUBLISH_TARGET="${SITE}" PATH="${WORK}/bin:${PATH}" \
        TMPDIR="${WORK}/tmp" REAL_RSYNC="${REAL_RSYNC}" \
        RSYNC_SHIM_LOG="${SHIM_LOG}" RSYNC_SHIM_WATCH="${LABEL_DIR}" \
        bash -ec 'source "$1"; rc=0; "$2" "$3" || rc=1
                  printf "published:%s\nunannounced:%s\n" \
                      "${published_images}" "${unannounced_images}" > "$4"
                  exit "${rc}"' \
        _ "${CODE}" "$1" "$2" "${WORK}/record" > "${WORK}/out" 2>&1 || rc=$?
    echo "${rc}"
}

# What the last run() recorded in one of the two lists, trimmed.
recorded() {
    # $1 published or unannounced
    # A record that was never written reads as a sentinel, so an
    # assertion that a list is empty cannot pass on a child shell that
    # died before writing it.
    [ -f "${WORK}/record" ] || { echo 'NO RECORD'; return; }
    sed -n "s/^$1://p" "${WORK}/record" | sed 's/^ *//;s/ *$//'
}

result() {
    # $1 name, $2 problem, or empty for a pass
    if [ -z "$2" ]; then
        echo "PASS: $1"
        passed=$((passed + 1))
    else
        echo "FAIL: $1: $2"
        sed 's/^/    /' "${WORK}/out"
        if [ -e "${SHIM_LOG}" ]; then
            echo "    rsync calls:"
            sed 's/^/      /' "${SHIM_LOG}"
        fi
        failed=$((failed + 1))
    fi
}

# What the label's directory at the site holds, names only, sorted.
listing() {
    find "${LABEL_DIR}" -mindepth 1 -maxdepth 1 -printf '%f\n' | LC_ALL=C sort | tr '\n' ' '
}

# --- publishing -----------------------------------------------------

IMAGE="debian-13-sfagent-20261025.qcow2"

make_build() {
    echo "image 20261025" > "${OUTPUT_DIR}/${IMAGE}"
    echo "log 20261025" > "${OUTPUT_DIR}/${IMAGE}.log"
    ln -s "${IMAGE}" "${OUTPUT_DIR}/latest.qcow2"
    # Neither of these was built by this call, so neither is published:
    # an earlier image of the same label, and another label entirely.
    echo "stale" > "${OUTPUT_DIR}/debian-13-sfagent-20261020.qcow2"
    mkdir -p "${WORK}/output/rocky:9"
    echo "other" > "${WORK}/output/rocky:9/rocky-9-sfagent-20261025.qcow2"
}

# One publish lands the image, its log and the symlink, and nothing
# else.
reset
make_build
rc=$(run publish_image "${OUTPUT_DIR}/${IMAGE}")
problem=""
want="${IMAGE} ${IMAGE}.log latest.qcow2 "
if [ "${rc}" != 0 ]; then
    problem="exit ${rc}, wanted 0"
elif [ ! -d "${LABEL_DIR}" ]; then
    problem="nothing arrived at ${LABEL_DIR}"
elif [ "$(listing)" != "${want}" ]; then
    problem="the site holds '$(listing)', wanted '${want}'"
elif [ "$(readlink "${LABEL_DIR}/latest.qcow2")" != "${IMAGE}" ]; then
    problem="latest.qcow2 is not a symlink to ${IMAGE}"
elif [ "$(cat "${LABEL_DIR}/latest.qcow2")" != "image 20261025" ]; then
    problem="latest.qcow2 does not lead to the image"
elif [ -e "${SITE}/rocky:9" ]; then
    problem="another label's output was published"
elif [ "$(recorded published)" != "debian:13" ]; then
    problem="published as '$(recorded published)', wanted 'debian:13'"
elif [ -n "$(recorded unannounced)" ]; then
    problem="recorded as unannounced: '$(recorded unannounced)'"
fi
result "one publish lands the image, its log and latest.qcow2" "${problem}"

# The symlink arrives in a later rsync than the image. Judged by what
# the site held after each call, not by how the arguments are spelt,
# so it is the ordering itself that is tested.
problem=""
first_after="$(grep -m1 '^AFTER' "${SHIM_LOG}" || true)"
calls="$(grep -c '^CALL' "${SHIM_LOG}" || true)"
case "${first_after}" in
    *latest.qcow2*)
        problem="latest.qcow2 arrived in the same rsync as the image"
        ;;
    *"${IMAGE} "*)
        if [ "${calls}" -lt 2 ]; then
            problem="only ${calls} rsync call"
        fi
        ;;
    *)
        problem="the first rsync did not send the image: '${first_after}'"
        ;;
esac
result "latest.qcow2 is sent after the image, in its own rsync" "${problem}"

# An image that did not arrive is never made latest. The first rsync
# fails; the symlink must not be sent and the publish must fail.
reset
make_build
rc=$(RSYNC_SHIM_FAIL_CALL=1 run publish_image "${OUTPUT_DIR}/${IMAGE}")
problem=""
if [ "${rc}" = 0 ]; then
    problem="the publish reported success"
elif [ -e "${LABEL_DIR}/latest.qcow2" ] || [ -L "${LABEL_DIR}/latest.qcow2" ]; then
    problem="latest.qcow2 was sent although the image was not"
elif [ "$(grep -c '^CALL' "${SHIM_LOG}")" != 1 ]; then
    problem="rsync was called again after the image failed"
elif [ -n "$(recorded published)$(recorded unannounced)" ]; then
    problem="an image that never arrived was recorded as published"
fi
result "a failed image rsync sends no latest.qcow2" "${problem}"

# The image arrives but its latest.qcow2 does not. The publish fails
# and says which half, and the site's latest.qcow2 still leads to the
# image it led to before, not to one this run could not confirm.
OLD_IMAGE="debian-13-sfagent-20261024.qcow2"
reset
make_build
mkdir -p "${LABEL_DIR}"
echo "image 20261024" > "${LABEL_DIR}/${OLD_IMAGE}"
ln -s "${OLD_IMAGE}" "${LABEL_DIR}/latest.qcow2"
rc=$(RSYNC_SHIM_FAIL_CALL=2 run publish_image "${OUTPUT_DIR}/${IMAGE}")
problem=""
if [ "${rc}" = 0 ]; then
    problem="the publish reported success"
elif ! grep -q 'BUILD FAILED.*latest\.qcow2' "${WORK}/out"; then
    problem="no BUILD FAILED line naming latest.qcow2"
elif [ "$(grep -c '^CALL' "${SHIM_LOG}")" != 2 ]; then
    problem="wanted two rsync calls, got $(grep -c '^CALL' "${SHIM_LOG}")"
elif [ "$(cat "${LABEL_DIR}/${IMAGE}" 2>/dev/null)" != "image 20261025" ]; then
    problem="the image did not arrive, so this tests nothing"
elif [ "$(readlink "${LABEL_DIR}/latest.qcow2")" != "${OLD_IMAGE}" ]; then
    problem="latest.qcow2 no longer leads to ${OLD_IMAGE}"
fi
result "a failed latest.qcow2 rsync fails the publish and keeps the old latest" "${problem}"

# The image is on the site under its dated name and nothing points at
# it. That is not the same state as a build that published nothing,
# and the run summary is the only durable record of which one
# happened, so publish_image has to say so rather than only fail.
problem=""
if [ "$(recorded unannounced)" != "debian:13" ]; then
    problem="unannounced as '$(recorded unannounced)', wanted 'debian:13'"
elif [ -n "$(recorded published)" ]; then
    problem="recorded as published: '$(recorded published)'"
fi
result "an image published without its latest.qcow2 is recorded as unannounced" "${problem}"

# --- the publish target ---------------------------------------------

# The normalisation alone, sourced with each form of target.
TARGET_CODE="${WORK}/target.sh"
{
    echo 'do_not_push=0'
    sed -n '/^publish_target=/,/^# end of the publish target check$/p' "${BUILD}"
} > "${TARGET_CODE}"

target_case() {
    # $1 the target given; $2 what it should become
    local got
    # shellcheck disable=SC2016
    got=$(SF_IMAGES_PUBLISH_TARGET="$1" \
        bash -ec 'source "$1"; printf "%s" "${publish_target}"' _ "${TARGET_CODE}" 2> "${WORK}/out")
    rm -f "${SHIM_LOG}"
    if [ "${got}" = "$2" ]; then
        result "publish target '$1' becomes '$2'" ""
    else
        result "publish target '$1' becomes '$2'" "got '${got}'"
    fi
}

target_case /x/y /x/y/
target_case /x/y/ /x/y/
target_case host: host:
target_case u@host:/p u@host:/p/

# --- the build's environment ----------------------------------------

# disk-image-create runs without any of the secrets the workflow
# preserves into build.sh. What its hooks print goes into the
# per-image log, which is published, so a value that reached them
# could end up public -- and nothing stops that happening by
# accident: diskimage-builder merges its own stderr into stdout, and
# the build line pipes stdout into tee. The build line is extracted
# from build_one with the PIPESTATUS read after it, and run with a
# disk-image-create that prints its environment and exits 7, which has
# to come back as the build's status through env and tee. It runs
# under env -i, so the log holds nothing from the caller.
DIB_CODE="${WORK}/dib.sh"
{
    # shellcheck disable=SC2016
    echo 'output="$1"; status_file="$2"; build_args=""; set -- unused trixie unused elements'
    sed -n '/^[^#]*DIB_RELEASE=/,/^ *dib_status=/p' "${BUILD}" \
        | sed "s|/usr/local/bin/disk-image-create|${WORK}/bin/disk-image-create|"
    # shellcheck disable=SC2016
    echo 'echo "${dib_status}" > "${status_file}"'
} > "${DIB_CODE}"
printf '#!/bin/bash\nenv\nexit 7\n' > "${WORK}/bin/disk-image-create"
chmod +x "${WORK}/bin/disk-image-create"

reset
problem=""
status=""
if ! grep -q "${WORK}/bin/disk-image-create" "${DIB_CODE}" || ! grep -q '^ *dib_status=' "${DIB_CODE}"; then
    problem="could not extract the disk-image-create line from ${BUILD}"
else
    (cd "${WORK}/tmp" && env -i PATH="${PATH}" \
        SF_IMAGES_PUBLISH_TARGET=secret-target RSYNC_RSH=secret-rsh \
        SF_IMAGES_LOKI_URL=secret-loki-url SF_IMAGES_LOKI_TENANT=secret-loki-tenant \
        bash "${DIB_CODE}" "${WORK}/dib" "${WORK}/dib.status" > /dev/null 2> "${WORK}/out") || true
    status="$(cat "${WORK}/dib.status" 2>/dev/null || true)"
    leaked="$( { grep -oE 'secret-[a-z-]+' "${WORK}/dib.log" || true; } | LC_ALL=C sort -u | tr '\n' ' ')"
    if ! grep -q '^DIB_RELEASE=trixie$' "${WORK}/dib.log"; then
        problem="the build's environment did not reach its log, so this tests nothing"
    elif [ -n "${leaked}" ]; then
        problem="a preserved secret reached disk-image-create and its log: ${leaked}"
    elif [ "${status}" != 7 ]; then
        problem="the build's status came back as '${status}', wanted 7"
    fi
fi
result "disk-image-create runs without the preserved secrets" "${problem}"

# Which secrets those are is decided by the workflow, not by this
# file: sudo --preserve-env names them and build.sh's env -u has to
# strip every one. Both lists were hand-maintained, and they drifted
# -- the Loki pair was preserved into the script and never stripped
# from the build -- so the coupling is asserted rather than
# remembered. A variable the build genuinely needs would have to be
# read here as an exception, which is the review this assertion exists
# to force.
WORKFLOW="${HERE}/.github/workflows/image-build.yml"
problem=""
preserved="$(sed -n 's/.*--preserve-env=\([A-Za-z0-9_,]*\).*/\1/p' "${WORKFLOW}" \
    | tr ',' '\n' | LC_ALL=C sort -u)"
stripped="$( { grep -oE -- '-u [A-Za-z0-9_]+' "${DIB_CODE}" || true; } | cut -d' ' -f2 | LC_ALL=C sort -u)"
if [ -z "${preserved}" ]; then
    problem="no --preserve-env list in ${WORKFLOW}, so this tests nothing"
elif [ -z "${stripped}" ]; then
    problem="no env -u list in the build line, so this tests nothing"
else
    missing="$(LC_ALL=C comm -23 <(echo "${preserved}") <(echo "${stripped}") | tr '\n' ' ')"
    if [ -n "${missing}" ]; then
        problem="preserved by the workflow and not stripped by env -u: ${missing}"
    fi
fi
result "env -u strips everything the workflow preserves" "${problem}"

# --- the stale temp.qcow2 guard -------------------------------------

# build_one removes temp.qcow2 before disk-image-create writes it, and
# checks that the removal worked. The cleanup after the transcode is
# skipped by every failure between the two and by a run killed part
# way, so without the removal a build that exits zero and prints its
# success marker without writing its output transcodes and publishes
# the previous image under this one's label. That is the one thing
# this file can do that nobody could undo, and until these cases
# nothing but a comment defended it: the removal could be moved below
# the build or deleted outright with shellcheck, bash -n and every
# suite here still green.
#
# The order is read out of the shipped function rather than inferred
# from behaviour, since a removal that happens after the build removes
# the file just as well and only the positions say which image
# disk-image-create would have found. Then the stretch from the
# removal to the build is run twice for real: once over a planted
# stale temp.qcow2, with a disk-image-create that records whether the
# file was still there when it was called, and once with a removal
# that cannot succeed, which is the claim that the removal is checked
# rather than merely attempted.
BUILD_ONE="${WORK}/build_one.sh"
extract_function build_one > "${BUILD_ONE}"

# || true because a guard this cannot find is the finding, and under
# pipefail a grep that matches nothing would otherwise end the suite
# here with nothing said.
rm_line="$(grep -n '^ *if ! rm -f temp\.qcow2; then$' "${BUILD_ONE}" | head -1 | cut -d: -f1 || true)"
dib_line="$(grep -n '/usr/local/bin/disk-image-create' "${BUILD_ONE}" | head -1 | cut -d: -f1 || true)"
{
    echo "the temp.qcow2 lines of build_one, numbered within the function:"
    grep -n 'temp\.qcow2\|disk-image-create' "${BUILD_ONE}" || true
} > "${WORK}/out"
problem=""
if [ -z "${rm_line}" ]; then
    problem="build_one no longer removes temp.qcow2 under a guard this can find"
elif [ -z "${dib_line}" ]; then
    problem="could not find the disk-image-create call in build_one"
elif [ "${rm_line}" -ge "${dib_line}" ]; then
    problem="the removal is at line ${rm_line} of build_one and the build at ${dib_line}"
fi
result "build_one removes temp.qcow2 before disk-image-create" "${problem}"

# The stretch from the removal to the build, with the function wrapper
# the removal's "return 1" needs and a stub for the Loki shipper its
# failure path calls. Extracted from the function above rather than
# from build.sh, so a removal that moved out of this stretch is the
# order case's finding and not a sed that ran away to the end of the
# file.
GUARD_CODE="${WORK}/guard.sh"
{
    echo 'push_log_to_loki() { :; }'
    echo 'guarded_build() {'
    # An empty body is a syntax error that hides the order case's finding.
    echo ':'
    if [ -n "${rm_line}" ] && [ -n "${dib_line}" ] && [ "${rm_line}" -lt "${dib_line}" ]; then
        sed -n "${rm_line},${dib_line}p" "${BUILD_ONE}" \
            | sed "s|/usr/local/bin/disk-image-create|${WORK}/bin/dib-guard|"
    fi
    echo '}'
    printf 'output=%q; label=debian:13; build_args=""\n' "${WORK}/guard-build"
    echo 'guarded_build unused trixie unused elements'
} > "${GUARD_CODE}"

cat > "${WORK}/bin/dib-guard" << 'EOF'
#!/bin/bash
# Whether a stale temp.qcow2 was still in the build directory when
# disk-image-create started, which is the whole question: with the
# file gone, a build that writes nothing fails the transcode rather
# than publishing what the file holds.
if [ -e temp.qcow2 ]; then
    echo stale > "${DIB_GUARD_SAW}"
else
    echo gone > "${DIB_GUARD_SAW}"
fi
echo "Build completed successfully"
EOF
chmod +x "${WORK}/bin/dib-guard"

run_guard() {
    local rc=0
    rm -f "${WORK}/dib-saw"
    ( cd "${WORK}/tmp" && DIB_GUARD_SAW="${WORK}/dib-saw" \
        bash -e "${GUARD_CODE}" ) > "${WORK}/out" 2>&1 || rc=$?
    echo "${rc}"
}

# A temp.qcow2 an earlier image left behind, which is what a failure
# between the build and the transcode, or a run killed part way,
# leaves on the build host.
reset
echo "the image built before this one" > "${WORK}/tmp/temp.qcow2"
rc=$(run_guard)
problem=""
if [ ! -e "${WORK}/dib-saw" ]; then
    problem="disk-image-create was never called, so this tests nothing"
elif [ "$(cat "${WORK}/dib-saw")" != gone ]; then
    problem="disk-image-create found the stale temp.qcow2 still there"
elif [ "${rc}" != 0 ]; then
    problem="exit ${rc}, wanted 0"
fi
result "a stale temp.qcow2 is gone before disk-image-create runs" "${problem}"

# And a removal that cannot succeed, which is the half a bare rm would
# miss: a directory of that name is refused, and the build must stop
# there rather than run on with the path still occupied.
reset
mkdir "${WORK}/tmp/temp.qcow2"
rc=$(run_guard)
problem=""
if [ "${rc}" = 0 ]; then
    problem="the build reported success although the removal failed"
elif ! grep -q 'BUILD FAILED: could not remove a stale temp.qcow2' "${WORK}/out"; then
    problem="no BUILD FAILED line naming the removal"
elif [ -e "${WORK}/dib-saw" ]; then
    problem="disk-image-create ran although the removal failed"
fi
result "a removal that fails stops the build before disk-image-create" "${problem}"

# --- retention ------------------------------------------------------

# A site holding one dated image a day, each with its log, the newest
# as latest.qcow2, and a file that is not an image at all. Each image
# holds its own name, so a keeper overwritten by a staging placeholder
# shows up as an empty file.
make_site() {
    # $@ the dates to publish, oldest first; the last is latest
    local d
    mkdir -p "${LABEL_DIR}"
    for d in "$@"; do
        echo "image ${d}" > "${LABEL_DIR}/debian-13-sfagent-${d}.qcow2"
        echo "log ${d}" > "${LABEL_DIR}/debian-13-sfagent-${d}.qcow2.log"
    done
    ln -s "debian-13-sfagent-${d}.qcow2" "${LABEL_DIR}/latest.qcow2"
    echo "not an image" > "${LABEL_DIR}/README"
}

names() {
    # $@ dates; prints the image and log names for each, sorted as ls does
    local d
    for d in "$@"; do
        printf 'debian-13-sfagent-%s.qcow2 debian-13-sfagent-%s.qcow2.log ' "${d}" "${d}"
    done
}

NINE=(20261017 20261018 20261019 20261020 20261021 20261022 20261023 20261024 20261025)

# Nine images: the oldest two go with their logs, and the newest
# seven, their logs, latest.qcow2 and the README stay untouched. One
# keeper has no log, and retention must not make it one.
reset
make_site "${NINE[@]}"
rm "${LABEL_DIR}/debian-13-sfagent-20261021.qcow2.log"
rc=$(run prune_published "${OUTPUT_DIR}/${IMAGE}")
problem=""
want="README $(names "${NINE[@]:2}")latest.qcow2 "
want="${want/debian-13-sfagent-20261021.qcow2.log /}"
if [ "${rc}" != 0 ]; then
    problem="exit ${rc}, wanted 0"
elif [ "$(listing)" != "${want}" ]; then
    problem="the site holds '$(listing)', wanted '${want}'"
elif [ "$(readlink "${LABEL_DIR}/latest.qcow2")" != "${IMAGE}" ]; then
    problem="latest.qcow2 is no longer a symlink to ${IMAGE}"
else
    for d in "${NINE[@]:2}"; do
        if [ "$(cat "${LABEL_DIR}/debian-13-sfagent-${d}.qcow2")" != "image ${d}" ]; then
            problem="the kept image for ${d} was overwritten"
            break
        fi
    done
fi
if [ -z "${problem}" ] && [ -n "$(ls -A "${WORK}/tmp")" ]; then
    problem="the staging directory was left behind"
fi
result "nine images keep the newest seven, their logs and latest.qcow2" "${problem}"

# The same, with the listing showing latest.qcow2 as a symlink with
# its target, as rsync does under -l or -a. The sweep still finds
# latest.qcow2 and prunes as before.
reset
make_site "${NINE[@]}"
rc=$(RSYNC_SHIM_LIST_LINKS=1 run prune_published "${OUTPUT_DIR}/${IMAGE}")
problem=""
want="README $(names "${NINE[@]:2}")latest.qcow2 "
if ! grep -q '^LISTED l.* latest\.qcow2 -> ' "${SHIM_LOG}"; then
    problem="the listing did not show latest.qcow2 with its target, so this tests nothing"
elif [ "${rc}" != 0 ]; then
    problem="exit ${rc}, wanted 0"
elif [ "$(listing)" != "${want}" ]; then
    problem="the site holds '$(listing)', wanted '${want}'"
elif [ "$(readlink "${LABEL_DIR}/latest.qcow2")" != "${IMAGE}" ]; then
    problem="latest.qcow2 is no longer a symlink to ${IMAGE}"
fi
result "a listing showing latest.qcow2's target still prunes to seven" "${problem}"

# Three images: nothing to prune, and nothing pruned.
reset
make_site 20261023 20261024 20261025
rc=$(run prune_published "${OUTPUT_DIR}/${IMAGE}")
problem=""
want="README $(names 20261023 20261024 20261025)latest.qcow2 "
if [ "${rc}" != 0 ]; then
    problem="exit ${rc}, wanted 0"
elif [ "$(listing)" != "${want}" ]; then
    problem="the site holds '$(listing)', wanted '${want}'"
fi
result "three images delete nothing" "${problem}"

# The refusals. Each starts from nine images, where a working sweep
# would delete two, so a refusal that did not happen shows up as
# missing files.
refusal() {
    # $1 name, then the dates the site was made with
    local name="$1" problem="" want
    shift
    want="README $(names "$@")"
    if [ -L "${LABEL_DIR}/latest.qcow2" ]; then
        want="${want}latest.qcow2 "
    fi
    if [ "${rc}" = 0 ]; then
        problem="the sweep reported success"
    elif [ "$(listing)" != "${want}" ]; then
        problem="the site holds '$(listing)', wanted '${want}'"
    elif ! grep -q 'WARNING: not pruning debian:13' "${WORK}/out"; then
        problem="no warning was printed"
    fi
    result "${name}" "${problem}"
}

# A listing that yields nothing -- an rsync that changed its output, or
# a far end that answered with something else -- deletes nothing, and
# says so.
reset
make_site "${NINE[@]}"
rc=$(RSYNC_SHIM_EMPTY_LISTING=1 run prune_published "${OUTPUT_DIR}/${IMAGE}")
refusal "a listing that yields nothing deletes nothing and warns" "${NINE[@]}"

# Eight images that sort after today's, as a build host with its clock
# a year fast would leave behind. The newest seven by name do not
# include what this run just published.
SKEWED=(20261025 20271001 20271002 20271003 20271004 20271005 20271006 20271007 20271008)
reset
make_site "${SKEWED[@]}"
rm "${LABEL_DIR}/latest.qcow2"
ln -s "${IMAGE}" "${LABEL_DIR}/latest.qcow2"
rc=$(run prune_published "${OUTPUT_DIR}/${IMAGE}")
refusal "a keep set missing the image just published deletes nothing" "${SKEWED[@]}"

# No latest.qcow2 in the listing, although it was sent moments ago.
reset
make_site "${NINE[@]}"
rm "${LABEL_DIR}/latest.qcow2"
rc=$(run prune_published "${OUTPUT_DIR}/${IMAGE}")
refusal "a listing without latest.qcow2 deletes nothing" "${NINE[@]}"

# A listing that fails deletes nothing, and says so.
reset
make_site "${NINE[@]}"
rc=$(RSYNC_SHIM_FAIL_CALL=1 run prune_published "${OUTPUT_DIR}/${IMAGE}")
problem=""
want="README $(names "${NINE[@]}")latest.qcow2 "
if [ "${rc}" = 0 ]; then
    problem="the sweep reported success"
elif ! grep -q 'WARNING: could not list' "${WORK}/out"; then
    problem="no warning was printed"
elif [ "$(grep -c '^CALL' "${SHIM_LOG}")" != 1 ]; then
    problem="rsync was called again after the listing failed"
elif [ "$(listing)" != "${want}" ]; then
    problem="the site holds '$(listing)', wanted '${want}'"
fi
result "a failed listing deletes nothing and warns" "${problem}"

# The deleting rsync fails. The shim fails without acting, so the site
# is as it was, and the sweep has to say it failed.
reset
make_site "${NINE[@]}"
rc=$(RSYNC_SHIM_FAIL_CALL=2 run prune_published "${OUTPUT_DIR}/${IMAGE}")
problem=""
want="README $(names "${NINE[@]}")latest.qcow2 "
# Capture, then grep a herestring: under pipefail `grep -q` exits on its
# first match, which can leave the producer dead of SIGPIPE and the
# pipeline reporting 141, a false result. The first grep tolerates only
# "no match" (exit 1, fewer than two CALL lines), which the check below
# reports properly; an unreadable log (exit 2) still aborts the suite.
second_call="$({ grep '^CALL' "${SHIM_LOG}" || [ $? = 1 ]; } | sed -n 2p)"
if ! grep -q -- '--delete' <<<"${second_call}"; then
    problem="the second rsync was not the --delete, so this tests nothing"
elif [ "${rc}" = 0 ]; then
    problem="the sweep reported success"
elif ! grep -q 'WARNING: removing old images' "${WORK}/out"; then
    problem="no warning was printed"
elif [ "$(listing)" != "${want}" ]; then
    problem="the site holds '$(listing)', wanted '${want}'"
fi
result "a failed --delete rsync reports failure and warns" "${problem}"

echo
echo "${passed} passed, ${failed} failed"
[ "${failed}" -eq 0 ]
