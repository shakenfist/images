# The nightly build

Every published image is built on an ephemeral CI VM and copied to the
image server. This page is what you need to know when a change to this
repository does not seem to have taken effect, or when an image needs
rebuilding outside the nightly.

## How the nightly runs

The conductor, a service on maui, dispatches
`.github/workflows/image-build.yml` on `develop` at about 01:30
Canberra time, with its `publish` input on. The workflow runs one job
per image, four at a time, each on a fresh
`[self-hosted, vm, debian-13, m]` VM that runs `build.sh` for that
image alone and then publishes it. Per image jobs are independent: one
failing does not stop the rest.

The workflow has no `schedule:` and must not get one. GitHub's
scheduler ran hours late and skipped nights across the fleet, and a
schedule added as a backup would fire after the conductor's run and
rebuild the same night. It has no `push` or `pull_request` trigger
either, because the VM runners hold a key that reaches the whole CI
mesh and the build job runs as root.

**A busy fleet can stretch a nightly to hours.** The builds themselves
add up to about 108 minutes of work, but the first full run took 6h39m
from dispatch to the last job, because the jobs queue behind everything
else the fleet is doing. A nightly that is still running at breakfast
is not necessarily broken: look at the Actions run before assuming it
is stuck.

## Rebuilding one image, or a few, by hand

In the repository's Actions tab, choose "Image build", then Run
workflow:

* Branch: `develop`.
* `images`: the images to build, separated by spaces, such as
  `debian:13` or `debian:13 rocky:9`. Empty builds the default list.
* `publish`: on.

That builds on a CI VM and publishes exactly as the nightly does,
including pruning each label to its newest seven images. From any
branch other than `develop`, `publish` is ignored: the image is built,
checked and thrown away, and nothing is published.

A second dispatch on the same ref waits for the first rather than
cancelling it, so a hand run started during the nightly queues behind
it. Only one run can wait, though: a third dispatch on the same ref
while one runs and one waits replaces the waiting one, which is
cancelled. To rebuild several images, name them all in one dispatch
rather than dispatching each separately.

## Trying a change to build.sh

Dispatch the workflow from the branch with `publish` off and the
`images` that the change touches. The branch's own `build.sh` runs,
unchanged by any update, and the result is discarded. Merge only once
that run has built the image.

## Where the logs are

* The Actions run for the dispatch, one job per image.
* A log beside each published image, named
  `<image>/<name>-<datestamp>.qcow2.log`: `publish_image` rsyncs
  `${output}.log` under the image's own dated name, and the retention
  sweep keeps each surviving image's log with it. There is no
  `latest.qcow2.log`. `latest.qcow2` is a symlink to the dated image
  and nothing publishes a symlink beside it, so that name is no file
  on the site; whatever the server answers with, a `grep` of it prints
  nothing, which reads the same as a build that ran without your
  change. Ask the dated log instead -- the element list is printed at
  its top:

  ```
  curl -s "https://images.shakenfist.com/debian:13/debian-13-sfagent-$(date +%Y%m%d).qcow2.log" \
      | grep -m1 'Building elements:'
  ```

  The datestamp is the build host's local date when the run started,
  so the morning after a run that crossed midnight wants yesterday's,
  and the `-sfagent` in the middle is part of the output name
  `build.sh`'s dispatch table gives that image rather than something
  derivable from the label. The name as published is in the Actions
  job log, where `publish_image`'s rsync lists both files. The Loki
  query below answers the same question without needing the name at
  all.

* Loki, in the `sfyow` tenant. Each image's log is
  `{job="image-build"}`, with an `image` label. Each job also ships a
  summary of what it was asked to build and what became of it, as
  `{job="image-build-summary"}`, which carries a `result` label that is
  `failure` when the image failed or was not attempted:

  ```
  {job="image-build", image="debian:13"}
  {job="image-build-summary", result="failure"}
  {job="image-build-summary"} |= "Stopped:"
  ```

  The summary names what the run published, per image. A `Published:`
  line lists the images that reached the site with their `latest.qcow2`
  updated; an `Unannounced:` line lists any image that arrived under
  its dated name while the second rsync, the one that updates
  `latest.qcow2`, did not. An unannounced image is on the site with
  nothing pointing at it, so `latest.qcow2` still leads to the day
  before and the image has to be re-published or the symlink fixed by
  hand:

  ```
  {job="image-build-summary"} |= "Unannounced:"
  ```

  A run that stops before its end still sends a summary. A stop while
  preparing the VM (apt, the diskimage-builder pull from upstream
  `master`, applying `diskimage-builder-patches/`) has a `Stopped:`
  line, the last forty lines the preparation printed, and the image as
  not attempted. A stop anywhere else outside the image build names the
  line of `build.sh` and the command that failed.

