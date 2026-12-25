#!/bin/bash

# Run every tools/test-*.sh, reporting each, and fail if any failed.
#
# Each suite is self-contained -- it builds its fixtures under a
# temporary directory and needs no network and no root -- so this is
# what ci.yml runs on a pull request and what to run locally before
# changing build.sh or an element. A glob rather than a list, so a new
# suite is run without anyone remembering to add it here.
#
# Beyond bash, git and python3, the suites between them need rsync,
# curl, ssh-keygen and PyYAML. test-push-audit.sh runs PUSH-AUDIT.md's
# own commands, which assume a GNU userland, so it also needs GNU awk
# and GNU grep; it asserts what it needs before running anything and
# says what to install.

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

failed=()
for suite in "${HERE}"/test-*.sh; do
    name="$(basename "${suite}")"
    echo "=== ${name}"
    if ! "${suite}"; then
        failed+=("${name}")
    fi
done

if [ "${#failed[@]}" -gt 0 ]; then
    echo "Failed: ${failed[*]}"
    exit 1
fi
echo "All suites passed."