Shipping happens only when both `SF_IMAGES_LOKI_URL` and
`SF_IMAGES_LOKI_TENANT` are set. In the workflow they come from the
`images-publish` environment's secrets, which only `develop` receives,
so a dispatch from a branch ships nothing and its run warns so when it
starts. If `{job="image-build"}` goes quiet, check those first.

## When a build fails

When an image fails to build, the nightly files a GitHub issue labelled
`build-failure:<image>`. There is one issue per broken image, so a
second broken image is not hidden behind the first.

The issue is updated for as long as the image keeps failing, so an
outage is one issue rather than one per night, and it closes itself
when the image next builds. To find the cause, follow the Actions run
and the `.qcow2.log` named in [Where the logs are](#where-the-logs-are).

This happens only on the real nightly: `develop` with `publish` on. A
dispatch from a branch, or with `publish` off, files nothing. A
cancelled run also reports nothing at all: it does not file for a leg
that failed before the cancel, nor close one that had already
succeeded, so a cancel leaves the tracker as it was.

The issue closes itself only for an image the nightly still builds. One
dropped from `build.sh`'s default list, or dispatched by hand under a
name the nightly never builds, keeps its issue open, because nothing
reconciles an image the run was not asked for. Close it by hand, or run
`tools/build-failure-issue.sh resolve <image> <run-url>` with `GH_TOKEN`
set to a token that can write issues here; the run URL is only used as
the closing comment's text, so for a hand close any URL, or a note, does.

It also reports an image whose build never finished, such as one whose
runner vanished mid-build. The report compares the images the run was
asked to build with the results GitHub recorded, instead of waiting for
each build to report for itself.

This is the "did it build and fail" signal. The separate freshness
watchdog (`image-freshness.yml`) is the "is the published site going
stale" signal; they are kept apart because they fail in different ways.

## The publishing credential

Publishing needs secrets that live in the `images-publish`
environment, which only `develop` may deploy from. A dispatch from a
branch takes no environment and so no secret. The environment holds the
SSH key, the pinned host key for the image server, the rsync target,
and the two Loki settings.

The key belongs to an account on sfyow that is confined with `rrsync`:
it can run rsync inside the image document root and nothing else, and
only from the CI VMs' egress address. Images travel over sfyow's
WireGuard tunnel address, not the public one. The key, the target and
the address are not written here because this repository is public.

If every image's publish fails, suspect the egress address having
changed, which the account refuses, before suspecting the key.

A job killed during its upload, by its timeout or by a lost VM, can
leave rsync's temporary file in the label directory: a hidden
`.<image>.qcow2.<random>`. Retention only ever deletes `*.qcow2` and
`*.qcow2.log`, so nothing removes it. List hidden files in a label
directory on sfyow after such a run, and delete any that no rsync is
still writing.

## If the debian-13 runner label is broken

The build runs on VMs booted from the `debian-13` label, which is
itself one of the images this repository publishes. A bad `debian:13`
image can therefore stop the build that would replace it. The
conductor's checks catch most bad images before they are used, but not
one that boots and passes its checks yet breaks diskimage-builder.

To recover, point the label back at the previous blob with
`sf-client label update`, wait for new VMs to boot from it, and
dispatch `debian:13` from `develop` with `publish` on. The freshness
watchdog reports the stall on the third day either way.

## Building build.sh directly

```
sudo --preserve-env=SF_IMAGES_LOKI_URL,SF_IMAGES_LOKI_TENANT \
    ./build.sh --no-push debian:13
```

* `sudo` resets the environment, so without `--preserve-env` the
  Loki variables you exported do not reach `build.sh`. The run warns
  if `SF_IMAGES_LOKI_URL` is missing.
* Without `--no-push`, a run publishes what it builds and prunes old
  images, keeping the newest seven of each. Where it publishes is
  `SF_IMAGES_PUBLISH_TARGET`, an rsync destination: a local directory
  or `user@host:path`. There is no default: a run that would publish
  and has no target exits 2 before it builds anything, rather than
  writing the images to whatever machine it happens to be on.
  `build.sh` knows nothing about SSH. rsync takes `RSYNC_RSH` from the
  environment, so a remote target's key and host key go there. Under
  `sudo`, add both to `--preserve-env`. Retention refuses to delete
  anything, and says so, if the target's listing does not show the
  image just published and `latest.qcow2`.
* `--no-push` leaves every image the run builds under
  `/srv/sf-images/output/<label>/` and says so in the summary. They
  stay there until the next publishing run, which empties the directory
  before each image, so a `--no-push` of the whole list needs disk for
  all of them at once. File names carry only the date, so rebuilding an
  image the same day replaces the earlier one.
* Flags go before the image list, and several images are quoted as one
  argument: `./build.sh --no-push "debian:13 rocky:9"`. An unknown
  flag, or anything after the image list, is refused rather than
  guessed at, because the guess that goes wrong is a run that
  publishes.
* `--list-images` prints the list `build.sh` would build and exits, as
  an unprivileged user, with no target and none of the build
  dependencies. `tools/check-image-freshness.sh` reads the list that
  way.

## Checking whether a change is live

See the log beside the image, above: the element list is printed at the
top of every per image log. The same line in Loki, for the whole run:

```
{job="image-build"} |~ "Building elements:"
```

## Scratch space is on disk, not /tmp

`build.sh` sets diskimage-builder's `TMP_DIR` to `/srv/sf-images/tmp`.
DIB defaults to `/tmp`, which can be a small tmpfs: on the machine the
nightly used to run on it was 2G, sized for other services. Most of a
build never notices, because DIB mounts a separate tmpfs for each
image's chroot. The exception is the `extract-image` element, which the
CentOS Stream 9 image uses (and so may any other image built from an
upstream cloud image): when a newer upstream image is downloaded, it
repacks the image into a tarball under `TMP_DIR`. That needs a raw copy
of the image plus a tarball of about 1.2G. On 2026-10-08 a new CentOS
Stream 9 image arrived, the repack failed with
`gzip: stdout: No space left on device`, and because the repack only
reruns while the cached image is newer than the cached tarball, every
night after that failed the same way.

A failed repack shows in `{job="image-build"}` as `Working in
/tmp/tmp.*` followed by the ENOSPC line, and in the run summary as that
one image failing while the rest build.

`build.sh` also sets `DIB_NO_TMPFS=1`, so DIB builds on disk instead
of in its per-image tmpfs. DIB mounts two of those, the chroot and the
image, and lets each grow to half of RAM with nothing capping the pair.
On an 8 GB CI VM, ubuntu:22.04 ran out of space writing its initramfs
(`zstd: ... No space left on device`), and debian-gnome:12's VM died
mid-build without a log, which is what the two mounts overrunning RAM
looks like. The VM has 200 GB of disk and nothing else on it, so
building on disk beats renting a bigger VM, where the pair would still
be uncapped. It is set in `build.sh` rather than in the workflow so a
hand run on a small VM builds the way CI does.

## Dependency updates

Renovate does not run from a workflow in this repository. It runs
centrally, from `shakenfist/development`'s fleet runner, over every
repository in the organisation, and `renovate.json` extends that
repository's `renovate-fleet` preset, which holds the shared policy: the
schedule, the 3-day `minimumReleaseAge`, automerge off, the pre-commit
manager and SHA pins for third-party actions. [The Renovate
audit](https://github.com/shakenfist/development/blob/main/docs/audits/renovate.md)
describes the runner, its cadence and the preset. `renovate.json`
carries nothing beyond the preset. Do not add a per-repository Renovate
workflow back: two Renovate instances over one repository race on branch
creation.
