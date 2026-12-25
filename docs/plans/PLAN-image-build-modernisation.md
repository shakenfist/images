# Image build modernisation

## Prompt

Written 2026-09-12, after the nightly image builds were found to
have produced nothing for sixteen days without anyone noticing.
The immediate defects are fixed in shakenfist/images#2. This plan
is about the mechanism that let the outage last sixteen days,
which that pull request does not address.

Read `build.sh` before acting on any phase here. It is the whole
build system and it is one 19KB Bash script; every claim in this
plan about how the build behaves is a claim about that file.

## Situation

Nightly builds run from cron on sfyow-1:

```
0 5 * * * cd /srv/sf-images/images; ./build.sh
```

There is no output redirection, so cron mails root. Nobody reads
root's mail. This is the entire failure notification mechanism.

**What happened.** `ubuntu:20.04` began failing on 2026-08-27 with
`grub-install: error: unknown filesystem`. `build.sh` runs under
`#!/bin/bash -e` and `ubuntu:20.04` was first in build order, so
the single failure aborted the script. No image was rebuilt between
2026-08-26 and 2026-09-12 -- sixteen days.

**Why it stayed invisible.** `push_log_to_loki()` (`build.sh:107`)
records each image's outcome to Loki with a `success` or `failure`
label, so monitoring signal did exist. It did not help, for a
reason worth stating precisely because it shapes Phase 4: when the
script aborts, the images after the failure emit **nothing at
all** -- not a failure record, no record. Only `ubuntu:20.04`
reported failure. The other thirteen images were silent, and
silence is indistinguishable from "not scheduled tonight". Any
alert built on the presence of a failure event would have caught
one image and missed thirteen.

**The second defect found while fixing the first.** The root cause
was not the end-of-life status of Ubuntu 20.04. sfyow-1 runs Debian
13 trixie, whose e2fsprogs 1.47.2 enables the `orphan_file` and
`metadata_csum_seed` ext4 features by default. `grub-install` runs
inside the chroot, so the **guest's** grub must read the
filesystem, and grub gained support for those features only in
2.12:

| Image | Guest grub | Result |
|---|---|---|
| ubuntu:20.04 | 2.04 | FAIL |
| ubuntu:22.04 | 2.06 | FAIL |
| ubuntu:24.04 | 2.12 | PASS |
| debian:13 | 2.12 | PASS |

The build host was upgraded and every guest older than grub 2.12
broke. Nothing declared, pinned, or even recorded the builder's
own distribution version -- it is whatever sfyow-1 was last
upgraded to. This is the single most important fact in this
document and it drives the Phase 2 recommendation.

**A third defect, found by reading the build logs.**
`debian-docker:12`, `debian-gnome:12` and `debian-xfce:12` passed
`DIB_RELEASE=bullseye` while naming the `debian-12-extras`
element, from commit `8d73ca9` on 2024-07-06 until 2026-09-12 --
two years and two months of publishing Debian 11 under a Debian 12
name. No test, no check and no human noticed. The blast radius
reached private-ci, whose CI dependencies cache disk snapshots
`debian-gnome-12` (shakenfist/private-ci#38).

**Where things stand.** All fourteen images in the current default
list were observed building successfully in the catch-up run of
2026-09-12 00:59-02:07 UTC and the corrected bookworm rebuild that
followed. The six mislabelled copies in each of the three affected
directories have been deleted from images.shakenfist.com.

**Repository standards.** This repository is on shakenfist/
development's excluded list. It has no `.github/`, no
`.pre-commit-config.yaml`, no `docs/` (until this plan), no
renovate configuration, no tests, and its default branch is
`master` rather than `develop`. `build.sh` has 91 outstanding
shellcheck findings, including a dead `if [ $? -gt 0 ]` at
`build.sh:215` that follows a redirect and can never fire.

**Every sentence of that paragraph is now spent, noted 2026-11-28 by
Phase 6's survey.** It is left standing because it is what the plan was
written against, and the phases that answered it are easier to read
against the state they found. As of `origin/develop` at 4444246: the
repository has `.github/`, `.pre-commit-config.yaml`, `docs/`, renovate
and a test suite (#20, Phase 5); the default branch is `develop`
(d927bd5, #53); and `shellcheck -x build.sh` reports nothing (4151831,
#42). The repository is still on the excluded list, scoped to
`eol-distro` alone -- that one is somebody else's decision and is
recorded under Phase 5's *Deferred*.

## Mission and problem statement

Make a failed or missing image build visible within a day, and
make the builder's own environment a declared input rather than an
accident of whenever the build host was last upgraded.

This plan deliberately does not cover: the content of the images
themselves, the DIB patches under `diskimage-builder-patches/`,
whether the fleet should consume these images at all, or the
retirement of further end-of-life distributions. It also does not
attempt to add meaningful automated testing of image *contents* --
booting and inspecting a published image is worth doing and is
listed under Future work, but it is a larger piece of work than
this plan should absorb.

## Open questions

These are the three questions that prompted this plan. Each states
the decision the plan takes by default if nobody answers.

### Q1. Should builds still happen on sfyow, or should it strictly host?

**Default decision: split the roles.** sfyow becomes strictly the
host for images.shakenfist.com; builds move to an ephemeral runner
whose operating system is a declared, pinned input.

The argument is not tidiness, it is the grub outage. The build
broke because sfyow-1 was upgraded to trixie and e2fsprogs changed
its ext4 defaults underneath a build system that never declared
what it was building on. A long-lived, mutable build host makes
every build depend on the accumulated state of one machine --
`build.sh:72` installs packages and then builds and patches DIB
from source, so that state is substantial. An ephemeral builder
turns "which distro do we build on" into a line in a workflow file
that changes when somebody decides to change it, and that one
change would have converted a sixteen-day outage into a reviewable
one-line diff.

`block-device-compat.yaml` is worth reading in this light. It is a
real fix and it should stay, but it is a compatibility shim that
exists because the builder moved without anyone choosing to move
it. Pinning the builder does not make the shim unnecessary -- old
guests still have old grub -- but it stops the next such surprise
arriving unannounced.

Costs, stated honestly:

* **Transfer.** Publishing stops being a local `rsync` to
  `/srv/www/images.shakenfist.com/` (`build.sh:273`) and becomes a
  network copy of roughly 10GB per night. Whether that is minutes
  or hours depends on where the builder sits relative to sfyow,
  **which I do not know and could not determine from the
  repository**. This needs a real answer before Phase 2 is
  scheduled; if the builder cannot reach sfyow cheaply, the
  default decision is wrong and the fallback below applies.
* **Credentials.** The builder needs write access to sfyow's
  document root. That is a new secret with a new blast radius.
* **Build time.** A fresh builder rebuilds DIB from source every
  run. Acceptable if images are built in parallel; painful if not.

**Fallback if the transfer cost turns out to be prohibitive:**
keep building on sfyow, but pin what the build runs *in* by doing
the build inside a container or a throwaway VM on sfyow, so the
host's own distribution stops being an input. This gets most of
the reproducibility benefit and none of the transfer cost, and it
is the option to take if Q1's unknown resolves badly.

### Q2. What mechanism?

**Default decision: GitHub Actions, with a matrix job per image
and `fail-fast: false`.** The conclusion is the obvious one, but
the reason that matters is not the one usually given.

The value is not "Actions is where our other CI lives", true
though that is. It is that a matrix with `fail-fast: false` makes
the sixteen-day outage **structurally impossible**. One image
failing stops that image. Thirteen others build. No amount of
notification bolted onto the current serial `bash -e` script
achieves that, because the script's failure mode is to stop doing
the work, and a notification about work that was never attempted
is the hardest kind of alert to act on.

What Actions also brings, in rough order of value: per-image
history with logs retained; `workflow_dispatch` to rebuild one
image by hand without editing a cron line on a server; the
issue-filing pattern for Phase 3; and review of build changes
through pull requests, which this repository has barely used --
shakenfist/images#2 was the first pull request this repository
has ever had, and it is numbered 2 only because an issue took
number 1.

Alternatives considered and rejected:

* **Keep cron, add notification.** Cheapest, and it is a genuine
  option if Phase 1 lands and nothing else does. Rejected as the
  target state because it leaves the build serial and fail-fast,
  fixes visibility without fixing the thing being made visible,
  and leaves no history to look at when an image starts failing
  intermittently.
* **GitHub-hosted runners.** Rejected twice over. The fleet's
  `self-hosted-runners` consistency criterion bans them for cost,
  and independently the disk available on a hosted runner is far
  too small for a DIB build that produces a 1.4GB compressed
  image from a much larger working tree.
* **Zuul.** The fleet already reads Zuul results for OpenStack
  work, so it is not unfamiliar. Rejected as disproportionate:
  this is fourteen independent builds on a timer, which is the
  case Actions matrices handle natively.

**A constraint that must not be missed: this repository is
public.** A self-hosted runner attached to a public repository is
a documented security hazard -- a pull request from a fork can
execute arbitrary code on the runner, and this runner has `sudo`,
loop devices and (under the default decision for Q1) a credential
that writes to the public image site. Any implementation must
therefore:

* trigger the build job from `schedule` and `workflow_dispatch`
  only, never from `pull_request` on forks;
* keep the publishing credential out of any job reachable from a
  fork; and
* prefer ephemeral runners, which bound the damage to one job.

If that cannot be arranged, building on sfyow behind a cron
trigger is *safer* than building on a fork-reachable self-hosted
runner, and Q1's fallback should be taken for this reason rather
than the transfer one.

### Q3. How would we know a build run had failed?

**Default decision: two independent signals, filing GitHub
issues. Both are needed, because they fail differently.**

**Signal A -- the build ran and failed.** A matrix job fails;
a follow-on job files or updates a GitHub issue. Reuse the pattern
already proven in shakenfist/actions'
`.github/workflows/canary.yml:95-155`: ensure the label exists with
`gh label create --force` (because `gh issue create` fails outright
on a missing label, losing the report at exactly the wrong moment),
look for an open issue with that label, and comment on it rather
than filing a second one. One issue per outage, not one per night.

Two adaptations for this repository. The label should be per image
(`build-failure:debian:13`), not one global label, so a single
broken image does not hide a second one behind it. And the body of
the script belongs in `tools/`, not inline in the workflow: the
fleet convention is that no CI step carries more than about five
lines of script, and the canary's copy is thirty-five.

**Signal B -- the build did not run at all.** A scheduled job that
makes a `HEAD` request to
`https://images.shakenfist.com/<image>/latest.qcow2` for every
image in the default list and files an issue for any whose
`Last-Modified` is older than a threshold.

Signal B is the one that would have caught this outage, and it is
worth being precise about why. Signal A can only fire for work
that was attempted. On 2026-08-27 exactly one image attempted and
failed; thirteen were never reached and reported nothing. Signal A
alone would have produced one issue about `ubuntu:20.04` -- which,
being an end-of-life image nobody urgently needed, is precisely
the issue most likely to be triaged as "yes, we know" and left.
The thirteen images that mattered would have stayed silent.

Signal B also measures the right thing. It tests what a consumer
actually receives, not what the build system believes it did, so it
catches the cases Signal A cannot see at all: the publish step
silently failing, nginx serving a stale directory, a full disk, the
workflow being disabled, the schedule never firing, or the runner
being offline. A build system reporting its own health cannot
report that it did not run.

For that reason Signal B must not run on sfyow and must not depend
on any of the build machinery. It needs outbound HTTPS and nothing
else, so it can run anywhere -- and it should, deliberately,
somewhere with no other connection to the thing it is watching.

Threshold: start at **72 hours**, not 24. Nightly builds already
skip a night for transient reasons, and an alert that cries wolf
weekly gets muted, which is how the current mail notification
died. Three days is short enough that sixteen would have been
impossible and long enough to survive one bad night.

## Execution

Phases are sections of this file rather than separate phase files,
per `docs/plans/index.md`. Two phases are exceptions and have their
own file, as the template's note for this repository allows
(`PLAN-TEMPLATE.md:82`): Phase 2, which is large enough and spans
33fl, and Phase 8, which reads twenty landings through eighteen
checks and four wave-2 briefs.

| Phase | Merged | Status |
|-------|--------|--------|
| 0. Planning foundation | 39303ef (#3) | Complete |
| 1. One failure stops one image | 47ed141 (#6), 3423343 (#12) | Complete |
| 2. Move the build mechanism ([phase file](PLAN-image-build-modernisation-phase-02-move-the-build.md)) | da7683b (#23), 65deaf6 (#27), 76d080a (#34) | Complete |
| 3. Failure files an issue | b04af56 (#40) | Complete |
| 4. Freshness watchdog | acccd2b (#5) | Complete |
| 5. Repository standards | a75db0b (#20), 4151831 (#42), 77d8e76 (#43) | Complete |
| 6. A pre-push audit runbook | a2fdcb6 (#61) | Complete |
| 7. A regression test for the wave-1 commands | 38400f8 (#66) | Complete |
| 8. Push audit ([phase file](PLAN-image-build-modernisation-phase-08-push-audit.md)) | | In progress |

Phases 1 and 4 are deliberately ordered before and independent of
Phase 2. Both are worth having even if the mechanism question is
never resolved, and neither depends on its answer. If this plan
stalls, it should stall after Phase 4, not before it.

### Phase 0. Planning foundation

Status: Complete

This phase. The repository had no planning template, which made
writing a plan for it circular -- hence bootstrapping the template
first and writing the plan on top of it.

* `PLAN-TEMPLATE.md` at the repository root, carrying all nine
  shared blocks required by shakenfist/development's
  `plan-template` criterion, verbatim and at current versions
  (`plan-push-audit-phase` is at v3; the other eight at v1).
  Blocks were assembled by concatenating the canonical files
  rather than transcribed, and verified byte-identical.
* `docs/plans/index.md`, following the `plan-index` criterion:
  `Date` then `Plan` leading columns, `YYYY-MM-DD` dates, oldest
  first, status from the shared vocabulary.
* This plan.

Note that this repository is **excluded** from the fleet
consistency audit, so nothing verifies any of the above overnight.
The template was built to the audited standard anyway: matching the
fleet costs nothing here and diverging would have to be explained
to every agent that reads it. Whether this repository should be
brought into audit scope is Phase 5's business.

### Phase 1. One failure stops one image

Status: Complete
Effort: medium. Model: sonnet.
Merged: 47ed141 (#6), and 3423343 (#12), which fixed #10 -- the
run summary this phase added went only to stdout, which cron
discarded, so #12 ships it to Loki as `{job="image-build-summary"}`.

Closed out on 2026-10-24, in the first commit of Phase 2. The
verification below was never run as a deliberate experiment, but
the nightly build has since run it for real, which is better
evidence. In October 2026 the summary stream recorded several
consecutive runs with `Failed: centos:9-stream` (the `/tmp` tmpfs
exhaustion that #18 fixed) beside
`Built:` for all thirteen other images -- one failure stopping one
image, on the build host, with the summary naming only the broken
image. Query: `{job="image-build-summary"} |~ "^Failed:"` on the
`sfyow` tenant.

Make `build.sh` continue past a failed image and report at the end,
instead of aborting the run. This is the outage class, and fixing it
here means it is fixed whether or not Phase 2 ever happens.

The mechanism was traced on 2026-09-13 and is not quite what this
phase originally assumed. Three findings shape the work, and the
third will mislead anyone who does not know it.

**The build failure is invisible because of a pipe, not because
detection is hard.** `disk-image-create` is piped into `tee`, so the
pipeline reports `tee`'s exit status and never the builder's. The
comment above the check asks "why is it so hard to detect a DIB
failure?"; the answer is that nothing has ever read the right
variable. `${PIPESTATUS[0]}`, taken immediately after the pipeline,
carries the real status and does not trip `errexit` -- confirmed by
experiment. That is the root-cause fix, and it is the same idiom the
fleet's `workflow-standards` criterion asks for elsewhere.

**Do not reach for `pipefail` globally instead.** The retention
pipeline ends in `head`, which closes the pipe early; under
`pipefail` that pipeline reports 141. Scoping the fix to
`PIPESTATUS` at the one pipeline that matters avoids inventing a new
failure in the publish path.

**`errexit` cannot be re-armed inside a subshell in a condition
context.** Both `if build ...; then` and `if ( set -e; build ... );
then` were tested; both ran straight past a failing command and then
reported success. So the obvious implementation -- wrap the call
site and catch the return -- produces a function that silently
continues after a failed `qemu-img convert` and publishes whatever
is on disk. `build()` has to stop depending on `errexit` internally
and check its own fallible steps instead.

The work:

* Replace the dead exit status check with one that reads
  `${PIPESTATUS[0]}`. It is at `build.sh:249` as of 39303ef -- this
  phase originally cited line 215, which the comment block added in
  #2 has since moved, so find it by content rather than by line.
  Keep the "Build completed successfully" grep as a second
  assertion: it catches a builder that exits zero having done
  nothing.
* Make `build()` explicitly error-checked. `qemu-img convert`, the
  `rsync` publish, the `latest.qcow2` relink and the `cd` pair each
  need a checked failure path, because per the third finding
  `errexit` will not be in force inside the function.
* Accumulate outcomes inside `build()` rather than editing the 38
  call sites, and exit non-zero at the end with a summary naming
  which images failed. A non-zero exit is what Phase 2 and the
  current cron mail both key off, so it must survive.
* Emit a `failure` log record for every image in the list that did
  not produce an image, by reconciling the requested list against
  the recorded outcomes at the end of the run. The absence of a
  record is what made the outage unreadable after the fact, and the
  reconciliation is what covers images a run never reached at all.
* Guard the retention arithmetic. When a directory holds fewer than
  seven images, `numextra` goes negative and `head -$numextra`
  becomes `head --4`, which errors inside a command substitution and
  is discarded. Nothing is lost today because there is nothing to
  delete, but it is the same class of defect as the dead exit status
  check -- an error path that cannot report -- and this phase is
  already editing that function.
* Move the log shipping destination and tenant out of the script and
  into the environment, defaulting to not shipping when unset. Where
  build logs go is a property of the deployment rather than of the
  build, and this repository is public.

Verification: run `./build.sh "debian:13 <a deliberately broken
image> rocky:9"` on a build host and confirm that `debian:13` and
`rocky:9` both publish, that the script exits non-zero, and that the
summary names only the broken image.

### Phase 2. Move the build mechanism

Status: Complete
Effort: high. Model: opus.
Plan: [PLAN-image-build-modernisation-phase-02-move-the-build.md](PLAN-image-build-modernisation-phase-02-move-the-build.md)

**Q1 was answered on 2026-10-24.** Build on the sfcbr CI cluster's
ephemeral VM runners and push to sfyow over the WAN; the link is
fast enough and a slow copy is acceptable. That is Q1's default, so
the fallback below it is not taken. The phase is large and crosses
into 33fl, so it has its own file, which holds the survey, the
decisions and the step plan. In outline: one
`[self-hosted, vm, debian-13, m]` job per image, publishing through
an rrsync-confined key that only sfcbr's egress address can use;
the sfyow cron is retired on the day the conductor on maui starts
dispatching the workflow nightly, because GitHub's `schedule` trigger
proved unreliable across the fleet; and a Grafana alert outside this
repository covers the nightly build silently stopping. The trigger
was changed from `schedule` to a conductor dispatch on 2026-10-27,
before cutover; the phase file records why.

The original brief, kept for the record:

Implement the answers to Q1 and Q2: a GitHub Actions workflow with
a matrix job per image and `fail-fast: false`, on a runner whose
operating system is pinned, publishing to sfyow.

* Do not schedule this phase until the Q1 transfer question has a
  real answer. Both of its possible answers lead to a coherent
  design and they are different designs; guessing means building
  one and discovering it was the other.
* Whichever answer, the builder's distribution becomes an
  explicit, reviewable value. That is the point of the phase.
* Honour the public-repository constraint in Q2. No
  `pull_request`-triggered job touches the publishing credential
  or runs on a runner with `sudo`.
* Retire the cron entry on sfyow **in the same change** that the
  workflow starts running, not before and not after. Two
  schedulers both believing they own the nightly build is a worse
  state than either alone.
* `build.sh` stays the thing that builds one image. It should not
  be reimplemented in YAML; the workflow calls it per image.

### Phase 3. Failure files an issue

Status: Complete
Effort: medium. Model: sonnet. Planned at medium effort on
2026-11-04, because the mechanism it needs already exists in this
repository and this phase follows it rather than inventing one.
Depends on: Phase 2 (Complete).

Signal A from Q3: the build ran and an image failed, so a GitHub
issue appears without anyone looking for it, and closes itself
when the image builds again. Signal B (Phase 4, the freshness
watchdog) already covers the build *not running*; the two are kept
separate on purpose because they fail differently, and this phase
adds only the first.

This phase touches no image contents -- no `build.sh`, no
`elements/`, no `block-device-compat.yaml`. It adds one tool under
`tools/`, its test, one follow-on job in `image-build.yml`, and a
docs section. So the template's "an affected image was actually
built" check does not apply; the end-to-end check is a deliberately
broken build on `master` filing a real issue (Verification below).

Per this repository's convention (see `docs/plans/index.md`), this
phase is a section of the master plan rather than a separate file.
Phase 2 is the single exception, because it was large and spanned
33fl. Phase 3 is neither.

#### What the survey found

Surveyed on 2026-11-04 against `master` at 0bae79b. Three of the
premises the original Phase 3 bullet list carried were written
before Phase 4 landed and are now stale; they are corrected here,
at source.

* **The pattern to follow is in this repository now, not in
  another one.** The original brief said to follow
  shakenfist/actions' `canary.yml:95-155`. Phase 4 shipped
  `tools/freshness-issue.sh` and `tools/test-freshness-issue.sh`,
  which are a complete, tested, house-style implementation of the
  exact file-or-comment-then-close-later pattern this phase needs:
  `gh label create --force` for idempotency, an open-issue lookup
  by label, comment-on-existing versus create-new, and a `resolve`
  mode that closes the issue. `canary.yml` was its ancestor; the
  in-repo tool is the model, and Phase 3's tool is close enough to
  it that most of the brief is "mirror that file".

* **The tool also resolves, so its name should not say only
  "file".** The original name `file-build-failure-issue.sh`
  describes half of what it does. It is
  `tools/build-failure-issue.sh` here, matching
  `freshness-issue.sh`, which files and resolves under one name.

* **`if: failure()` on a single follow-on job is not enough for a
  `fail-fast: false` matrix.** `image-build.yml` builds each image
  in its own matrix leg (`.github/workflows/image-build.yml:79-113`,
  job named `Build <image>`). A single `needs: build` job sees only
  the matrix's aggregate conclusion, not which legs failed, and
  `if: failure()` would skip the job entirely on a clean night --
  but a clean night is exactly when issues for recovered images must
  be *closed*. The design below reconciles the requested image list
  against the run's per-job conclusions instead.

Also confirmed: no `tools/build-failure-issue.sh` or
`file-build-failure-issue.sh` exists yet, and `image-build.yml`
files no issues (`grep -ni issue .github/workflows/image-build.yml`
is empty). `tools/run-tests.sh` globs `tools/test-*.sh`, so a new
suite is picked up with no edit there, and `ci.yml` runs it on every
pull request. The build job holds `issues: write` nowhere today; its
only elevated grant is the `images-publish` environment on `master`.

#### Decisions

**D1. A follow-on job reconciles the requested list against the
run's actual per-job conclusions, rather than each leg reporting
itself.** This is the decision most likely to be argued with,
because filing from inside each matrix leg would be simpler YAML and
need no API call. It is wrong for one concrete reason seen in this
very workflow: in Phase 2's 2d run, debian-gnome:12's runner VM died
mid-build, so that leg executed no further steps -- no log, no Loki
summary, and under a report-from-inside-the-leg design, no issue
either. The silence of a leg that never finished is precisely the
failure Signal A exists to break. Only an observer that compares the
list of images the run was asked to build against the conclusions
GitHub recorded can report "this image did not succeed" including the
died-VM and cancelled cases. That is the same reconcile-the-list idea
Phase 1 used for Loki records, one level up.

A secondary benefit: `issues: write` then lives only on this small
follow-on job, never on the root-running build job that executes
untrusted distribution scriptlets. That is a weak argument on its own
-- the build job already holds the publish key and `id_ci`, both far
more dangerous than a repo-scoped issue token -- but it costs nothing
and it is the right shape.

**D2. The reconcile logic lives in `tools/build-failure-issue.sh`,
not in the workflow.** The fleet convention is that no workflow step
carries more than about five lines, and a step that cannot be linted,
tested or run by hand is the worst place for logic that fires at
01:30. The tool mirrors `tools/freshness-issue.sh`:

* `file <image> <run-url>` -- upsert the one open issue labelled
  `build-failure:<image>`: comment if it exists, create it if not.
* `resolve <image> <run-url>` -- close that issue if it is open, and
  do nothing if it is not.
* `reconcile <images-json> <jobs-json-file> <run-url>` -- for each
  image in the requested list, find its `Build <image>` job in the
  run's jobs JSON and call `file` when the conclusion is anything but
  `success`, `resolve` when it is `success`. An image whose job is
  missing, `cancelled`, `timed_out` or `skipped` is treated as a
  failure to produce, not ignored.

`file` and `resolve` are the testable primitives; `reconcile` is what
the workflow calls.

**D3. The label is per image: `build-failure:<image>`.** A single
global label would hide a second broken image behind the first, which
is the whole failure mode the matrix's `fail-fast: false` was chosen
to avoid. One open issue per broken image, upserted so an outage that
lasts a week leaves one issue and not seven. Colons are legal in
GitHub label names; `freshness-issue.sh`'s label-create-with-`--force`
idiom is copied verbatim so a missing label never loses a report.

**D4. Only the real nightly files issues.** The follow-on job acts
only when `github.ref == 'refs/heads/master'` and `inputs.publish` is
true -- the same gate publishing uses. A branch dispatch, or a
`publish: false` test run, builds and may fail images on purpose; it
must not file production issues or close real ones. On every other
ref the job is skipped.

**D5. The follow-on job runs on a GitHub-hosted runner.** It needs
only the automatic `GITHUB_TOKEN`, `gh`, and api.github.com; it runs
no fleet code and touches no fleet secret. A hosted runner keeps it
off the VMs entirely, its minutes are free on a public repository,
and `gh` is preinstalled there, which the `[self-hosted, static]`
runners do not guarantee. This is the same reasoning, and the same
`# audit-ok: github-hosted-runner` marker, that `image-freshness.yml`
already carries. Its permissions are `issues: write` (file, comment,
close) and `actions: read` (read the run's job conclusions via
`gh api repos/<repo>/actions/runs/<run_id>/jobs`). The workflow's
top-level `permissions: contents: read` is unchanged; this job
overrides it locally, exactly as the freshness job does.

#### Step plan

PR C is this repository alone. 3a and 3b each are one commit; 3c is
one commit; 3d is operations the management session runs.

| Step | Effort | Model | Isolation | Brief for sub-agent |
|------|--------|-------|-----------|---------------------|
| 3a | high | opus | none | **Write `tools/build-failure-issue.sh` and `tools/test-build-failure-issue.sh`.** Model the tool closely on `tools/freshness-issue.sh` (read it first): same `set -euo pipefail` header, same `repo` resolution from `GITHUB_REPOSITORY` with a `gh repo view` fallback, same `gh label create --force` idempotency, same comment-vs-create and close logic, same explanatory header comment. Three modes (D2): `file <image> <run-url>`, `resolve <image> <run-url>`, and `reconcile <images-json> <jobs-json-file> <run-url>`. The label is `build-failure:<image>` (D3); the title names the image, e.g. `<image> is failing to build`; the body links the run, says which image, and says the issue updates while the problem lasts and closes itself when the image builds again (mirror `freshness-issue.sh`'s body conventions, flush-left prose, no four-space indents). `reconcile` reads the jobs JSON (the shape `gh api .../actions/runs/<id>/jobs` returns: `.jobs[] | {name, conclusion}`, job name `Build <image>`) with `python3` or `jq` -- check which the other tools use (`image-matrix.sh` uses python3) and match it; for each image in the images-JSON array, look up its `Build <image>` conclusion and call `file` for anything other than `success`, `resolve` for `success`; a missing job counts as a failure. An empty or unparseable image list reconciles nothing and exits 0 (the list job may have failed; that is Signal B's business, not this tool's). The test mirrors `tools/test-freshness-issue.sh` exactly: a `gh` stub on `PATH` that records its argument list, cases for file-creates-when-none-open, file-comments-when-open, resolve-closes, resolve-noop, the per-image label appears in the gh call, and reconcile against a small jobs-JSON fixture (one failed image files, one succeeded image resolves, one cancelled image files, one image whose job is absent files). For each guard, show the case failing with the guard reverted and say so in the commit message, per repo convention. Verify: `bash -n`, `tools/run-tests.sh`, `pre-commit run --all-files`. No image build is involved. |
| 3b | high | opus | none | **Add the issue-reporting job to `.github/workflows/image-build.yml`.** Read the whole file first for house style, and `image-freshness.yml:32-82` for the issue-job shape and the `# audit-ok: github-hosted-runner` marker. Add one job, suggested name `report-build-failures`, `needs: [list, build]`, `if: always() && github.ref == 'refs/heads/master' && inputs.publish` (D4 -- note `always()` so it still runs when a build leg failed), `runs-on: ubuntu-latest  # audit-ok: github-hosted-runner` (D5), `timeout-minutes: 10`, `permissions: {contents: read, issues: write, actions: read}`. Steps: check out with `persist-credentials: false`; fetch the run's jobs with `gh api repos/${{ github.repository }}/actions/runs/${{ github.run_id }}/jobs --paginate > jobs.json` (env `GH_TOKEN: ${{ github.token }}`); then `tools/build-failure-issue.sh reconcile '${{ needs.list.outputs.images }}' jobs.json "${RUN_URL}"` with `GH_TOKEN` and a `RUN_URL` built as `image-freshness.yml` builds it. Keep every step at or under the five-line rule -- the reconcile loop is in the tool, not here. Do **not** touch the `build` or `list` jobs, do **not** add any permission to them, and do **not** add a `schedule`, `pull_request` or `push` trigger (the file's header and D2 of Phase 2 forbid it). Verify: `actionlint` through `pre-commit run --all-files`, and `grep -nE '^\s+(pull_request\|pull_request_target\|push\|schedule):' .github/workflows/image-build.yml` still prints nothing. You cannot dispatch the workflow; say what 3d must confirm. |
| 3c | medium | sonnet | none | **Document Signal A.** In `docs/nightly-build.md`, add a section near the existing failure/logs material: when an image fails to build, the nightly files a GitHub issue labelled `build-failure:<image>`, one issue per broken image, updated while it stays broken and closed automatically when the image next builds; point to the Actions run and the `.qcow2.log` for the cause. Note that this is Signal A and the freshness watchdog is Signal B, and that a build the runner never finished is still reported because the reporting job reconciles the requested list against actual job results. Check `ARCHITECTURE.md` and `AGENTS.md`: update `ARCHITECTURE.md` only if its description of the build mechanism now omits failure reporting (add a sentence if so); leave `AGENTS.md` unless a convention changed (it did not). Update the README only if a documentation link changed (it did not). Verify: `pre-commit run --all-files`, and that the mermaid/markdown linters pass. |
| 3d | -- | -- | management session | **Prove Signal A end to end, then stop.** With the operator's go-ahead to push and open PR C: (1) dispatch `image-build.yml` on `master` with `publish: true` and `images: "debian:13 nosuch:image"`. debian:13 builds and publishes as normal; `nosuch:image` fails its leg. (2) Confirm a `build-failure:nosuch:image` issue was filed, and that debian:13 filed none. (3) Dispatch again on `master` with `publish: true` and `images: "debian:13"` and confirm it does not touch the `nosuch:image` issue (debian:13 is not that image). (4) Close the test issue by hand, or with `tools/build-failure-issue.sh resolve 'nosuch:image' <run-url>`, because `nosuch:image` is not in the default list and no nightly will resolve it. (5) Record the run URLs here under a *Results* note. Then stop for the operator; merging PR C stays with them. |

#### Risks and mitigations

**R1. The reconcile job spams issues if the gate is wrong.** A gate
that fired on branch or `publish: false` runs would file issues for
builds meant to fail. *Mitigation:* D4's gate, and 3d step (1) and
(3) exercise it on a real dispatch before anyone trusts it. *Who
checks:* the management session, in 3d.

**R2. A job-name change silently stops reporting.** `reconcile` maps
`Build <image>` names to images; renaming the build job without
updating the tool would make every lookup miss and file nothing.
*Mitigation:* the reconcile test asserts on the exact `Build <image>`
name, so a rename breaks `tools/run-tests.sh` in CI rather than in
production. *Who checks:* `ci.yml` on every pull request.

**R3. The issue token could be abused from the build job.** It is
not reachable: `issues: write` is on the hosted follow-on job only,
never on the root-running build job (D1, D5). *Who checks:* the push
audit, Phase 8, under checklist item 3.

**R4. A GitHub API change to the jobs payload.** *Mitigation:* the
reconcile test drives a fixed jobs-JSON fixture, so a parse the tool
cannot handle is caught locally; and a missing conclusion is treated
as a failure, which fails safe (an extra issue, not a missed one).

#### Verification and definition of done

Each item is something to run.

- [x] `tools/run-tests.sh` passes, including
      `tools/test-build-failure-issue.sh`, and the 3a commit message
      records each guard shown failing with the guard reverted.
- [x] `grep -nE '^\s+(pull_request|pull_request_target|push|schedule):'
      .github/workflows/image-build.yml` prints nothing.
- [x] `grep -n 'issues: write' .github/workflows/image-build.yml`
      shows it on the reporting job only, and `grep -n 'issues:'`
      shows no grant on `build` or `list`.
- [x] `pre-commit run --all-files` passes, including `actionlint`.
- [x] A `master` dispatch with `publish: true` and
      `images: "debian:13 nosuch:image"` leaves exactly one open
      `build-failure:nosuch:image` issue and none for debian:13 (3d).
- [x] A following `master` dispatch building only debian:13 does not
      close or comment that issue (3d step 3).

#### Back brief

Before executing any step, back brief the operator. One extra gate,
because it is cheap to propose and expensive to unpick once issues
start appearing in the tracker:

* **Before 3b,** confirm the reconcile-from-a-follow-on-job shape
  (D1) and the master-plus-publish gate (D4) with the operator,
  since the alternative -- filing from inside each matrix leg -- is
  the obvious design and this plan deliberately rejects it.

#### Execution notes

**2026-11-04 (AEDT), back brief and implementation.** The operator
agreed the design (D1's reconcile-from-a-follow-on-job shape and
D4's master-plus-publish gate), pre-authorised pushing and opening
PR C, and deferred 3d. 3a, 3b and 3c each ran as a sub-agent and
were reviewed and committed by the management session, in sequence
because all three write the one worktree.

* **3d cannot run until PR C is on `master`.** The reporting job's
  gate is `github.ref == 'refs/heads/master' && inputs.publish`, so
  a dispatch from the branch skips the job entirely. The live
  end-to-end check -- a `master` dispatch of `debian:13 nosuch:image`
  with `publish: true`, confirming one `build-failure:nosuch:image`
  issue appears and debian:13 files none -- waits until after the
  pull request merges. The operator will be asked again before it
  runs.
* **3b dropped the `--paginate` the step-table brief named.** The
  reconcile tool reads the jobs file as a single JSON document, and
  `gh api --paginate` concatenates one JSON object per page, which
  `json.load` cannot parse past the first. A nightly has about
  sixteen jobs, well under the API's default page size, so one
  unpaginated page holds them all. A run that ever exceeds a page
  would need the tool to merge pages instead; a missing conclusion
  already fails safe toward filing.

**2026-11-04 (AEDT), review rounds on PR C (shakenfist/images#40).**
Two automated rounds. Round one raised two fix items, both taken: the
reconcile stage swallowed a bad jobs file silently (python ran in a
process substitution errexit could not see), and the jobs fetch relied
on the API's default page size. Round two raised none. Decisions the
review changed, recorded here because they depart from the step briefs:

* **The reporting job carries `!cancelled()` as well as the gate D4
  names.** D4 and the 3b brief specify
  `always() && github.ref == 'refs/heads/master' && inputs.publish`.
  Without `!cancelled()`, cancelling a nightly part way leaves most
  legs `cancelled` or absent, which reconcile reads as failures, so one
  operator cancel would file an issue per unfinished image. The
  died-runner case D1 exists to catch ends as `failure`, not
  `cancelled`, so excluding cancelled runs does not weaken it. The
  trade-off taken: a cancelled run reports nothing at all, neither
  filing for a leg that genuinely failed before the cancel nor closing
  for one that had already succeeded.
* **The jobs fetch asks for `per_page=100` and the tool detects
  truncation.** Rather than leave the single-page assumption to a
  comment, the fetch names a ceiling of about ninety more images than
  the current list, and the reconcile tool exits non-zero when the page
  comes back full (100 jobs), so a run that ever outgrows the page fails
  loud instead of filing against every image that fell off it. A third
  review round asked whether this could misfire: an earlier form
  compared the response's `total_count` against the jobs returned, and
  `total_count` can exceed the latest-attempt jobs after a partial
  re-run. Counting the jobs on the page instead cannot misfire that
  way, because a re-run does not grow the page.

**2026-11-04 (AEDT), 3d live check on `master` (Results).** PR C merged
as b04af56 (#40), then Signal A was exercised end to end on `master`.

* A `publish: true` dispatch of `debian:13 nosuch:image`
  ([run 41795494726](https://github.com/shakenfist/images/actions/runs/41795494726))
  finished `failure`: `Build nosuch:image` failed, `Build debian:13`
  succeeded, and the reporting job filed one `build-failure:nosuch:image`
  issue (#41) and none for `debian:13`.
* A following `publish: true` dispatch of `debian:13` alone
  ([run 41797248163](https://github.com/shakenfist/images/actions/runs/41797248163))
  finished `success` and left #41 open with no new comment: a run that
  does not name an image does not disturb that image's issue.
* #41 was then closed with `tools/build-failure-issue.sh resolve
  'nosuch:image' <run-url>`, which posted the recovery comment and closed
  the issue, exercising the `resolve` primitive against a real issue.
  `nosuch:image` is not in the default list, so no nightly would have
  resolved it.

Every Definition-of-done item above now passes.

### Phase 4. Freshness watchdog

Status: Complete
Effort: medium. Model: sonnet.
Depends on: nothing. Independent of Phase 2.

Signal B from Q3, and the highest value-per-hour phase in this plan.
It is a scheduled job, a `HEAD` request per image, and a threshold.

* `tools/check-image-freshness.sh`: for each image in the default
  list, `HEAD https://images.shakenfist.com/<image>/latest.qcow2`,
  compare `Last-Modified` against the threshold, and report every
  stale image rather than exiting on the first one. Follow the house
  style already set by `tools/check-block-device-config.sh`:
  `errexit`, `nounset`, `pipefail`, an explanatory header, a usage
  line, and exit 0/1/2 rather than 0/1.
* Threshold 72 hours, as a named constant with the reasoning beside
  it. Nightly builds mean a healthy image is under 24 hours old, so
  72 tolerates two consecutive misses before it speaks -- long
  enough not to cry wolf over one bad night, short enough that the
  sixteen day outage would have been reported on day three.
* A `--list-images` flag on `build.sh`, printing the default list
  and exiting before the `apt-get` preamble, so the watchdog can
  derive the list rather than duplicate it. A watchdog with its own
  copy stops watching anything added to the real one, and does so
  silently. Everything before the preamble is safe to run anywhere,
  as an unprivileged user, so the flag adds no requirement on where
  the watchdog runs.

  This flag was originally an item of Phase 1. It moved here on
  2026-09-13 so that Phase 4 does not wait on Phase 1: the flag is
  three lines at the top of the script and shares nothing with the
  failure isolation work further down, while Phase 1 is surgery on
  the script that produces every image the fleet boots from.
  Landing the detector first is the same argument the parent plan
  makes for putting detection ahead of the migration, one level
  down -- doing the surgery first is a smaller version of the
  experiment that produced the outage.
* `.github/workflows/image-freshness.yml`, this repository's first
  workflow: a `schedule` trigger, `issues: write`, calling the script
  and upserting a single issue that lists everything stale. One issue
  for the run, not one per image.

Two things were confirmed on 2026-09-13 before writing this.

`Last-Modified` is usable. The published `latest.qcow2` is a symlink
and the server follows it, so the header carries the target's
modification time and differs per image -- `debian:13` reported
`Sat, 12 Sep 2026 05:17:21 GMT` while `ubuntu:22.04` reported
`05:05:55`. Nothing needs to parse a directory listing or a filename
datestamp.

**Run this on a GitHub-hosted runner, not a self-hosted one.** The
phase exists to detect the build host having stopped, so a watchdog
sharing infrastructure with the build is worth less than one that
does not; and this repository is public, so hosted minutes are free
and a hosted runner is the weaker trust boundary of the two. This is
a deliberate departure from the fleet's `self-hosted-runners`
criterion, which does not currently apply here -- see Phase 5 -- so
mark the line `audit-ok: github-hosted-runner` with the reason. If
Phase 5 brings this repository into audit scope, the exemption is
then already stated where the criterion looks for it.

Doing this before Phase 2 is deliberate. It is independent of every
mechanism question, it would have caught the outage that prompted
this plan, and it keeps working no matter what Phase 2 eventually
decides.

### Phase 5. Repository standards

Status: Complete
Effort: medium. Model: sonnet. The one code step (5a) runs at high
effort on opus, because it edits `build.sh` -- the live build system
every image the fleet boots comes from -- where a wrongly-quoted
expansion is a silent build break, not a lint nit. Planned 2026-11-05.
Merged: a75db0b (#20), which landed most of this phase from the
fleet consistency work rather than from this plan; then 4151831 (#42),
the shellcheck cleanup this phase planned, and 77d8e76 (#43), its
follow-up.
Depends on: nothing outstanding. Phase 6 (the pre-push audit
runbook) reads this phase's landing, so it waits on this.

Close the gap between this repository and the rest of the fleet.

**Corrected 2026-10-24 by Phase 2's survey.** This section was
written before #20, and most of its list is done:

* Done in #20: `.pre-commit-config.yaml` (shellcheck over `tools/`,
  whitespace, actionlint, skillsaw), `ci.yml` running it and
  `tools/run-tests.sh` on every pull request, renovate, gitleaks,
  CodeQL over the workflows, and the review bot triggers.
* Done outside this repository: it is now in shakenfist/development's
  audit matrix, scoped to `eol-distro` only, by
  `PLAN-image-supply-chain.md` phase 6. #20 measured it at 30 pass
  and 2 fail with that scope lifted.

**Scope narrowed on 2026-11-05.** Of the items that remained, only the
`build.sh` shellcheck cleanup is code this plan owns, and it is what
this phase takes. The other two are deferred as decisions rather than
dropped (see *Deferred* below). So this phase, as planned here, is the
shellcheck cleanup alone.

Per this repository's convention (see `docs/plans/index.md`), this
phase is a section of the master plan rather than a separate file.
Phase 2 is the single exception, because it was large and spanned
33fl; this phase is neither.

#### What the survey found

Surveyed on 2026-11-05 against `master` at b04af56, with the pinned
shellcheck (`shellcheck-py==0.11.0.1`, shellcheck 0.11.0 -- the version
`.pre-commit-config.yaml` runs).

* **119 findings, not 126.** The 126 above was at 8a179b6; re-counted
  here. All are low severity -- 40 warning, 78 info, 1 style, zero
  error -- and 116 of them are two idioms: 77 SC2086 (quote to prevent
  word-splitting and globbing) and 39 SC2046 (quote this command
  substitution). The other three are one-offs: SC2006 (one legacy
  backtick substitution), SC2196 (one `egrep`), and SC2155 (one
  `declare`-and-assign that masks a return value).
* **`build.sh` is the only shell script outside `tools/`**, and it
  sources nothing, so the hook's `-x` flag is moot for it and there is
  no sourced-file complication. The 34 files under `elements/` are DIB
  element data, not `.sh`.
* **The hook excludes `build.sh` by `files: ^tools/`,** with a comment
  that points here. Bringing it under the hook is the forcing function
  and the end state; clearing the findings is what makes that green.
* **The findings cluster in repeated build blocks** (for example the
  run around lines 990-1006), so the real variety is far smaller than
  119. But each site still needs a per-site judgment -- quote where the
  expansion is meant to be one argument, suppress with a reason where
  the word-splitting is deliberate (building a DIB element or argument
  list). Making that judgment on the script that builds every fleet
  image is why 5a is high/opus.

#### Decisions

**D1. Clear every finding; do not blanket-disable.** The end state is
`build.sh` under the same shellcheck hook as `tools/`, reporting
nothing. Each finding is either fixed by quoting, or carries a
`# shellcheck disable=SCxxxx` on the line above it with a one-line
reason naming why the word-splitting is intended. A file-top blanket
disable is not a result; it hides the next real finding -- the same
error-path-that-cannot-report class this plan has fought since Phase 1.

**D2. Scope the hook to `tools/` and `build.sh`, not all shell.**
Change the hook's `files: ^tools/` to `files: ^(tools/.*|build\.sh)$`
rather than dropping the filter. Dropping it would drag every
executable hook under `elements/` (DIB `finalise.d`-style scripts with
bash shebangs) into the linter at once -- a separate piece of work with
its own judgments. This phase brings in exactly the one script it
cleaned.

**D3. The build system is edited, so an image is actually built.**
Unlike Phase 3, this phase changes `build.sh`, and a quoting change can
alter how arguments split. So the Definition of done includes a real
build (5b): a branch dispatch with `publish: false` that builds a
representative image to success. `publish: false` keeps it off the site
and the branch ref keeps it off the issue tracker (Phase 3's D4 gate),
so it is safe to run before merge.

#### Deferred (recorded, not dropped)

* **#19: `master` vs `develop`, and secret-scanning push protection.**
  Repository settings and a disruptive decision, not code: every
  workflow triggers on `master` by name and fleet repositories
  reference it, so a rename is its own deliberate change, not a rider
  on a lint cleanup. Tracked in open issue #19. The operator chose on
  2026-11-05 to keep it out of this phase.

  **Taken up on 2026-11-13 as its own change.** Secret scanning and
  push protection were enabled on 2026-10-21, so only the rename
  remained. Phase 2 had already removed the largest obstacle: nothing
  on sfyow checks this repository out any more, so the build host no
  longer pulls `master` by name. What still names it is this
  repository's workflows and docs (changed on the
  `default-branch-develop` branch), the conductor's dispatch target in
  shakenfist/private-ci (`conductor/reports.py`, `'ref': 'master'`),
  and the `images-publish` environment's deployment branch policy,
  which names `master` alone. The last two are outside the diff, and
  each silently stops the nightly from publishing if it is missed: the
  conductor would dispatch a branch that no longer exists, and a
  `develop` run would be refused the environment. The cutover is one
  sitting, well clear of the 01:30 nightly: rename the branch in
  GitHub's settings (which retargets open pull requests and redirects
  old links); add `develop` to the environment policy and remove
  `master`; merge this repository's change; merge the private-ci
  change and let the conductor deploy; then dispatch
  `image-build.yml` on `develop` with `publish: false` and
  `images: debian:13` to confirm the environment is granted.

  **Landed 2026-11-13 as d927bd5 (#53).** The rename went through as
  described. `master` no longer exists on the remote at all, so a clone
  that has not pruned carries a stale `origin/master` and a stale
  `origin/HEAD`; `git fetch --prune && git remote set-head origin -a`
  is the fix, and `origin/master` resolving to something is not evidence
  that the branch is there. Every workflow, every document and the
  `images-publish` environment policy now name `develop`, which is why
  Phase 8 reads its diff ranges against `origin/develop`. The landing is
  in Phase 8's audit range: it is this plan's own deferred item, it
  edited the gate that decides whether an image publishes at all, and
  two of the three things it had to change were outside the diff.
* **Widening `REPO_OVERRIDES['images']` beyond `eol-distro`.** This is
  shakenfist/development's decision 6.5 to revisit, external to this
  repository; nothing here can settle it.
* **The executable hooks under `elements/`.** The shellcheck hook is
  scoped to `tools/` and `build.sh` (D2); the DIB element hooks under
  `elements/` are not linted. They are element data run inside the
  build chroot with their own conventions, so bringing them under the
  hook is a separate piece of work, left out deliberately rather than
  missed.
* The `AGENTS.md` "manually or via cron" item moved to Phase 2's
  cutover and is done.

#### Step plan

PR D is this repository alone. 5a is one commit; 5b is operations the
management session runs.

| Step | Effort | Model | Isolation | Brief for sub-agent |
|------|--------|-------|-----------|---------------------|
| 5a | high | opus | none | **Clear every shellcheck finding in `build.sh` and bring it under the pre-commit hook.** Read `build.sh` in full first; it is the build system and the point is to *not* change its behaviour. Run the pinned shellcheck (`shellcheck-py==0.11.0.1` in a venv, `shellcheck -x build.sh`) for the 119 findings: 77 SC2086, 39 SC2046, one each of SC2006, SC2196, SC2155. For each: quote the expansion where it is meant to be a single argument; where the word-splitting is deliberate (an unquoted expansion meant to become several arguments, such as a DIB element list), add `# shellcheck disable=SCxxxx` on the line above with a one-line reason -- never a file-top blanket disable (D1). Fix the three one-offs properly: backtick to `$(...)` (SC2006), `egrep` to `grep -E` (SC2196), split the `declare`-and-assign so the return value is not masked (SC2155). Then bring `build.sh` under the hook in `.pre-commit-config.yaml`: change `files: ^tools/` to `files: ^(tools/.*|build\.sh)$` (D2), leaving the `-x` arg and the pinned rev. Leave the work uncommitted; report, per changed line, whether it was quoted or suppressed and the reason for each suppression. Verify: the pinned `shellcheck -x build.sh` reports nothing; `pre-commit run shellcheck --all-files` passes; `bash -n build.sh`; `tools/run-tests.sh` passes. Do **not** touch `build()`'s logic, the retention arithmetic, the Loki or publish paths, or any `elements/` file. A behavioural change is out of scope; if a finding cannot be resolved without one, leave the code as is, suppress with that reason, and say so in the report. |
| 5b | -- | -- | management session | **Build a representative image to prove nothing broke, then stop.** With the operator's go-ahead to push PR D: dispatch `image-build.yml` on the phase branch with `publish: false` and `images: "debian:13 rocky:9"` (two different build paths -- Debian apt and Rocky dnf). Confirm both legs finish `success`; `publish: false` means nothing reaches the site and the branch ref means the reporting job is skipped (Phase 3 D4). Record the run URL under a *Results* note here. If a leg fails, the quoting changed behaviour -- hand back to 5a rather than merging. Then stop for the operator; merging PR D stays with them. |

#### Risks and mitigations

**R1. A quoting fix silently breaks a build.** An unquoted expansion
meant to split into several arguments becomes one if blindly quoted --
the classic build break. *Mitigation:* per-site judgment in 5a (quote
vs suppress-with-reason), the management review of the diff, and the
real build in 5b before anyone merges. *Who checks:* the management
session in review, and 5b.

**R2. Suppressions used as a shortcut.** A `# shellcheck disable` with
no reason is a blanket disable in disguise. *Mitigation:* D1 requires a
one-line reason per suppression; review rejects reason-free ones, and
the 5a commit message lists each suppression with its reason. *Who
checks:* the management session in review.

**R3. The hook pulls in `elements/` scripts.** Dropping the `files:`
filter would lint every bash hook under `elements/`. *Mitigation:* D2
scopes the filter to `tools/` and `build.sh` explicitly. *Who checks:*
a DoD grep that the filter names `build.sh` and matches no `elements/`
path.

#### Verification and definition of done

Each item is something to run.

- [x] The pinned `shellcheck -x build.sh` reports zero findings.
- [x] `.pre-commit-config.yaml`'s shellcheck hook `files:` matches
      `build.sh` and still `tools/`, and matches no `elements/` path;
      `pre-commit run shellcheck --all-files` passes.
- [x] Every `# shellcheck disable` added to `build.sh` carries a reason
      comment; `grep -n 'shellcheck disable' build.sh` shows only
      reasoned suppressions.
- [x] `tools/run-tests.sh` passes and `bash -n build.sh` is clean.
- [x] A `publish: false` branch dispatch building `debian:13 rocky:9`
      finishes with both legs `success` (5b), run URL recorded.

#### Back brief

Before executing, back brief the operator:

* the end-state hook scope (`tools/` + `build.sh`, not all shell: D2);
* the suppress-with-reason policy (D1);
* that 5b is a `publish: false` branch dispatch of `debian:13 rocky:9`,
  and confirm those two are the right representative pair.

#### Execution notes

**2026-11-05 (AEDT), back brief and implementation.** The operator
confirmed the design (D1 suppress-with-reason, D2 the hook scoped to
`tools/` and `build.sh`, D3 a real build), chose `debian:13` and
`rocky:9` as the 5b pair, and pre-authorised pushing and opening PR D.
5a ran as one opus sub-agent at high effort; the management session
reviewed and committed it.

* **5a cleared 119 findings** (`d57a220`): 113 quoted, three suppressed
  with a per-line reason at two sites (the bindep package list and the
  disk-image-create element lists), and the three one-offs fixed
  (backtick to `$(...)`, `egrep` to `grep -E`, and a split export so a
  return value is not masked). The shellcheck hook's `files:` now
  matches `tools/` and `build.sh`, and no `elements/` path.
* **Review caught a regression the static checks could not.** The
  sub-agent had quoted `${output}` but dropped the separating space in
  all 34 `build ${output} <release>` dispatch sites, so
  `build "${output}"<release>` glued the release onto the output path
  and shifted every argument to `build`. shellcheck, `bash -n` and
  `tools/run-tests.sh` all passed regardless, because none exercises
  those call sites. The management session restored the spaces and
  confirmed the build-call lines now differ from the original by the
  added quotes alone. The sub-agent's report had called the change
  behaviour-free; it was not until this fix.
* **5b built two images for real.** A `publish: false` dispatch on the
  phase branch of `debian:13 rocky:9`
  ([run 41894362962](https://github.com/shakenfist/images/actions/runs/41894362962))
  finished `success`: both `Build debian:13` and `Build rocky:9`
  succeeded, and `report-build-failures` skipped (branch, not master,
  and publish off). A glued argument would have failed the debian:13
  leg, so this is the behavioural proof the lint checks cannot give.
* **A follow-up added the missing signal** (shakenfist/images#43).
  `tools/test-build-dispatch.sh` stubs `build()` and drives the dispatch
  table with every label, checking the shape of each call. The gap the
  bullet above records -- that nothing exercised those call sites -- is
  now closed for all 34 sites, not only the two `5b` built. It is
  mutation-checked against the glued space, a copy-pasted output
  directory, and a dropped agent argument.

### Phase 6. A pre-push audit runbook

Status: Complete
Effort: high. Model: opus for 6a, which writes the runbook; sonnet
for 6b and 6c, which are mechanical. Review effort: high -- a runbook
that asks the wrong questions is a check that passes while the defect
ships, and nothing downstream catches that. Planned 2026-11-28.
Merged: a2fdcb6 (#61), on 2026-12-04, after fourteen rounds of
review. The runbook landed at 2,899 lines; `AGENTS.md` and
`PLAN-TEMPLATE.md`'s local note carry the pointers to it.
Depends on: Phase 5, landed. Phases 7 and 8 both read what this
phase writes -- 7 tests its wave-1 commands, 8 runs them -- so both
wait on this.

Write `PUSH-AUDIT.md` for this repository, so that Phase 8 runs a
runbook rather than invoking the shared block's carve-out.

The carve-out would be honest: a repository with no runbook still
carries the phase, says the runbook is absent, and records what it
did instead. But this repository publishes the guest and runner base
images the fleet boots, and what its one audit actually found --
seven findings, every one in a path that reports a failure rather
than one that causes it, and every one failing quiet -- is what a
runbook asks about and a five-item checklist floor does not.
shakenfist/development#232 is the open proposal for this file and
states the blast radius: an image published under a name it does not
match, or publishing stopping without anyone noticing. That is the
better outcome `PLAN-TEMPLATE.md` names, and it falls to this plan
because this plan is what established that the repository needs one.

Per this repository's convention (see `docs/plans/index.md`), this
phase is a section of the master plan rather than a separate file.
Phase 2 is the single exception, because it was large and spanned
33fl; this phase is neither.

#### Scope

In scope:

* `PUSH-AUDIT.md` at the repository root: how to use it, the
  `AUDIT_RANGE` rules, a wave of mechanical checks, a wave of
  sub-agent review briefs, and a management-session checklist.
* The ten shared blocks the fleet's `push-audit` criterion requires,
  embedded verbatim at their current canonical versions.
* One line in `AGENTS.md` naming the file and saying when to run it.
  That is the surface the criterion checks, and it is what the fleet
  found missing when the runbook went untriggered for months.
* `PLAN-TEMPLATE.md`'s local note, which currently tells the next
  plan author that there is no runbook here. The note asks for this
  itself; see the survey.

Out of scope:

* **Running the audit.** That is Phase 8, and the split is the point:
  this phase's own diff then sits inside the range Phase 8 reads. A
  runbook that exempts its own landing is the first thing it should
  have caught.
* **Fixing anything the briefs would find.** Phase 8's findings pull
  request carries that, per the shared block.
* **Widening `REPO_OVERRIDES['images']` beyond `eol-distro`.** That
  is shakenfist/development's decision 6.5 and cannot be settled
  here. D7 states what it costs.
* **Runbooks for shakenfist/private-ci and Mach33Labs/33fl**, the
  other two thirds of development#232. Each wants its own blast
  radius, and borrowing is what the block forbids.
* **Any change to `build.sh`, `elements/`, `tools/` or the
  workflows.** This phase adds one document and edits two others; no
  executable line of this repository changes.

#### What the survey found

Surveyed 2026-11-28 against `origin/develop` at 4444246.

* **The default branch is `develop`, and finding that out was the
  survey's first result.** Phase 5's deferred `master` versus
  `develop` item landed on 2026-11-13 as d927bd5 (#53), and `master`
  is gone from the remote entirely. A clone that had not pruned still
  answered to `origin/master`, ten commits behind, with `origin/HEAD`
  pointing at it -- so an unpruned clone reads as a repository whose
  default branch is `master` and whose plan is four pull requests less
  far along than it is. Recorded under Phase 5's *Deferred*, where the
  item lives. Every range in Phase 8 reads against `origin/develop`.
* **Phase 5's own record was three things short**, closed out in this
  phase's first commit: the `Merged` cell named only a75db0b (#20),
  the consistency work that landed most of the phase, and not
  4151831 (#42) or 77d8e76 (#43), which are what the phase actually
  planned and shipped; its five definition-of-done items were
  unticked although its execution notes said all of them passed; and
  Phase 3's six items were unticked too, from a close-out that set
  the status and the merge commit and stopped there. All eleven were
  re-checked against the tree rather than taken from the prose:
  `shellcheck -x build.sh` reports nothing under the pinned 0.11.0.1,
  the hook's `files:` is `^(tools/.*|build\.sh)$`, both
  `# shellcheck disable` lines carry a reason, `tools/run-tests.sh`
  passes, `image-build.yml` has no `push`, `pull_request` or
  `schedule` trigger, and `issues: write` appears once, on the
  reporting job. **Corrected 2026-11-28 by 6a:** this bullet first
  said the suite "passes 24 tests". It is ten suites and 190 checks;
  24 is `tools/test-verify-release.sh`'s own count, which is the last
  line the run prints, and reading the tail of the output as the
  total is how it got in. `tools/run-tests.sh` is also not a
  pre-commit hook -- `ci.yml` runs it as a job of its own -- so a
  clean `pre-commit` says nothing about it.
* **`PUSH-AUDIT.md` does not exist here**, which is the one claim
  Phase 8's section made about this file and it holds.
* **The criterion is a written specification, not a matter of
  taste.** `shakenfist/development/docs/audits/push-audit.md` says
  the file must be named `PUSH-AUDIT.md`, must embed ten named shared
  blocks verbatim and at their current versions, and must be
  referenced from `AGENTS.md`. `PUSH_AUDIT_BLOCKS` in
  `scripts/audit/checks/plans.py:259` is the list. Nine are at v1;
  `source-file-size` is at v2, and `shakenfist/actions` still carries
  v1 -- so copying a sibling's embedded block is how a repository
  acquires a stale one.
* **Nothing will audit this file once it exists.** `images` is scoped
  to `only_checks: ['eol-distro']`
  (`scripts/audit/repo.py:143`), so the `push-audit` criterion does
  not read it, and block drift here will not be reported on a
  schedule. See D7.
* **The sibling runbooks are 690 to 820 lines and share a shape**
  (`development`, `instar`, `ryll`, `shakenfist`, `actions`): a
  how-to-use preamble, one `AUDIT_RANGE` variable, wave 1 mechanical,
  wave 2 as four independent sub-agents, then a management checklist.
  One carries a live defect worth not inheriting:
  development#309 records that `git diff "${AUDIT_RANGE}" -- '<glob>'
  --name-only` reads the flag as a pathspec and prints the whole
  patch, because everything after `--` is a path.
* **`build.sh` is 1179 lines**, which puts it inside
  `source-file-size` v2's range where growth is itself raisable, and
  this repository has not adopted `templates/source-size-ratchet/`,
  so the auditor applies that by hand. The repository's only other
  code is 3,171 lines of shell under `tools/`, 2,262 of them tests,
  and inline `python3` in `build.sh`, `tools/image-matrix.sh` and
  `tools/build-failure-issue.sh` -- which is what
  `python-version-discipline` has to bite on here, there being no
  Python files at all.
* **`PLAN-TEMPLATE.md`'s local note asks to be removed by this
  phase.** The paragraph after the shared block, at
  `PLAN-TEMPLATE.md:258-266`, tells every future plan author in this
  repository that there is no `PUSH-AUDIT.md` and that the final phase
  must therefore invoke the carve-out -- and ends "Creating
  `PUSH-AUDIT.md` is itself a candidate phase for the plan that
  removes this paragraph". So the note is part of this phase's diff,
  not a follow-up: the moment the runbook lands, that note sends the
  next planner to a carve-out they should not use. It is outside the
  shared block's markers, so rewriting it does not touch canonical
  wording. The sentence that stays is the list of three failure modes,
  which is where D3 comes from.
* **Phase 8's range list was stale and its status was wrong**, both
  corrected in its own section as part of the planning commit: it
  named three landings and "every Phase 2, 3 and 5 landing", missing
  five, and it cut at #14 when 3423343 (#12) landed a week before the
  interim run without being in it.

Nothing else the Phase 8 section claims turned out to be false: the
2026-10-08 interim run did cover #5, #6, #7, #8, #9 and #14
(`shakenfist/development/docs/plans/PLAN-image-supply-chain.md:395-402`),
#15 and #16 are closed, and the 60-day scheduled-workflow disable is
recorded both under *Future work* and in a comment on the cron in
`image-freshness.yml:25-30`.

#### Decisions

**D1. Write the runbook rather than invoking the carve-out.** The
reasoning is above. The operator chose this on 2026-11-28 over the
two alternatives: one phase that writes the runbook and runs the
audit, and no runbook at all.

**D2. The runbook is written for this repository, not adapted from a
sibling.** The structure is copied -- two waves, one `AUDIT_RANGE`,
four wave-2 agents, a management checklist -- because it is a shape
that works and a reader who knows one knows them all. Every brief is
written fresh. `development`'s is written for a repository whose
defects break sixteen others quietly; this one is for a repository
that publishes a 166GB site the fleet boots from, where the defect
that matters is an image under a name it does not match and the
failure mode that matters is silence.

**D3. Three repository-specific question sets, named from defects
that actually happened here.** A release codename paired with an
element for a different release (three images built from bullseye
while naming `debian-12-extras`, for two years). A variable exported
before the value it interpolates is assigned (the `LOKI_URL` shape,
#8 and #22). A `sudo` invocation that assumes an environment
variable survives into it (#22). These are in the shared block's
local note already; the runbook turns each into a check with a
command.

**D4. `AUDIT_RANGE`, defaulting to `origin/develop...HEAD`, and a
`git fetch origin` before anything.** As the siblings do, and for the
reason `development`'s preamble gives: `origin/develop` is itself a
cached ref, so a stale clone widens the audit silently. Flags go
before `--`, never after it, per development#309.

**D5. Ten blocks, verbatim, copied from a named sha of
shakenfist/development.** Not retyped, not re-wrapped, not
summarised, and not copied from another repository's runbook. The
plan records the sha so a later reader can tell a drifted block from
a block that was current when it was embedded.

**D6. The runbook lives at the repository root, not in `docs/`.**
This repository's standing preference is that documentation goes in
`docs/`. The criterion checks for a root-level `PUSH-AUDIT.md` by
name and every repository in the fleet has it there, so moving it
would fail the check it exists to satisfy. `AGENTS.md` carries the
pointer, which is the discoverability the criterion actually tests.

**D7. Do not widen the audit scope, and say so where it will be
found.** Creating this file makes `push-audit` and
`plan-history-in-source` non-vacuous for `images`, but
`only_checks: ['eol-distro']` means neither is read. The honest
consequence is that this runbook's blocks can go stale without
anybody being told, and the only thing that will notice is the next
push audit using it. So 6d comments on development#232 with what
landed, rather than closing it: the issue covers three repositories
and its scope question is the other half of the same decision.

**D8. One line in `AGENTS.md`, saying when to run it.** The criterion
is deliberately shallow and looks only for the filename, which is
how eight repositories came to mention a runbook while one said when
to use it. A filename alone passes the check and does not make the
runbook run.

#### Step plan

PR E is this repository alone: 6a, 6b and 6c are one commit each,
in sequence because all three write the same worktree.

| Step | Effort | Model | Isolation | Brief for sub-agent |
|------|--------|-------|-----------|---------------------|
| 6a | high | opus | none | **Write `PUSH-AUDIT.md`: the prose, the wave 1 commands and the wave 2 briefs. Leave the ten shared blocks for 6b**, marking each with a one-line placeholder naming the block and the section it belongs in. Read first: `shakenfist/development/docs/audits/push-audit.md` (the specification), `shakenfist/development/PUSH-AUDIT.md` and `shakenfist/instar/PUSH-AUDIT.md` (the shape, not the content), the `plan-push-audit-phase` block in this repository's `PLAN-TEMPLATE.md:165-256`, with the local note that follows it to :268, and this repository: `build.sh` (1179 lines, the whole build system), `tools/` (seven tools and ten test scripts, driven by `tools/run-tests.sh`), `.github/workflows/image-build.yml` (conductor-dispatched, `environment: images-publish` on `develop`, publishes to the site) and `image-freshness.yml` (GitHub `schedule`, files issues), `.pre-commit-config.yaml` (shellcheck pinned at 0.11.0.1 over `tools/` and `build.sh`, actionlint, skillsaw, whitespace, check-yaml), `docs/nightly-build.md` and `AGENTS.md`. Structure: a how-to-use preamble that states this repository's blast radius in its own words (D2) and the `AUDIT_RANGE` rules (D4 -- `git fetch origin` first, default `origin/develop...HEAD`, a landed phase sets `<sha>^1..<sha>`, a direct landing sets `<first>^..<last>` **with the caret**); wave 1, every command runnable as written, with `--name-only` and every other flag **before** `--` (development#309); wave 2 as four independent sub-agent briefs (code quality, test review, documentation review, security review); a management-session checklist. Wave 1 must include, each with a comment saying what it is for: `pre-commit run --all-files` and `tools/run-tests.sh`; the pinned `shellcheck -x build.sh`; a new `# shellcheck disable` with no reason comment on the line above; the three D3 shapes -- a `build <output> <release>` dispatch line whose release does not match the extras element it is paired with, an `export` whose value interpolates a variable assigned later, and a `sudo` that assumes an environment variable survives; a trigger added to `image-build.yml` (`push`, `pull_request`, `pull_request_target` or `schedule` are forbidden by that file's header); `issues:` granted anywhere but the reporting job; `set -x` anywhere near `tools/publish-credentials.sh` or the secrets it writes; a private hostname or IP address entering the diff, **because this repository is public and #15 was exactly that**; touched files over 800 lines, with `build.sh` already at 1179 (`source-file-size` v2, applied by hand because this repository has not adopted the ratchet); and TODO/FIXME/HACK plus any new suppression. Wave 2's briefs are yours to write and are the judgement of this step: the code-quality brief carries `comment-proportion`, `source-file-size` and `plan-references-in-code`; the test brief carries `functional-test-coverage` and must name the lesson of #42 and #43 -- `shellcheck`, `bash -n` and the test suite all passed while 32 of `build.sh`'s 34 dispatch sites were exercised by nothing, so a change whose static checks are green has proved less than it looks; the documentation brief carries `readme-discipline`, `llm-doc-discipline`, `diagram-discipline` and `plan-phase-references`, and must say that `AGENTS.md` is 21 lines and `ARCHITECTURE.md` 78, so a diff that grows either is a finding until argued; the security brief carries `path-traversal-review` and `python-version-discipline`, and must say that this repository has no Python files, only inline `python3` in `build.sh`, `tools/image-matrix.sh` and `tools/build-failure-issue.sh`, so the block bites on those or is recorded as not applying. Add a question no sibling asks: **does a broken change publish nothing, or publish something wrong?** -- naming the stale-`temp.qcow2`-under-a-later-label finding from #22 as the shape, and the retention arithmetic that keeps the seven newest builds per image as the thing a wrong answer eats. Every wave-1 command must be run as written and its output reported, including the ones that find nothing. Verify: `pre-commit run --all-files`. Commit subject: `Write a pre-push audit runbook.` |
| 6b | medium | sonnet | none | **Embed the ten required shared blocks verbatim** at the placeholders 6a left. Copy each from `shakenfist/development/templates/shared-blocks/<name>.md` in a checkout whose `git rev-parse HEAD` you record in the commit message (D5). The ten, in `PUSH_AUDIT_BLOCKS` order: `readme-discipline` v1, `llm-doc-discipline` v1, `diagram-discipline` v1, `comment-proportion` v1, `source-file-size` **v2**, `plan-references-in-code` v1, `plan-phase-references` v1, `path-traversal-review` v1, `python-version-discipline` v1, `functional-test-coverage` v1. Each canonical file already contains its own `<!-- shared-block: <name> v<N> -->` opening and `<!-- shared-block-end -->` closing marker, so the file's whole contents are the block: copy it byte for byte, do not re-wrap it to this file's margin, do not edit a word of it, and do not copy it from another repository's runbook -- `shakenfist/actions` carries `source-file-size` v1 and copying from there is how you acquire a stale block. Place each in the section 6a marked for it: the four documentation blocks in the documentation-review brief, `comment-proportion`, `source-file-size` and `plan-references-in-code` in the code-quality brief, `path-traversal-review` and `python-version-discipline` in the security brief, `functional-test-coverage` in the test brief. Each begin marker pairs with the first end marker after it, so no block may be nested inside another or left unclosed. Verify, and put the output in the commit message: for each of the ten, `awk '/^<!-- shared-block: <name> v/,/^<!-- shared-block-end -->/' PUSH-AUDIT.md` diffed against the canonical file is empty; `grep -c 'shared-block:' PUSH-AUDIT.md` is 10; no placeholder from 6a remains. Then `pre-commit run --all-files`, which includes the whitespace hooks -- if a hook wants to change a line inside an embedded block, stop and report rather than letting it, because the block must stay verbatim. Commit subject: `Embed the required shared blocks.` |
| 6c | medium | sonnet | none | **Point `AGENTS.md` at the runbook, and retire `PLAN-TEMPLATE.md`'s "there is no `PUSH-AUDIT.md`" note.** First the `AGENTS.md` reference, and say when to run it (D8). `AGENTS.md` is 21 lines and is loaded into every session, so this is one or two lines, in the *Where to look* list or just above it: name `PUSH-AUDIT.md`, say it is the checks to run before pushing a branch, and say that a plan's push-audit phase runs it over the plan's whole accumulated diff. Do not summarise the runbook; the file is the content and `AGENTS.md` is the pointer. Then rewrite the local note at `PLAN-TEMPLATE.md:258-266` -- the paragraph beginning "**In this repository.**", which sits *after* `<!-- shared-block-end -->` and is this repository's own prose, not canonical wording: **do not touch anything between the block markers.** It currently says there is no `PUSH-AUDIT.md`, that the final phase must say the runbook is absent and what it did instead, and that creating one "is itself a candidate phase for the plan that removes this paragraph". Replace it with a note that the runbook exists, that a push-audit phase runs it, and -- keeping the sentence that still earns its place -- that the three failure modes this repository actually has are the questions the runbook asks about and the ones a plan should check its own phases against: a hardcoded release codename that does not match the element it is paired with, a variable exported before the value it depends on is assigned, and a `sudo` call that assumes an environment variable survives into it. Keep the sentence after it about the default branch being `develop`. Then check the other three and change nothing without a reason you can state: `ARCHITECTURE.md` describes the build pipeline and the element system, and this phase changes neither, so it should not be touched; `README.md` is a pitch and gains no feature and no documentation link; `docs/` gains nothing, per D6. Verify: `grep -n 'PUSH-AUDIT' AGENTS.md` prints the reference, `wc -l AGENTS.md` is 23 or less, `grep -n 'There is no `PUSH-AUDIT.md`' PLAN-TEMPLATE.md` prints nothing, `diff <(git show origin/develop:PLAN-TEMPLATE.md | sed -n '165,256p') <(sed -n '/shared-block: plan-push-audit-phase/,/shared-block-end/p' PLAN-TEMPLATE.md)` is empty, `git diff --name-only` names exactly `AGENTS.md` and `PLAN-TEMPLATE.md`, and `pre-commit run --all-files` passes. Commit subject: `Point the repository at its push audit runbook.` |
| 6d | -- | -- | management session | **Verify against the criterion, then stop.** (1) From a `shakenfist/development` checkout, run the `push-audit` criterion against this worktree directly -- `audit-check.py --repo-name images` will not do it, because `only_checks: ['eol-distro']` drops every other check, so instantiate the check: `PushAudit().run(repo)` from `scripts/audit/checks/plans.py` with a `Repo` pointing at the worktree. Record the verdict and, if it is not a pass, what it says. (2) Re-run the ten extraction diffs from 6b against the canonical files, so the verdict rests on something read twice. (3) With the operator's go-ahead to push and open PR E: push, and when it has merged, comment on shakenfist/development#232 saying that `images` now has a runbook, what its blast radius section says, and that `only_checks` still excludes the `push-audit` criterion so nothing audits it (D7). **Do not close #232** -- it covers three repositories and two are untouched. **Never write a bot trigger phrase in any issue or comment body**: the match is a substring anywhere in the body, backticks included, and two of them start workflows that push commits -- grep the body for `retest`, `re-review` and `recheck` before posting and again afterwards. (4) Record the outcome under an *Execution notes* heading here. Then stop; merging PR E stays with the operator, and Phase 8 is planned separately. |

#### Risks and mitigations

**R1. The runbook asks a sibling's questions rather than this
repository's.** The failure is invisible: the audit runs, reports
clean, and never looked at the thing that breaks here. *Mitigation:*
D2 and D3 name what the questions must come from -- three defects
this repository actually had -- and the back brief gates the section
inventory before 6a writes 700 lines. *Who checks:* the operator at
the back brief, and the management session reviewing 6a's diff
against the three D3 shapes.

**R2. A block is embedded stale or re-wrapped.** The hooks in
`.pre-commit-config.yaml` rewrite trailing whitespace and end-of-file
newlines, and a block that has been touched by one of them is drifted
even though it reads identically. *Mitigation:* 6b's per-block
extraction diff, repeated in 6d, and the instruction to stop rather
than let a hook edit inside a block. *Who checks:* 6b reports the ten
diffs in its commit message, 6d runs them again.

**R3. The runbook ships commands that do not run.** A wave-1 check
that is wrong is worse than one that is missing: it reports clean.
development#309 is a live example in the fleet -- a flag after `--`
read as a pathspec, printing 278 lines of patch where a file list was
intended. *Mitigation:* 6a runs every wave-1 command as written, over
a real range, and reports the output including the empty ones; the
definition of done repeats that over one of Phase 8's own ranges.
*Who checks:* the management session, against 6a's reported output.

**R4. The phase grows into Phase 8.** Writing a check invites running
it, and running it invites fixing what it finds. *Mitigation:* the
Scope section says what is out, and the verification below is
satisfiable without auditing anything: 6a's commands are run over one
range to prove they execute, not to produce findings. A finding
noticed in passing is recorded in Phase 8's section, not fixed here.
*Who checks:* the management session at each commit.

**R5. Nothing keeps the runbook current.** D7's consequence: the
blocks can go stale unobserved. *Mitigation:* none available in this
repository -- the scope decision is shakenfist/development's. What
this phase does instead is 6d's comment on #232, so the gap is
written down where the decision gets made rather than discovered by
the next auditor. *Who checks:* nobody, which is the honest answer
and is why it is recorded.

#### Verification and definition of done

Each item is something to run.

- [x] `PUSH-AUDIT.md` exists at the repository root and is the only
      pre-push audit file: `git ls-files | grep -ci 'push.audit'` is
      1. (This item first said `ls PUSH-TEMPLATE.md` fails, which
      named a file nothing had proposed and so could not fail.)
- [x] For each of the ten blocks in `PUSH_AUDIT_BLOCKS`, the span
      between its markers in `PUSH-AUDIT.md` diffs empty against
      `templates/shared-blocks/<name>.md` in the recorded
      `shakenfist/development` checkout, and `source-file-size` is
      the v2 marker.
- [x] `grep -c 'shared-block:' PUSH-AUDIT.md` is 10 and
      `grep -c 'shared-block-end' PUSH-AUDIT.md` is 10.
- [x] `PushAudit().run()` against this worktree reports a pass, with
      its output recorded in the execution notes.
- [x] `grep -n 'PUSH-AUDIT' AGENTS.md` prints the reference, and
      `AGENTS.md` is 23 lines or fewer.
- [x] `PLAN-TEMPLATE.md` no longer says there is no `PUSH-AUDIT.md`
      here, and its `plan-push-audit-phase` block is byte for byte
      what `origin/develop` carries -- only the local note after the
      end marker changed.
- [x] `grep -n ' -- .*--name-only\| -- .*--stat' PUSH-AUDIT.md`
      prints nothing: no flag sits after a `--`.
- [x] `grep -c 'origin/master\|refs/heads/master' PUSH-AUDIT.md` is
      0, and the `AUDIT_RANGE` default names `origin/develop`.
- [x] Every wave-1 command runs as written against
      `AUDIT_RANGE=4151831^1..4151831` -- Phase 5's landing, chosen
      because it is the one that touched `build.sh` and the hook
      config (it touched this plan file too, which the first draft of
      this item wrongly said it did not) -- with its output recorded,
      including the commands that find nothing.
- [x] `pre-commit run --all-files` and `tools/run-tests.sh` pass.
- [x] `git diff --name-only origin/develop...HEAD` names exactly
      `PUSH-AUDIT.md`, `AGENTS.md`, `PLAN-TEMPLATE.md` and
      `docs/plans/PLAN-image-build-modernisation.md`.
- [ ] A comment on shakenfist/development#232 records what landed and
      that `only_checks` still excludes the criterion; #232 is still
      open.

#### Back brief

Before executing, back brief the operator. One gate, because 6a is
cheap to propose and expensive to redo:

* **Before 6a writes anything,** put up the section inventory -- the
  wave-1 check list and the four wave-2 brief titles, one line each
  -- and the sentence stating this repository's blast radius, and get
  agreement. A 700-line runbook whose questions are wrong is a
  rewrite, not an edit.
* Confirm D6 (the file at the root rather than in `docs/`, against
  the repository's usual preference) and D7 (creating a runbook that
  nothing will audit, and commenting on #232 rather than closing it).

#### Execution notes

**2026-11-28 (AEDT), back brief.** The operator approved the section
inventory before 6a wrote anything, as the back brief requires: the
eighteen wave-1 checks and the four wave-2 brief titles as put up, and
the blast-radius sentence. He also confirmed D6, keeping
`PUSH-AUDIT.md` at the repository root against this repository's usual
preference for `docs/`, because the criterion checks for that name
there; and D7, that 6d comments on shakenfist/development#232 and does
not also propose widening `REPO_OVERRIDES['images']`, which stays that
repository's decision.

**The runbook's own secret scan found the runbook, 2026-11-28.**
Reproducing 6a's wave-1 check 13 after 6a, 6b and 6c had been
committed reported one leak: `PUSH-AUDIT.md` itself, at the positive
control, which wrote a literal `AKIA` followed by sixteen characters
into a file in order to prove the scanner was not a no-op. 6a's own
run of the same check had been clean because the file was not
committed yet, so the check only became wrong at the moment the work
landed -- and `gitleaks.yml` runs on every push, so the pull request
would have failed its own secret scan, in a repository that also has
secret-scanning push protection enabled.

The control now assembles the key from two halves in the `printf`,
with a comment saying why, so the file that gets scanned still holds
a real detectable key while this repository's does not. Verified both
ways: the assembled control still reports one leak, and the rule no
longer matches anything in `PUSH-AUDIT.md`. Because the literal was
in 6a's commit and the scan reads history reachable from `HEAD`, the
four commits were rebuilt on `origin/develop` with the fix folded
into 6a's rather than added on top; the tree is otherwise identical
to what was reviewed, and the history now scans clean at 155 commits.

It is worth recording as more than housekeeping. The defect is the
class the runbook exists to catch -- a check that reports clean for a
reason unrelated to the thing it checks -- and it was found by the
rule that every wave-1 command is run and its output read, including
the ones expected to find nothing. A check nobody had watched succeed
would have shipped it.

**6a corrected two claims this plan made.** Both are fixed above where
they were written, rather than only here: the test suite's size, and
which files Phase 5's landing touched. The first is the more useful
mistake -- it came from reading the last line of `run-tests.sh`'s
output as its total, which is exactly the shape of unobserved check
the runbook's "every command's output is reported" rule exists to
catch.

**2026-11-28 (AEDT), the first review round on PR E** raised seven
`fix`, two `document` and six `consider` items, and six of the seven
fixes were wave-1 checks that reported clean on input they should have
flagged. The fixes were proved with a scratch commit planting the
shapes the review described, run through the runbook before and
after: the old runbook caught none of the nine new shapes and the new
one caught all of them. The 2a and check 15 patterns, which wave 1
does not run over a commit, were proved by piping planted lines
through them.

* Check 9 reads the trigger set as YAML instead of grepping for block
  keys, so `on: [push, workflow_dispatch]` and the one-line forms
  report `FORBIDDEN`. PyYAML joins shellcheck in the setup venv.
* Checks 8, 12 and 18, and 2a's plan-reference grep, had a
  `^\+.*(^|x)` or `^\+[^+].*` prefix that cannot match a token at
  the start of an added line, so a column-zero `sudo`, private
  address, `keepers=` or `Phase 6` went unreported. The review named
  checks 8 and 12. 18 and 2a were found by searching the file for the
  same prefix, as was check 15's `[^+]`, which dropped any added line
  starting with a plus.
* Check 8 also lists every upper-case name `build.sh` reads and never
  assigns, plus any name assigned from itself, so a variable outside
  the `SF_IMAGES_` convention shows up.
* Check 4 picks shell files by shebang rather than by path and names
  what it skips, so `bash -n` no longer reads `package-installs.yaml`.
* Check 7 skips heredoc bodies and comment lines, and reports a
  heredoc that never closes rather than silently skipping the rest of
  the file. Check 6 clears its label after each pair and reports a
  build call with no `output=` of its own as `UNPAIRED`.
* Checks 6 and 7 gained positive controls like check 13's, each
  planting the defect it exists for. Check 10 names the top-level
  section a grant sits in. The two `mktemp` calls are guarded with
  `${var:?}`.
* 2a's embedded command carries a `<RANGE>` placeholder rather than
  the expansion, so a brief handed over unsubstituted fails at the
  shell.

One `consider` item was declined on evidence. It said the gitleaks
container fallback runs as root and so hits git's dubious-ownership
guard. The `v8.16.0` image runs as uid 1000 (`gitleaks`), and its
global git config sets `safe.directory=*`. Run as written over this
worktree, it scanned 156 commits.

The runbook grew from 1,282 lines to 1,405 in this round (to 1,492 in
the second, 1,512 in the third, where its size is argued, 1,788 in the
fifth and 1,946 in the sixth), against
the ~700 that 6a's brief expected and the siblings' 690 to 820. The
round's growth is the controls and the comments saying what each check
skips and why. The original excess is mostly wave 2's briefs and the
ten embedded blocks, which are 270 lines on their own. That is
recorded here rather than cut, because the comments are what tell a
later reader which of a check's blind spots were chosen.

**Wave 1, run as written over `AUDIT_RANGE=4151831^1..4151831`** (Phase
5's landing). Re-run in full in the **sixth** round, on the final tree.
The fourth round's table was the first such run, but the fifth round
then changed three of the checks it was evidence for -- check 6's key
ordering and `UNVERSIONED`, check 9's diff grep, check 12's exclusion
-- and the sixth round changed five more, so a ticked
"every wave-1 command runs as written" was standing on commands that
did not exist when it ran. The table below is the sixth-round run and
nothing else: the commands were extracted from the shipped fenced
blocks rather than retyped, run in order in one shell, and the whole
run captured to a log.

This host has no packaged gitleaks, so check 13 ran the pinned
`v8.16.0` container through a shim. The shim mounts only the
repository and the git common directory, so the **inline** control --
whose planted key lives in a `mktemp -d` outside both -- cannot run
under it, and fails with `no such file or directory`. That is a
property of running the fallback at all, not of this host, and it is
the sixth round's second finding: the documented container fallback
had no control of its own, so a host with no `gitleaks` had no way to
tell the scanner's silence from its absence. The fallback block now
carries the control with the extra mount it needs, and run as written
it reports 161 commits and no leaks from the scan and one leak from
the control.

This table records that one run, at that one commit, and is not a
baseline to match: checks 2, 10 and 11 have been rewritten since, so
their rows below are output their commands no longer produce at all.
The tenth round's notes carry what wave 1 prints today, and every
figure the runbook gates on is derived at run time either way.

| Check | Output |
|---|---|
| setup | `AUDIT_RANGE=4151831^1..4151831`, 3 files changed, 282 insertions, 104 deletions, 3 files |
| 1 | all eight pre-commit hooks passed |
| 2 | `All suites passed.`, `run-tests.sh exit: 0`, and the awk's `10 suites: 190 passed, 0 failed` |
| 3 | nothing: no shellcheck finding on `build.sh`, no `tools/` script touched |
| 4 | `build.sh` parses; `.pre-commit-config.yaml` named as having no shell shebang. The plans and `diskimage-builder-patches` are excluded, and this range touches neither |
| 5 | both new disables, each with its reason on the line above |
| 6 | 34 rows, and "every release pairs with one label version, and with one extras element per distro". The control printed `UNPAIRED` at line 5, `MULTIPLE` at line 7, `UNVERSIONED` at line 15, then `MISMATCH: release bullseye pairs with label versions 11 and 12` and `MISMATCH: distro debian release bullseye pairs with extras elements debian-old-extras and debian-12-extras` -- both in the order the file showed the keys -- and nothing for release 9 or for trixie. The `MULTIPLE` line got no row; the second `debian:13` block did |
| 7 | nothing for `build.sh`; the control reported `BAR` at lines 1 and 2 and nothing else -- no `late`, `patch` or `sneak` |
| 8 | the convention grep: `RSYNC_RSH` and the three `SF_IMAGES_` names. The inventory: those three plus `BASH_COMMAND`, `LINENO` and `PIPESTATUS`. The self-assignment grep: `build.sh:241`. The sudo inventory: nine lines. The diff grep: nothing |
| 9 | the trigger inventory, one line for each of the nine workflows, exit 0; and no added trigger lines |
| 10 | `.github/workflows/image-build.yml line 190: jobs, job report-build-failures: issues: write`, and no added grants |
| 11 | the two comments, plus `build.sh:708` and `733` -- the one legitimate pair, which is the new baseline. No added lines |
| 12 | nothing from either pattern. The third command printed `NO PATTERN FILE`: this host has no `~/.sf-audit-private-names` yet, which is the recorded gap rather than a pass |
| 13 | `false` for `--is-shallow-repository`, 162 non-merge commits, `v8.16.0`, 161 commits scanned, no leaks. 162 less this repository's one empty root commit is 161, which is the arithmetic the check's comment now records. The inline control could not run under the shim, for the reason above; the fallback block's own control reported one leak |
| 14 | `build.sh`, 1179. The plans and the carried patches are excluded, and this range does not touch `PUSH-AUDIT.md` |
| 15 | ten dispatch lines, all `build "${output}"` calls |
| 16 | no markers; the two new shellcheck disables |
| 17 | nothing: this landing touched only this plan among the docs |
| 18 | nothing |

Blocks ending in a grep with no hits, and the two controls, exit
non-zero by design; checks 6, 7 and 9 now do so on a finding as well,
which the exit condition says in as many words.

`PushAudit().run()`, run from a shakenfist/development checkout at
a075d04 against this worktree, returned `pass`: "PUSH-AUDIT.md
carries current shared blocks and is referenced from AGENTS.md". The
ten extraction diffs are empty against both c605ae1 and
shakenfist/development's `main` at d302dd7. The comment on
development#232 is still to do, after the merge, as 6d says.

**2026-11-28 (AEDT), the second review round on PR E** raised four
`fix`, two `document` and eight `consider` items, down from seven
`fix`. All four fixes and both documentation items were taken:

* Wave 1 now records the range and its totals before check 1, and the
  exit condition requires them to be non-zero. That is the wave 2
  "state your totals" control, which wave 1 lacked, although eight of
  its checks print nothing both on a pass and on an empty range.
* The shellcheck version is read from `.pre-commit-config.yaml` rather
  than restated, because renovate bumps the hook's rev there and
  cannot see the runbook.
* Check 12 matches host-shaped names only. `sfyow` is named
  deliberately in four files and a patch carries its author's
  `stillhq.com` address, so the bare tokens fired on every change to
  `docs/nightly-build.md`.
* Check 7's file loop uses `-z` and `read -d ''` like checks 3 and 4.
  It was the only unquoted `$(git diff ...)` in the file.
* The "today" baselines carry the date and commit they were measured
  at, and the range rules say how to split a many-merge audit: checks
  that read the tip run once, and diff greps and wave 2 run per merge.

Six `consider` items were one-liners and were taken: check 9 exits
non-zero on a forbidden or missing trigger set, check 13 records the
gitleaks version, the container fallback mounts read-only and is
pinned by digest, a check 6 `MISMATCH` is a question with a stated
way to record an exception, the venv is removed at the end, and
`AGENTS.md`'s push-audit sentence is its own paragraph, still within
23 lines. A regression test for the wave-1 commands is recorded under
future work rather than built here, because it is a `tools/` change and
this phase does not touch `tools/`. Splitting the wave 2 briefs into a
sibling file was declined, for the reasons recorded after the first
round.

Each change was proved by running the shipped command over planted
input, with the round-one runbook as the control: twenty cases pass
against the new file and twelve of them fail against the old one. The
eight that pass against both are the cases where both versions
should agree: the host-shaped names that must still be reported, a
clean trigger set, a missing hook rev, and the container scan, which
still read 157 commits with read-only mounts.

**2026-11-29 (AEDT), the third review round on PR E** raised three
`fix`, three `document` and seven `consider` items, down from four
`fix`. All six `fix` and `document` items were taken:

* Check 8's sudo inventory reads every text file outside `.git`, the
  plans and the runbook, rather than three extensions, so the
  extensionless element hooks and `*.yaml` are in it. It still prints
  the same nine lines today: no hook calls `sudo`.
* Check 2 sums the suites' counts and prints the total, because the
  runner prints none and the last count on screen is one suite's --
  the misreading this plan already records once. The exit condition
  asks for 190 or an explained fall.
* Check 14 measures touched Markdown outside `docs/plans`, so the
  runbook is measured by its own check. Check 5 accepts a reason
  after the directive, which is `tools/`'s form, as well as on the
  line above. The empty-range comment names the class of check
  rather than a partial list.

Three `consider` items were taken: check 6 reports a dispatch line
naming two extras elements as `MULTIPLE`, with a case in its control;
check 1 warns that the whitespace hooks rewrite files; and `build.sh`'s
length is stated in check 14 only, the preamble and 2a pointing at
it. Declined: promoting the wave-1 regression test from future work
to a phase (a planning decision, recorded below); positive controls
for checks 8, 12 and 18 (that test is their home, and inline they
grow a file already past its size threshold); a wave-1 check for
removed and renamed interfaces (a new check, not a defect); and
reading the element hooks in check 7 (its awk is calibrated on
`build.sh`'s shapes, and widening it is a new check's worth of
controls).

**`PUSH-AUDIT.md` is 1,719 lines and stays whole.** The figure is the
third round's and has been overtaken twice since -- 1,788 after the
fifth round, 1,946 after the sixth -- but the argument is unchanged
and is recorded here as the round made it. That crosses the
1,500 that its own `source-file-size` block says needs a stated
reason, and this is the reason. The fourth round moved this statement
into the runbook's own "How to use this runbook", because check 14
sends a reader there to find it and only the plan had it. The ten
embedded blocks are about 270 lines and have to be in this file for
the fleet criterion to read them; the eleventh round found that this
sentence read as though wave 2's briefs were inside that figure
rather than several times it, and the runbook's copy of the argument
now gives no apportionment at all. The rest is wave 1, whose
comments say which blind spots each check chose; the block itself
forbids reducing length by deleting those. The seam a split would
follow is wave 1's commands, which belong in an executable script
-- the regression test under future work extracts them anyway --
and moving them is a `tools/` change this phase does not make. Until
then check 14 reports this file on any change that touches it, which
is the by-hand ratchet the block asks for.

The round's changes were proved the same way as the last: fifteen
cases run the shipped commands over planted input -- an extensionless
hook and a `.yaml` file calling `sudo`, two suites' output in both
line forms, a dispatch line naming two extras elements, long Markdown
in and out of `docs/plans` -- and eight of them fail against the
second-round file. The second round's twenty cases still pass.

**2026-11-30 (AEDT), the fourth review round on PR E** raised one
`fix`, two `document` and ten `consider` items, down from three `fix`.
The one `fix`, both `document` items and nine of the ten `consider`
items were taken.

The `fix` was check 12 inviting its own defect: its comment said to
extend the second pattern with the deployment's own hostnames, which
would commit private names to a public repository -- and both of its
greps exclude `PUSH-AUDIT.md`, so that is the one place check 12
cannot see them. The names now come from
`~/.sf-audit-private-names`, read by path, never committed, with
blank lines stripped before `grep -f` (one would match every line of
the diff) and a loud `NO PATTERN FILE` where it is missing, because
this check prints nothing when it passes. The third command
deliberately does not exclude `PUSH-AUDIT.md`, so a private name
written into the runbook anyway is reported.

The `consider` items taken were, with one exception, defects in
commands this phase introduces rather than observations about
existing code: checks 6 and 7 exit non-zero on a finding as check 9
already did; check 2 reports `PIPESTATUS[0]`; check 8's sudo
inventory uses `git grep` so an untracked `diskimage-builder`
checkout or venv under the repository root cannot flood it; check 4
drops its pathspec so a script added anywhere is parsed, the shebang
deciding; check 14 measures every touched file, so a long file of an
unlisted type is no longer unmeasured; check 7 distinguishes `<<`
from `<<-`, because bash strips tabs before the terminator only for
the latter and accepting an indented one ended a heredoc skip early;
check 11 covers `build.sh`, where `publish_target` is expanded into
the rsync invocation; wave 1 states that it is bash and not `set -e`
clean; and `AGENTS.md` links the runbook rather than naming it, still
within 23 lines.

Two of those came out differently from what the review suggested, and
the difference is the useful part:

* **Check 6's invariant was split in two rather than re-keyed.** The
  review asked for `seen[]` to key on the label's distro prefix as
  well as the release, to stop a future `almalinux:9` colliding with
  `rocky:9`. Keying the whole invariant that way would have lost the
  historical defect in a new guise: `debian-docker`, `debian-gnome`
  and `debian-xfce` are separate prefixes, so a variant family
  drifting from its base -- `debian-docker:12` built from bullseye
  while `debian:12` is bookworm -- would no longer be reported. The
  invariant is really two: a release determines the label version
  across every family, and a distro and release together determine
  the extras element. Keyed that way both the historical defect and
  the cross-family drift are caught, and the shared-number false
  positive is gone. Both halves have a case, and the control carries
  the negative one.
* **Check 2's `tee /dev/stderr` had to go, not just gain a status
  line.** Re-running wave 1 end to end -- which is what item 11 asked
  for -- produced a log with the setup totals and check 1 missing,
  replaced by NUL padding. `tee` opens its arguments with `O_TRUNC`,
  and `/dev/stderr` is the audit's own log the moment anyone runs
  wave 1 as `... > audit.log 2>&1`, which truncates it and restarts
  at check 2. It destroys exactly the evidence this wave's first rule
  requires to be recorded, and silently. The output now goes through
  a `mktemp` file that the awk reads afterwards. This was not in the
  review; it was found by running the thing.

Declined: promoting `tools/test-push-audit.sh` from future work to a
Phase 8 prerequisite. The phase touches no `tools/` code, the test is
recorded, and the `fix` count has fallen 6, 4, 3, 1 across the four
rounds, so the manual control is converging rather than failing.

**The round's own planted-input set is 26 cases**, up from the third
round's fifteen, and it was run as a script rather than improvised
case by case: an extractor pulls each command out of the shipped
fenced block -- the function definitions by name, the rest as the
maximal run of non-comment lines containing a marker -- so a case
exercises this file rather than a copy of it. All 26 pass against the
new file and 21 fail against the third round's, the two that pass
against both being carried cases that should agree.

That harness is **not in the tree**, and that is the gap the review's
item 3 names rather than a closing of it. It stays out because this
phase touches no `tools/` code, which is also why item 3 was
declined; it is working-notes code, run from outside the repository.
What is worth carrying forward is the method, recorded here so the
next round does not reinvent it: extracting the commands from the
fences is most of what `tools/test-push-audit.sh` has to do, it took
about thirty lines of awk, and it is the reason this round could
re-run wave 1 end to end against the shipped text instead of a
retyped copy. Phase 8 should cost the test on that basis.

**2026-12-01 (AEDT), the fifth review round on PR E** raised five
`fix` and seven `consider` items, up from one `fix` and ten
`consider`. All five `fix` items and six of the seven `consider`
items were taken.

Two of the `fix` items were the same shape, and the same shape as
round 4's: a check scoped narrower than the risk it exists for.

* **Check 9 read only `image-build.yml`.** Its YAML parse is right
  to -- that is the one file which must stay dispatch-only -- but its
  diff grep inherited the same pathspec, so a `pull_request_target:`
  added to `ci.yml` or `gitleaks.yml`, the highest-value trigger
  addition in a repository whose runner holds a key reaching the CI
  mesh, was reported by no wave-1 check at all. Check 10 had already
  widened its own diff grep to `.github/workflows/*.yml`, which is
  what makes this an oversight rather than a decision. The grep now
  reads every workflow and carries `workflow_run` and
  `issue_comment` as well, with the comment saying how to read a
  hit: `pull_request_target` and `workflow_run` are findings wherever
  they land, and the rest are read against the file they landed in,
  where `pull_request` in `ci.yml` and `gitleaks.yml` and
  `issue_comment` in the two PR workflows are accepted usage.
* **Check 12 excluded `PUSH-AUDIT.md` from both of its greps.** Round
  4 kept that exclusion on the grounds that the host-name pattern
  names examples and would match itself. It does not. The addresses
  are escaped dots and bounded quantifiers, which cannot match their
  own source text, and the examples are written `sfyow.<domain>` and
  `<host>.stillhq.com`, which carry no host-shaped label before the
  dot -- verified both ways by the planted-input set below. So the
  exclusion bought nothing and cost the one real gap: an address
  pasted into the runbook as an example was caught only by the third
  command, which needs `~/.sf-audit-private-names` and whose absence
  explicitly does not fail wave 1, so on a fresh host that was a
  silent pass on exactly #15. All three commands now read this file,
  and being in scope is what constrains how the patterns and the
  examples are written: an example that matches is the finding.

The three remaining `fix` items were a duplicated clause in check 6's
prose, check 14's comment still describing the extension pathspec
round 4 removed from the command it sits above, and 2c's brief saying
`AGENTS.md` is 21 lines when this PR's own two-line addition makes it
23. The brief now carries the measurement -- around 23 and around 78,
with `wc -l` named -- rather than two literals that go stale the next
time either file is touched.

Six `consider` items were taken, all of them defects in what this
phase introduces rather than observations about existing code:

* **Check 6's output was in awk's hash order.** Both halves of the
  invariant walked `for (k in seen)`, so the order of the MISMATCH
  lines and of the two values within a pair was undefined. The
  control's recorded expectation said "versions 11 and 12" while a
  run had printed "12 and 11", which under this file's own rule --
  treat a disagreeing baseline as a signal to re-derive -- is a false
  alarm every time an auditor compares strictly. The END block now
  walks the keys in the order the file first showed them, which
  makes the control's expected output comparable literally; it was
  stable over twenty runs, and the control's comment says the order
  is part of the expectation.
* **Check 6 keyed the invariant on an empty version.** A label with
  no `:version` -- an output path of `/srv/sf-images/output/debian/`
  -- derived the empty string and then paired with it, so a block
  that was unlabelled either passed quietly or produced a MISMATCH
  naming an empty version, which reads as the check malfunctioning
  rather than as what it found. It is now reported as `UNVERSIONED`
  with its line number and keyed into neither half, consistent with
  `UNPAIRED` and `MULTIPLE`, and the control plants one.
* **Check 12's hits were going into the audit record.** The third
  command prints matching diff lines, which by construction are the
  deployment's private hostnames, and the audit record ends up on a
  pull request on a public repository. Check 13 already passes
  gitleaks `--redact`; check 12 now says its hits are reported as the
  path and a count, never the matching line.
* **Diff-grep line numbers are patch offsets.** Checks 8, 9, 10, 11,
  12, 15, 16 and 18 pipe `git diff` into `grep -nE`, so a number
  transcribed from one of them resolves to nothing in the tree, while
  the checks that read files whole print real ones. Wave 1's preamble
  now says so once, and says a finding from a diff grep is written
  down as the path and the matched text.
* **The file no longer states its own line count.** The preamble
  opened with "This file is 1,719 lines", which check 14 already
  prints and which is wrong after the next edit -- the one baseline in
  the file guaranteed to rot. The exact figures that are the baseline
  a check compares against (`build.sh` at 1,179, `set -x` at 708 and
  733, `build.sh:241` and `:836`) are kept, because those carry
  information. For the record, the file is **1,788 lines** after this
  round.
* **The size argument carried plan history.** "a `tools/` change the
  phase that wrote this file does not make" is provenance in a live
  document, which the embedded `plan-references-in-code` block
  discourages; it now states the constraint, and keeps the plan link
  for the regression test, which is legitimately unbuilt work.

Declined: committing this round's verification harness, which is the
review's item 9. `tools/run-tests.sh` globs `tools/test-*.sh`, so a
harness landed there is a CI suite, and this one clones the
repository and reads `origin/develop`, neither of which survives
`actions/checkout`'s shallow detached clone. Making it survive is
`tools/test-push-audit.sh`, the recorded future work, and it is a
`tools/` change this phase does not make. What is recorded instead is
the method, below.

**The round's own planted-input set is 28 cases**, up from the fourth
round's 26, and the extractor is worth carrying forward in the form
it reached here: it splits the shipped file on its fences, groups each
block's non-comment lines into whole statements -- a statement
continues while its line ends in `\` or `|` -- and then selects a
statement by a signature substring that occurs exactly once in the
file, aborting if it matches none or several. Selecting by signature
rather than by line number is what lets the harness survive an edit
to the runbook, and refusing an ambiguous signature is what stops it
silently testing the wrong command. The cases cover check 9 over five
workflows, check 12 over the runbook and `README.md` with the
accepted bare names as negatives, check 6's control and two mutations
of `build.sh`, and check 14 over a long `.yaml` file, a long
extensionless element hook and an excluded plan.

All 28 pass against this round's file. Run against the fourth
round's, six cases cannot even be extracted -- check 9's command text
changed, which is itself the signal that it did -- four of check 12's
fail, which is the blind spot item 2 reported, and five of check 6's
fail, which are the two defects items 10 and 11 reported. That
comparison is the control on the set: a case that passes against both
files proves nothing about this round.

**2026-12-01 (AEDT), the sixth review round on PR E** raised three
`fix`, one `document` and six `consider` items, down from five `fix`.
All four of the first two were taken, and five of the six `consider`
items, every one of which was a defect in code this PR added:

* **Check 8's diff grep had no pathspec** (item 1), so run over a
  range that adds this file -- which is the range Phase 8 uses -- it
  reported the runbook's own prose. The sudo inventory above it
  already excluded the plans and this file; the diff grep now carries
  the same pathspec. Measured over `origin/develop...HEAD`: eight
  spurious hits before, none after. The review counted six; the other
  two are in `docs/plans`, which only the plans exclusion removes.
* **Check 9's prose baseline was the wrong fix for the right
  finding** (item 2). The review said there are eight workflows and
  the figure should be nine; there are nine, and the review's own list
  omitted `renovate.yml`. But the finding underneath it is real and
  worse than a miscount: `renovate.yml` was deleted on `develop` in
  #62 after this baseline was pinned, so any number written in the
  prose is wrong the moment this lands. The accepted-usage list was
  genuinely incomplete as well -- `gitleaks.yml`'s `push`, and three
  of the four `schedule` users unnamed. So the baseline is now
  derived rather than restated: the first command prints each
  workflow's trigger set, parsed as YAML, and the prose says to read a
  diff hit against what the command printed. It also now enforces the
  two fork-writable triggers across every workflow rather than only
  `image-build.yml`, which a diff grep could never do for one that
  landed before the baseline.
* **Check 12 printed the private names it exists to keep out of the
  record** (item 3). The review found the third command; the first two
  have the same defect, and the comment's rule -- only a path and a
  count may leave the auditor's machine -- is written for the whole
  check. All three now go through `audit_private_hits`, which diffs
  one path at a time and prints the path and a count. The review's
  suggested `sed 's/:.*//' | sort | uniq -c` would not have worked:
  the output of a grep over a whole-range diff carries a patch line
  number, not a path, so there is nothing to group by. Per-path
  diffing is what makes a path available at all.
* **The recorded wave-1 evidence predated the checks it was evidence
  for** (item 4). Wave 1 was re-run end to end on the final tree and
  the table replaced; see above. The check 6 row's `12 and 11` was
  the pre-ordering output and is now `11 and 12`, which is what the
  deterministic walk produces.
* Taken from `consider`: check 6 keys a `MULTIPLE` row into neither
  half now, matching `UNPAIRED` and `UNVERSIONED`, and the control
  gained a second `debian:13` block so the exclusion is observed
  rather than assumed (item 6); check 12's pattern file treats `#`
  lines as comments (item 7); check 4 excludes
  `diskimage-builder-patches` on the argument check 14 already makes
  (item 8); check 13 asks `--is-shallow-repository` directly and
  records `--no-merges` beside it, and a shallow repository now fails
  the check (item 9); and the exit condition gates on ten or more
  suites with none reporting 0 passed, so the invariant that matters
  does not depend on the 190 moving (item 10).

Declined: committing a regression harness for the wave-1 commands
(item 5), for the third round running. The reviewer agrees it is out
of scope and says so; what changed this round is that its own evidence
got stronger -- item 1 is the twentieth defect found by hand in these
commands. It stays `tools/test-push-audit.sh` under Future work, and
the case for doing it next rather than later is now recorded there.

**A second finding came out of running it, not reading it.** The
documented container fallback for check 13 had no control. On a host
with no packaged `gitleaks` the container is the only binary there is,
so it is the only one whose silence is unproven -- and the inline
control cannot be reused, because its planted key sits in a
`mktemp -d` the container does not mount. The fallback block now
carries the control with that mount. The commit-count arithmetic came
out of the same run: `git rev-list --count HEAD` is 209 and gitleaks
reports 161, which would read as a shallow clone to the next auditor.
The comparable figure is `--no-merges`, 162, and the remaining one is
this repository's empty root commit, which gitleaks has no diff to
read. That is now in the check's comment as arithmetic rather than as
two numbers that disagree.

**The round's own planted-input set is 61 cases**, up from the fifth
round's 28, and it carries the extractor forward with one fix: the
old quote tracking counted apostrophes, so a `'` inside a
double-quoted string -- `"the deployment's own names"` -- left it
believing a statement was still open, and it selected the wrong
command. It now scans quotes properly. The cases cover check 8 over
four planted ranges plus the pathspec mutation, check 9 over seven
planted workflows and both YAML trigger forms, check 12 over
seventeen planted inputs including the three that matter most -- that
the matched private name never appears in the output, that every path
after the first is still checked against a `-f` pattern file, and that
a pattern which will not compile is reported rather than counted as
zero -- check 6's control with a mutation that lets a `MULTIPLE` row
vote again, check 4 over a carried patch and an extensionless hook,
and check 13 over a real shallow clone.

All 61 pass against this round's file. Against the fifth round's, 24
pass, 37 fail, and ten of the signatures do not resolve at all --
which is itself the signal that the command text changed. The 24 that
pass against both assert behaviour this round did not touch and so
prove nothing about it; that comparison is the control on the set. The
harness counts an unresolved signature as a failure rather than
letting the case pass vacuously, which is what an assertion about a
command that could not be extracted does otherwise.

**The criterion and the definition of done were re-checked against the
final tree.** `PushAudit(blocks_dir=...).run()`, from a
shakenfist/development checkout at f45182b, returns `pass`:
"PUSH-AUDIT.md carries current shared blocks and is referenced from
AGENTS.md". The ten shared blocks still have paired begin and end
markers with `source-file-size` at v2; `pre-commit run --all-files`
passes all eight hooks and rewrites nothing; every wave-1 fenced block
parses under `bash -n`; no flag sits after a `--`; there is no
reference to `origin/master`; and the branch still touches exactly
`PUSH-AUDIT.md`, `AGENTS.md`, `PLAN-TEMPLATE.md` and this file. The
remaining baselines were re-derived from the tree rather than
re-read: eleven element hooks with a shell shebang, `build.sh:836`,
the four files that name `sfyow`, nine `sudo` lines, 34 dispatch
blocks, `build.sh` at 1,179.

**The harness committed to the branch, and the branch was recovered.**
Its fixture builder ran `cd` inside a `$(...)`, which changes only the
subshell, so sixteen `git commit` calls meant for throwaway
repositories landed on this branch instead. Nothing was pushed; the
branch was put back with `git reset --soft` and the planted files
removed, and `PUSH-AUDIT.md` was the only real change among them. The
builder now changes the caller's directory and every commit goes
through an `in_fixture` guard that refuses any tree outside the
harness's temporary directory. This is recorded because a harness that
can write to the repository under test is the kind of thing the next
person to carry it forward should know about before running it.

**2026-12-01 (AEDT), the seventh review round on PR E** raised one
`fix`, one `document`, six `consider` and four `none` items, down from
three `fix`. Both of the first two were taken and five of the six
`consider` items. The `fix` item and `consider` item 2 are the same
defect class, so wave 1 was enumerated for that class rather than the
two reported instances patched:

* **Check 6 printed a clean verdict having parsed nothing** (item 1,
  the round's only `fix`). The awk keys on two patterns against
  `build.sh`. If the `build "${output}"` one stops matching -- a
  rename, a wrapper function, a different indent -- no rows are
  recorded, nothing is `UNPAIRED` because nothing was paired, and the
  END block printed "Every release pairs with one label version" and
  exited 0. That is a false clean on the bullseye-as-Debian-12 defect
  the check exists for, and its control cannot catch it: the control
  proves the awk still parses the shape the control hardcodes.
  `check6` now takes a floor as its first argument, counts the rows
  it printed, prints that census, and reports `EXTRACTION FAILED`
  below the floor. 30 for `build.sh`, which has 34 blocks; 0 for the
  control, whose own input is five. Both functions reject a
  non-numeric first argument, because a call with the floor left off
  would otherwise hand the file name to `-v floor=`, leave the awk
  with no file, and hang on stdin -- silence from a check that never
  ran, which is the same failure class one level up.
* **Check 7 had the same defect and takes the same shape of fix**
  (item 2, `consider`, taken because it is the `fix` item's class
  rather than a separate observation). Its pass output was silence,
  which is also what it prints if its top-level scan stops reading
  usefully -- an indented top level, or a heredoc skip that swallows
  the remainder. It now prints a census of the top-level assignments
  and references it read, on every file, and fails below a floor of
  20 against their sum for `build.sh`, which yields 15 and 11 today.
  The touched `tools/` scripts and the control get 0 and their census
  line.
* **The class was then enumerated across all eighteen checks**, which
  is what keeps the next round from finding the third instance. The
  diff-reading checks -- 5, 8's diff grep, 9's, 10's, 11's, 12, 14,
  15, 16, 17, 18 -- are accounted for by the range totals the setup
  requires to be recorded: no files in the range, no output. The
  whole-file parsers are 6, 7, 8, 10, 11 and 13. Checks 8, 10, 11 and
  14 state here what a full read prints; 13 asks
  `--is-shallow-repository` directly; and check 9 tracebacks on an
  unmatched glob rather than looping zero times, which was checked
  rather than assumed. So 6 and 7 were the whole class, and the rule
  is now stated once in the wave-1 preamble, so a check added later
  inherits it instead of the next round finding it.
* **The commands assume a GNU userland, not just bash** (item 3, the
  `document` item). The preamble said they are bash rather than POSIX
  `sh` and named the bash features they use, but not GNU `grep`,
  `awk`, `coreutils` and `git`. One case matters more than the rest:
  check 8's self-assignment grep uses an ERE back-reference, which
  POSIX does not define for `grep -E` and which a BSD grep reads as a
  literal `2` -- so it matches nothing and reads as a pass, which is
  this file's own worst failure class. The preamble and that command
  both say so now.
* Taken from `consider`: check 9's fork-writable rule gains the
  accepted-exception sentence check 6's `MISMATCH` already had, so a
  legitimate `workflow_run` is recordable rather than a wave-1
  hard-fail nobody can clear without editing the check (item 5);
  `pyyaml==6.0.2` is unpinned, being the one baseline in the file
  with nothing to bump it and nothing gained by its being exact,
  while the shellcheck pin stays derived from the hook (item 6);
  check 5 reads `-U3` with a three-line buffer, so a multi-line
  rationale above a suppression is visible rather than printing as
  one unrelated line (item 7); and check 4's shebang alternation
  covers `dash` and `ksh` as well as `sh` and `bash`, with the
  comment now naming the recognised set by exact basename and saying
  that `zsh`, a versioned `ksh93` and non-shell interpreters are
  named as unchecked rather than handed to a `bash -n` that would
  fail them on syntax bash does not share (item 8).

Declined: promoting `tools/test-push-audit.sh` to a Phase 8
prerequisite (item 4), for the fourth round running and on the same
grounds -- the phase touches no `tools/` code and the work is
recorded. The review says so itself: raising it as blocking "would
re-litigate a decision already made". Future work already carries the
case for doing it before Phase 8 rather than after, which is what the
item asks for. The four `none` items need no change and the review
says so: the evidence table's "nine workflows" is accurate for the
run it records, and this branch's merge base still carries
`renovate.yml`, so the first command printed nine again this round;
check 13's inline control cannot run on a host with no packaged
`gitleaks`, which the fallback's own control covers; the file's size
has a stated reason; and check 12's per-path diffing buys a usable
path with process spawns.

**This round's changes were verified by mutation rather than by
reading.** Both new guards were made to fire. Renaming all 34
`build "${output}"` calls to `build "${out}"` turns check 6's clean
verdict into `0 dispatch block(s) parsed` and `EXTRACTION FAILED: 0
parsed against a floor of 30`, where before this round the same
mutation printed the clean verdict and exited 0 -- which is the
defect. Indenting the whole of `build.sh` by one space turns check 7's
output into `0 top-level assignment(s) and 0 reference(s) read` and
its own `EXTRACTION FAILED`; before this round that mutation was
caught only by the unclosed-heredoc report, which is one path to it
rather than the general case. Both checks were then run as written
against the real tree: 34 blocks and a clean verdict, 15 assignments
and 11 references with no findings, and both controls printing their
planted defects with the census line in the documented position.
Check 5's new buffer was run over a planted diff carrying a
three-line rationale, which `-U1` showed as one unrelated line and
`-U3` shows whole; check 4's widened alternation over eleven
shebangs, confirming `dash` and `ksh` are now parsed and `zsh`,
`ksh93` and the non-shells are named; and the unpinned PyYAML
installed 6.0.4, under which check 9 read all nine trigger sets.

**The sixth round's wave-1 evidence table is now stale for four
checks, by the mechanism the sixth round itself named.** This round
changed the setup's pip line and the commands of checks 4, 5, 6 and 7;
the other fourteen are byte-identical, so their rows still stand.
Checks 8 and 9 changed in their comments only. The four changed
commands were run as written against this branch over
`origin/develop...HEAD`: check 4 names `AGENTS.md`,
`PLAN-TEMPLATE.md` and `PUSH-AUDIT.md` as having no shell shebang and
syntax-checks nothing, the plan being excluded; check 5 prints nothing,
this range adding no suppression; check 6 prints its 34 rows, `34
dispatch block(s) parsed.` and the clean verdict, and its control
prints five blocks parsed with both `MISMATCH` lines; check 7 prints
`build.sh: 15 top-level assignment(s) and 11 reference(s) read` and no
finding, and its control prints `5 top-level assignment(s) and 1
reference(s) read` then the planted `BAR`. The setup's pip line still
installs silently. The table is not rewritten in place because it is
the record of one run over one range rather than a statement about the
tip; Phase 8 runs the whole wave over the accumulated diff, which is
the run that re-establishes it.

The fleet criterion still returns `pass` on the changed file, and was
mutation checked both ways again because this round edited the file
the criterion reads: renaming `PUSH-AUDIT.md` in `AGENTS.md` fails
with "an audit nothing points at does not get run", and altering one
line inside the embedded `comment-proportion` block fails naming that
block's drift. Both files were restored from copies and compared byte
for byte afterwards, not with a directory-wide `git checkout`.
`pre-commit run --all-files` passes all eight hooks and rewrites
nothing, and the suites are green at 190 checks across 10 suites. The
runbook is 2,070 lines, up from 1,946; the statement of reason in
"How to use this runbook" is unchanged and still names the same seam,
because it deliberately restates no figure.

**2026-12-01 (AEDT), the eighth review round on PR E** raised two
`fix`, no `document`, six `consider` and four `none` items, up from
one `fix`. Both `fix` items were taken and five of the six `consider`
items. Neither `fix` was about code an earlier round added: item 1 is
a pathspec written in the first commit of the branch, and item 2 is a
control the wave 2 preamble has stated since the back brief.

* **Check 16 excluded all Markdown, which hid the one suppression it
  names** (item 1). Its pathspec was `:(exclude)*.md` for the stated
  reason that the plans discuss suppressions as a subject -- an
  exclusion far wider than its reason. The `audit-ok` marker the check
  explicitly names is appended to lines in `README.md` and `docs/` by
  the `plan-phase-references` block 2c carries, so the one suppression
  marker check 16 was written to find was the one it could never see;
  a `TODO` added to `docs/nightly-build.md`, the operator's incident
  runbook, went with it. Both greps now use checks 4's and 14's
  pathspec -- the tree less `docs/plans` and
  `diskimage-builder-patches` -- plus `:(exclude)PUSH-AUDIT.md`. The
  review proposed that self-exclusion for the suppression grep alone;
  it is needed on both, because this check's own heading holds all
  four of `TODO`, `FIXME`, `HACK` and `XXX` as well as `audit-ok:` and
  `# shellcheck disable`, so over the range that adds this file either
  grep would otherwise report its own source.
* **Wave 2's range-totals control was stated only where no sub-agent
  reads it** (item 2). The preamble calls the insertion and deletion
  totals "the one check on this that does not depend on the agent
  noticing its own mistake" and requires every report to state them,
  but none of the four briefs carried that sentence, and a sub-agent
  receives its brief and nothing else. The control therefore rested
  entirely on the management session remembering to append it by hand,
  which is what check 12 refuses to do with redaction for the same
  reason. Each brief's reporting paragraph now carries the
  requirement, the preamble says where it lives and why, and the
  management checklist has an item for the totals matching the range.
* **The class behind item 4 was enumerated rather than the instance
  patched.** The seventh round stated the rule that a check reading a
  file whole must say what a full read produces, and enumerated the
  whole-file parsers as 6, 7, 8, 10, 11 and 13. Three were missed:
  check 4 reads files whole under `bash -n` and printed a line only
  for a file it skipped, check 9 parses every workflow, and check 3
  runs shellcheck over `build.sh` whole. Check 4 now echoes
  `<path>: parsed` in the `if` branch, so its output is a census of
  both directions rather than a list of exceptions; check 9 prints
  `workflows read: N`; and the preamble's enumeration names 3, 4 and 9
  with the other six.
* Taken from `consider`: `pyyaml>=6,<7` rather than the bare `pyyaml`
  the seventh round left, because the argument for not pinning exactly
  was never an argument for no floor and no ceiling, and a future 7.x
  loader is one check 9 has never run against (item 5); check 11's
  scope widened from three named files to `tools/*.sh`,
  `.github/workflows/*` and `build.sh`, because
  `tools/build-failure-issue.sh` and `tools/freshness-issue.sh` both
  require `GH_TOKEN` and run in jobs with `issues: write`, and a check
  scoped away from them cannot say they are clean (item 6); check 8's
  claim to find "every sudo invocation" softened to what its pattern
  supports -- a `sudo` followed by an argument, which a line-final
  `sudo \` continuation and a `$SUDO` indirection are not -- and
  `PLAN-TEMPLATE.md` excluded from both of its commands, since it
  describes these same three failure modes and escapes the pattern
  today only because its "a `sudo` call" has a backtick where the
  pattern wants a space (item 7); and check 12's per-path cost
  recorded in its comment with the prefilter that would cut it, as the
  review asked, rather than done (item 8).

**Two defects came out of sweeping those classes, not out of the
review.** Checks 9 and 10 globbed `.github/workflows/*.yml` only.
GitHub runs a workflow named `.yaml` as readily as one named `.yml`,
so a workflow added under that suffix was invisible to the one wave-1
check that gates `pull_request_target` and `workflow_run` -- the same
shape as item 6, a scope narrower than the risk in a check whose
comment claims "every workflow". Check 9 now globs both suffixes in
Python rather than in the shell, which also lets an empty glob fail
loudly instead of tracebacking on an unmatched pattern, and check
10's diff grep takes the whole directory. And check 13's
`162 against 161` was the file's one baseline that is a property of
`HEAD` rather than of the merge base, so it could not have been
measured at the stated baseline even in principle: it had already
rotted to 164 against 163. The figures are gone and the comment
states the invariant instead -- the count comes out one above what
gitleaks scanned, allowing for this repository's empty root commit --
which is the same "derive, do not restate" rule the sixth round
applied to the workflow inventory.

Declined: adding a wave-1 check that element hooks are committed
executable (item 3). The failure mode is real and this repository's
worst class -- a hook committed `100644` is skipped silently, the
build exits zero and the image publishes without the configuration --
and all eleven hooks are `100755` today, which was verified rather
than assumed. But it is a new check rather than a defect in what this
PR ships, and the file is already over its own 1,500-line threshold
with the extraction into `tools/test-push-audit.sh` scheduled ahead of
Phase 8. Filed as shakenfist/images#64 so it lands with that work
instead of growing the file now. The four `none` items need no change
and the review says so: the file's size has a stated reason, a named
seam and a scheduled extraction; wave 1's commands being untested
Markdown is the same scheduled work; the evidence table's "nine
workflows" is accurate for the run it records, and the first command
printed nine again this round; and the baselines the review verified
independently all match.

**This round's changes were verified by mutation, and the carried
planted-input set is 94 cases**, up from the sixth round's 61. Two of
the carried cases had to be repaired before anything else: the
seventh round changed `check6`'s call signature to take a floor, so
`check6 -` and `check6 build.sh` no longer resolved, and the harness
counted them as failures rather than letting them pass vacuously --
which is the behaviour it was built for, one level down. Every bash
parameter-substitution mutation was then replaced with a literal
replacement that exits non-zero when it does not apply: the
substitution pattern is read as a glob, and `c8/2`'s still applied
after check 8's pathspec grew a third exclusion while leaving the
mutant with an exclusion sitting before the `--`, so it passed for a
reason that was not the runbook's.

All 94 pass against this round's file. Against the seventh round's, 66
pass and 28 fail, and every one of this round's new assertions is
among the failures -- the control on the set, since the 66 that pass
against both assert behaviour this round did not touch. The new cases
plant a `TODO` in `docs/nightly-build.md` and an `audit-ok` marker in
`README.md` and confirm the old `*.md` exclusion hid both; a workflow
named `.yaml` carrying `pull_request_target`, and that a `*.yml`-only
glob reports a clean inventory of one over it; an empty workflow
directory, which is now loud; a `set -x` added to
`tools/freshness-issue.sh`, and that the old three-file pathspec
misses it; a file that parses, and that without the echo it produces
no line at all; a `sudo` line in `PLAN-TEMPLATE.md`; that all four
wave 2 briefs carry the totals requirement and the checklist enforces
it; and that no commit-count figure is written into the file while
the derived gap is still one.

**Wave 1 was then run end to end as written over
`origin/develop...HEAD`, not read.** It parses under `bash -n` in all
ten fenced blocks, no flag sits after a `--`, and nothing reports a
finding: check 4 names the three touched Markdown files as having no
shell shebang and syntax-checks nothing; check 6 prints its 34 rows
and the clean verdict with both controls planting their defects;
check 7 reports 15 assignments and 11 references; check 8's inventory
is the same nine lines as before the `PLAN-TEMPLATE.md` exclusion,
which no literal match reaches today; check 9 prints `workflows read:
9` and nine trigger sets with no `FORBIDDEN`; check 10 prints the one
`issues: write` grant on `report-build-failures`; check 11's widened
inventory prints two comments and the legitimate `build.sh:708`/`733`
pair, unchanged by the widening; check 12 reports `NO PATTERN FILE`
on this host; check 13 reports a non-shallow repository and 164
against 163 scanned; and checks 15 to 18 print only check 14's
`PUSH-AUDIT.md` row and check 17's three touched documents. Check
13's inline control failed with `no such file or directory` for the
reason the file already documents -- this host has no packaged
gitleaks, so the shim cannot see a `mktemp -d` outside the repository
-- and the documented fallback block was run instead, where the
control reported its planted leak.

The fleet criterion returns `pass` on the changed file, all ten
embedded shared blocks are byte-identical to `HEAD`'s copies,
`pre-commit run --all-files` passes all eight hooks and rewrites
nothing, and the suites are green at 190 checks across 10 suites. The
runbook is 2,178 lines, up from 2,070; the statement of reason in
"How to use this runbook" is unchanged and still names the same seam.

**Ninth review round: 3 fix, 4 consider, 5 none** (from 2 fix, 6
consider, 4 none). All three `fix` items and all four `consider` items
were taken; every one of the seven was a defect or an inconsistency in
code this phase added, rather than an observation about the tree.

* **Three briefs carried no range marker** (item 1). Only 2a had a
  `<RANGE>` slot, inside its grep, so an unsubstituted 2b, 2c or 2d
  reached a sub-agent with nothing in its own text to say the range had
  never been written in -- and the stated backstop, re-running a report
  whose totals do not match, needs the management session to already
  know the right totals. All four briefs now **open** with a literal
  `The range you are reviewing is <RANGE>` line that says what to do if
  it is still there, which is the control 2a got for free by failing at
  the shell.
* **Check 10 could not see a flow-style permissions mapping** (item 2),
  which is the blind spot the fifth round fixed in check 9 by parsing
  YAML, in the one wave-1 check standing between an issue-writing token
  and a root shell on a self-hosted runner. The awk is replaced by
  PyYAML, and the check now *compares* rather than reporting: effective
  grants are resolved per job, a job holding `issues` or `write-all`
  anywhere but a GitHub-hosted runner is `FORBIDDEN` and exits
  non-zero, and a label it cannot classify counts as self-hosted so it
  fails loud. That also means a grant moving to the top level is named
  against the jobs that inherit it, which the awk could only print as
  "(top level)". Three of the new planted cases are controls showing
  the awk silent on mutants the parser catches.
* **Check 5's three-line buffer was not cleared at a boundary** (item
  3). Skipping a diff header did not empty it, so a reason-free
  suppression that is the first added line of a new hunk or a new file
  printed the previous hunk's lines as its rationale -- the `-U1`
  misreading inverted, and worse, because the lines it points at are
  real code. `delete p` on the header rule; every hunk body is preceded
  by an `@@`, which is what makes the buffer empty at every boundary
  rather than at the ones a reader thought of.
* **Check 11 excluded `elements/`** (item 4, `consider`), where the
  tree's other `set -x` pair already lives, at
  `elements/sf-agent/install.d/80-sf-agent:39` and `:115`. That is
  worth more than the bookkeeping: `build.sh:730` runs
  `disk-image-create` under `env -u` of two of the four variables
  `image-build.yml:153` preserves, so `SF_IMAGES_LOKI_URL` and
  `SF_IMAGES_LOKI_TENANT` stay in the environment every element hook
  inherits, and check 12 treats the Loki destination as a private name
  on exactly the grounds that make it worth not tracing. Both commands
  now read `elements/*`, which checks 4, 5, 14, 15 and 16 already did,
  and the sf-agent pair is recorded in the baseline: six lines today,
  not four.
* **Check 2 counted lines matching its pattern, not suites** (item 6,
  `consider`). Correct for the ten suites in the tree, but the exit
  condition gates on both the derived total and the suite count, so a
  suite that ever echoed a per-group count in the same wording would
  inflate the total -- hiding a real fall elsewhere under it -- while
  `n` stopped being a count of suites. The awk is keyed on
  `run-tests.sh`'s own `=== <name>` marker: the last count line in a
  suite's block is its verdict, an earlier one is named rather than
  summed, a suite that printed no count is named, `0 passed` is named
  and fails, and there is a floor of ten with a verdict exit status
  echoed on the line after.
* **Check 9's accepted exception could not clear the hard fail it
  creates** (item 5, `consider`), and check 6's `MISMATCH` was in the
  same position: both parse their input, a parser discards comments, so
  the comment each asks for cannot reach the exit status. The exit
  condition now says what accepting one takes -- the comment exists,
  names the check, and is quoted in the report -- and that nothing else
  clears either.
* **The exit condition's stated-baseline list omitted 8, 11 and 14**
  (item 7, `consider`), which the wave-1 preamble enumerates as
  whole-file readers whose silence cannot be told from a pass. The two
  lists now match, in the same order, and the exit condition says they
  are meant to be diffable by eye.

Declined: item 8's suggestion (`none`) to drop the "still carries
`renovate.yml`" clause from the round-7 and round-8 notes. The review
is right that `origin/develop` now has eight workflows, having advanced
to `44fe26d`; but the clause is about this branch's merge base,
`4444246`, which does carry it, and the first command printed nine
again this round. It is an accurate record of a run at a commit, and
the figure the runbook uses is derived at run time either way. The
other four `none` items need no change, and two of them are the same
scheduled extraction the eighth round recorded.

A side effect worth recording: one of the new comments contained an
apostrophe, and the carried harness truncated the whole `check6`
statement on it. The harness dropped a comment line only while no
statement was open, so a comment *inside* a shell function was scanned
for quotes and `a caller's error` opened one that never closed --
`sel 'check6() {'` then returned 28 lines of an 85-line function, which
`bash -c` could not run, and ten carried cases failed for a reason that
was not the runbook's. The runbook does not care about apostrophes in
comments and wave 1 ran fine; the harness was fixed to drop comments
whenever no quote is open, since an extractor that silently returns
half a statement is a guard that stopped checking. The comment was
reworded as well, but the harness fix is the one that matters.

**This round's changes were verified by mutation, and the carried
planted-input set is 152 cases**, up from the eighth round's 94. Three
carried cases were repaired first: `c11/2`'s mutation literal and
`c11/3`'s count both moved with check 11's pathspec, and `c16/8`
pinned an exact count of comment lines holding `TODO`, which the eighth
round's own check 16 widening moved from three to five -- replaced with
a floor, which is how `c16/9` already read. Fifty-eight new cases cover
this round: check 5's two leak shapes with the `delete p` removed as
the control, check 10 over nine mutated workflows with the awk run
beside it on three of them, check 11 over an element hook with the
pathspec narrowed as the control, check 2 over eight planted suite logs
with the old awk's answer recorded on three, check 6 refusing two files
and none, each brief's opening range marker, and the exit condition's
two lists and its exception clause.

All 152 pass against this round's file. Against the eighth round's, 101
pass and 54 fail, and every one of this round's new assertions is among
the failures except nine that could not be otherwise: six are controls
that run the *replaced* command and so do not read the file, and three
assert check 5 behaviour this round did not change.

**Wave 1 was then run end to end as written over
`origin/develop...HEAD`, not read.** All ten fenced blocks parse under
`bash -n`, no flag sits after a `--`, and nothing reports a finding:
check 2 prints `10 suite(s): 190 passed, 0 failed` with a verdict exit
of 0; check 6 prints its 34 rows, its census and the clean verdict,
with both controls planting their defects; check 7 reports 15
assignments and 11 references; check 8's inventory is the same nine
sudo lines; check 9 prints `workflows read: 9` with no `FORBIDDEN`;
check 10 prints three jobs read, the top level's `contents: read`, a
line per job and one `GRANTED` for `report-build-failures` on
`ubuntu-latest`, exiting zero; check 11's inventory is the six lines of
its new baseline; check 12 reports `NO PATTERN FILE` on this host;
check 13 reports a non-shallow repository and 165 against 164 scanned;
and checks 14 to 18 print only check 14's `PUSH-AUDIT.md` row and check
17's three touched documents. Check 13's inline control failed for the
reason the file documents, and the container fallback was run instead.

`pre-commit run --all-files` passes all eight hooks and rewrites
nothing, and the suites are green at 190 checks across 10 suites. The
runbook is 2,429 lines, up from 2,178. That is this round's real cost:
251 lines, about 150 of them the two commands that replaced a 6-line
awk and a 2-line one, and the rest the reasoning for why. The statement
of reason in "How to use this runbook" is unchanged and still names the
same seam, and the extraction into `tools/test-push-audit.sh` -- which
would turn this harness from a scratch file carried between sessions
into something CI runs -- is still the work scheduled ahead of Phase 8.

**Tenth review round: 1 fix, 1 document, 6 consider, 3 none** (from 3
fix, 4 consider, 5 none). The `fix`, the `document` and five of the six
`consider` items were taken, one of those only in part: check 10's
scope is now stated rather than widened, after the widening was costed
against the tree. The sixth was declined.

* **Wave 1 narrowed silently when it was not run from the repository
  root** (item 1, `fix`). Git resolves a pathspec against the current
  directory, so from a subdirectory the bare `-- .` of checks 4, 14 and
  16, the `'build.sh'`, `'tools/*.sh'` and `'elements/*'` globs of
  checks 3, 5, 7, 8, 11, 15 and 18 and check 8's `git grep` inventory
  all matched nothing and printed nothing -- which is also what each of
  them prints when it passes. Sweeping the class found the other half:
  the setup's own read of `.pre-commit-config.yaml`, check 2's
  `tools/run-tests.sh`, `build.sh` in checks 3, 6, 7 and 8 and check
  10's `open` are the same assumption, and those at least fail loudly,
  as does check 9 through its empty-glob `FORBIDDEN`. One change covers
  every member: the setup derives the root, `cd`s to it under a `:?`
  guard and records `AUDIT_ROOT` beside `PWD`, so the precondition is
  established and reported rather than assumed, and the wave-1 preamble
  states it for a check copied out and run on its own. Anchoring each
  pathspec with the root-relative `:/` instead was the review's
  alternative and was not taken: it does not reach the bare file names,
  so the remaining relative paths would have read as oversights rather
  than as one stated precondition, and some of the commands it would
  have had to rewrite sit inside the ten embedded shared blocks, which
  the fleet criterion reads byte for byte.

* **check7 had no arity guard, and the reason given for not needing one
  was wrong** (item 6, `consider`). The review put it at style level
  because GNU awk "errors out rather than hanging" on an empty file
  name. It does not: gawk ignores an empty argument, so `check7 20`
  with the file omitted reads stdin and waits -- measured on GNU Awk
  5.2.1 -- and inside an audit whose stdin is a file or a pipe it would
  report a census of whatever that was under an empty file name. That
  is the same hang check 6's guard exists for and the same silent class
  the rest of this file is arranged around, so the item was taken as a
  defect rather than a consistency nit, and the comment records what
  was measured rather than what was supposed. The harness case for it
  runs the unguarded mutant under `timeout` against a stdin that stays
  open, and counts the timeout as the kill.

* **Check 10 exited zero when no `permissions` key existed anywhere**
  (item 3, `consider`). `grants()` returns `None` for a node with no
  key and the loop continued on it, so deleting the top-level
  `contents: read` along with the one job-level block would leave every
  job on the repository default token scope -- which can include
  `issues: write` -- with no `FORBIDDEN` and an exit of zero. The
  census line made the state readable, which is exactly the dependency
  this check is built to remove. Such a job is now `UNSCOPED` and
  fails: what is known is that the scope is unread, not that it is
  wrong. Taken although it is `consider` because it is a silent skip in
  code this phase added; it cannot fire on today's workflow, so no
  recorded output moved.

* **Check 16 excluded the runbook permanently** (item 4, `consider`),
  which made `PUSH-AUDIT.md` the one file where a marker or a new
  suppression could be added with nothing reporting it -- the ground
  check 12 reads this file on, and the same tension resolved the other
  way in the fifth round. The exclusion is gone and the self-hits are a
  stated baseline, four lines from each grep, the way check 8 records
  its nine `sudo` lines and check 11 its six `set -x` lines. The
  check's own prose was reworded to spell the patterns less often,
  which is what keeps that baseline at four and four rather than six
  and five. Check 8's exclusion stays, on a reason that does not carry
  here: a `sudo ` in prose is not an invocation of one, while a marker
  in prose is still a marker.

* **Check 10's comment implied a parse the check does not do** (item 2,
  `consider`). The scope is now stated -- one workflow, the one that
  runs untrusted upstream code as root, with the diff grep below
  covering the other eight and the gap being a grant that landed before
  the audit range. Widening the parse was costed against the tree
  rather than deferred on principle: it reports four jobs `FORBIDDEN`
  today, `pr-retest.yml`'s two and `pr-re-review.yml`'s two, each
  inheriting a top-level `issues: write` and running on a self-hosted
  label, all four of them legitimately, because commenting on a pull
  request is what those workflows are for -- and `ci.yml`'s
  `automated_reviewer` has no `runs-on` at all, being a `uses:` call of
  a reusable workflow, so it would read as `SELF-HOSTED`. An honest
  widening therefore needs a runner category for a reusable-workflow
  call and a third accepted-exception route on top of the two the exit
  condition deliberately limits itself to. That is a change of its own,
  not a glob.

* **The two check lists were described as differing by one check**
  (item 5, `document`). The exit condition's list is the wave-1
  preamble's less 2 *and* 13, 2 being gated on the suite condition
  above it; the sentence now says both and what each is gated on
  instead. The lists exist to be diffable by eye, which is the only
  reason the sentence is there.

* **The derived shellcheck pin** (item 8, `consider`) gains the
  sentence the review asked for: the version installed is the one the
  branch under audit chose, which is right for the pre-push use this
  file is written for and worth reading first if the runbook is ever
  pointed at someone else's branch.

Declined: item 7 (`consider`), that the planted-input harness should be
landed before Phase 8 rather than after. Not because it is wrong -- it
is already this plan's position, recorded under *Future work* with the
method and four hard-won constraints, and its figures are updated there
this round -- but because it is a `tools/` change this phase does not
make, and folding it in now would mean this pull request landing the
runbook and its test harness in one review. The three `none` items need
no change: item 9 is the statement of reason the file already carries,
and items 10 and 11 are disclosures this plan made deliberately.

**The carried planted-input harness is now 192 cases**, up from the
ninth round's 152. Five carried cases were repaired first, all of them
check 16's: `c16/7` asserted that neither grep reported the runbook,
which is the behaviour this round reversed, and `c16/2`, `c16/4`,
`c16/8` and `c16/9` mutated a pathspec this round rewrote -- the
self-exclusion mutation now runs the other way, putting the exclusion
back and watching the runbook go unread again. Forty new cases cover
this round: check 14's pathspec run from a subdirectory and then after
the shipped setup's `cd`, with the setup minus its `cd` as the control
and the guard outside a work tree as its own case; check 10 over four
mutated workflows, including an empty `permissions:` block that must
stay silent, with the old silent skip run beside it; check 7's arity
guard with the guard removed as the control, under `timeout`; check
16's baseline with a marker planted into the runbook as the fifth line;
and the exit condition's two lists compared mechanically rather than by
eye.

**Wave 1 was then run end to end as written, not read**, over the merge
base to the working tree so that the round's own changes were in the
range. Every one of wave 1's nine fenced blocks parses under `bash -n`,
no flag sits after a `--`, and nothing reports a finding: the setup
records `AUDIT_ROOT` equal to `PWD`; check 2 prints `10 suite(s): 190
passed, 0 failed` with a verdict exit of 0; check 6 prints its 34 rows,
its census and the clean verdict, with both controls planting their
defects; check 7 reports 15 assignments and 11 references, and its
control's `BAR`; check 8's inventory is the same nine `sudo` lines;
check 9 prints `workflows read: 9` with no `FORBIDDEN`; check 10 prints
three jobs read, the top level's `contents: read`, a line per job and
one `GRANTED` for `report-build-failures`, with no `UNSCOPED`, exiting
zero; check 11's inventory is the six lines of its baseline; check 12
reports `NO PATTERN FILE` on this host; check 13 reports a non-shallow
repository and 166 commits against 165 scanned, its inline control
failing for the reason the file documents and the container fallback
then reporting the one leak it plants; check 14 reports
`PUSH-AUDIT.md`; check 16 reports its four and four baseline lines from
this file and nothing from any other; and check 17 lists the three
touched documents. Checks 15 and 18 print nothing, which is the result
they are reporting.

`pre-commit run --all-files` passes all eight hooks and rewrites
nothing, and the suites are green at 190 checks across 10 suites. The
fleet's `push-audit` criterion reports `pass` against the branch,
mutation checked both ways: downgrading the embedded `source-file-size`
block to v1 and removing `AGENTS.md`'s reference each make it fail, for
the right reason. The runbook is 2,526 lines, up from 2,429 -- 97
lines, about seventy of them the reasoning for the four changes to the
checks and the rest the precondition paragraph and the setup's three
new commands. The statement of reason in "How to use this runbook" is
unchanged and still names the same seam.

**Eleventh review round: 1 fix, 1 document, 5 consider, 5 none** (from 1
fix, 1 document, 6 consider, 3 none). The `fix`, the `document` and four
of the five `consider` items were taken, one of those only in part. The
fifth was declined.

* **Check 9's dispatch-only gate was keyed on a file name, so a rename
  retired it in silence** (item 1, `fix`). The strongest gate in wave 1
  -- `image-build.yml` must be triggered by `workflow_dispatch` alone,
  because its job runs `build.sh` as root on a self-hosted runner whose
  key reaches the CI mesh -- fired inside `if
  path.endswith("image-build.yml")`. Rename or delete that workflow and
  the glob still read nine files, the inventory still printed nine
  trigger sets, nothing was `FORBIDDEN` and the check exited zero: the
  gate gone with no line of output to say so, which is the failure class
  the whole wave is arranged around. `DISPATCH_ONLY` is now a tuple of
  paths asserted present before the loop, so its absence is as loud as
  an empty directory. Sweeping the class found a second hole in the same
  conditional: `endswith` also accepted any path *ending* in the name,
  so a `sf-image-build.yml` would have been gated as though it were the
  workflow in question while the real one went unchecked -- the gate now
  compares the whole root-relative path, which is also what check 10
  does. The rest of wave 1's name-keyed readers were checked and all
  fail loudly: check 10 opens its path outright and raises
  `FileNotFoundError`, and checks 2, 3, 6, 7 and 8 hand `build.sh` and
  `tools/run-tests.sh` to shellcheck, awk and grep, which error on a
  path that is not there. That is recorded in the comment so the next
  reader does not re-derive it.

* **The statement of reason mis-apportioned the file's own length**
  (item 2, `document`). It said about 270 lines were wave 2's briefs and
  the ten embedded blocks together, with the rest wave 1. Measured on
  the shipped file the blocks alone are 270, wave 2 is about 750 and
  wave 1 about 1,550: the figure was the third round's, carried forward
  while the briefs grew, and it understated the one component a split
  could plausibly move. The paragraph now gives no apportionment at all,
  for the reason it already gives for not stating the total -- a figure
  written there is a baseline nothing bumps and nothing checks -- and
  points at `grep -n '^## '` instead, which prints the section
  boundaries and leaves the arithmetic to the reader. The third round's
  note above now says which half of the sentence was wrong rather than
  repeating it.

* **The setup fetched without a guard and never recorded what it
  resolved** (item 3, `consider`, taken). `git fetch origin` is there
  because `origin/develop` is a cached ref whose staleness widens the
  audit silently, and a failed fetch -- offline host, expired credential
  -- left that stale ref in place while the range totals stayed non-zero
  and plausible. The failure was loud on stderr and nowhere in the
  recorded evidence, and nothing pinned which commit the audit was
  actually scoped against. The fetch now carries an `|| echo` that says
  to stop, and `git rev-parse origin/develop` with its commit date are
  recorded beside `AUDIT_ROOT`: a sha and a date are comparable against
  the remote by eye, which is what makes the precondition observed.

* **Check 2 printed one counter and gated on another** (item 4,
  `consider`, taken). The census line printed `suites`, incremented only
  where a suite produced a usable count, while the floor of ten was
  checked against `markers`. A suite crashing before its verdict line
  therefore printed `9 suite(s)` with no `EXTRACTION FAILED` -- the
  verdict and the exit status were both right, but the number on screen
  was not the number the check gated on, and the exit condition sent an
  auditor to read the wrong one. The census now prints both figures and
  the exit condition names the marker count as the one the floor is
  checked against.

* **Check 5's diff-header rule could be triggered by content** (item 5,
  `consider`, taken). `/^(@@|\+\+\+ |--- |diff |index )/` cannot tell a
  real `--- a/path` header from a *removed* line whose own text begins
  `-- `, which the diff renders as `--- `. The buffer was then cleared
  by content, so a suppression whose rationale sat just above such a
  line printed as reason-free: the `-U1` misreading the ninth round's
  `delete p` was added to prevent, in a case that fix did not reach. The
  two file-header alternatives now carry their path prefixes. `@@`,
  `diff ` and `index ` stay unanchored, because a context line starts
  with a space and an added or removed one with its sign, so none of the
  three can occur as content at column zero -- and the `@@` before every
  hunk body is what keeps the buffer empty at the boundaries, which is
  the property the tightening had to not lose.

* **`check6` wrote `floor` into the auditor's namespace** (item 7,
  `consider`, taken in part). Wave 1 is run as a sequence of pasted
  blocks in one interactive shell, so a bare assignment inside a
  function is the auditor's variable; `local` now. The rest of the item,
  renaming `f`, `n`, `control`, `private_file` and `run_tests_log` to an
  `audit_` prefix, was not taken: `f` and `n` are assigned inside a
  `while` fed by a pipe, which bash runs in a subshell, so they never
  reach the caller at all -- verified, and carried as a case -- and the
  three that do leak are assigned before use by every consumer, under
  `:?` guards. Renaming five temporaries across four checks in a file
  nothing executes buys no reachable defect and risks one.

Declined: item 6 (`consider`), that wave 1's commands remain untested
fenced Markdown. The review states plainly that it is not blocking and
that the plan has declined it four times on consistent grounds; this is
the fifth, on the same grounds, and the item is already this plan's own
position under *Future work*, whose figures are updated this round. The
five `none` items need no change: items 8, 9, 10 and 11 are disclosures
this plan made deliberately, and item 12 says the plan may cite its own
figures freely, which is why the runbook does not.

**The carried planted-input harness is now 230 cases**, up from the
tenth round's 192. Eight carried cases were repaired first, all of them
cases this round's changes invalidated rather than broke: check 9's
`FORBIDDEN` now names the whole path, and two of its fixtures had no
`image-build.yml`, so the new presence assertion fired on input the case
was not about; check 2's four census assertions quoted the single-figure
line. Thirty-eight new cases cover this round: check 9's gate present
and satisfied, missing, renamed, and present under a near-miss name,
each with the control that shows the pre-round command passing the same
input; check 2's two-figure census against a crashed suite, with the
single-figure form as the control; check 5's removed `-- ` line above a
reason-free suppression, with the loose header rule as the control and a
second fixture asserting a real header still empties the buffer; the
setup's fetch guard against a fixture with an unreachable remote, with
the unguarded form as the control; and `check6`'s floor against a
`SENTINEL` the caller set, with the non-`local` form as the control.

**Wave 1 was then run end to end as written, not read**, over the merge
base to the working tree so that the round's own changes were in the
range. All nine fenced blocks parse under `bash -n`, and the baselines
hold: the setup records `AUDIT_ROOT` equal to `PWD` and now
`origin/develop` at `44fe26d` with its date; check 2 prints `10 suite
marker(s), 10 with a verdict: 190 passed, 0 failed` with a verdict exit
of 0; check 6 its 34 rows and both controls; check 7 15 assignments and
11 references, and its control's `BAR`; check 8 the same nine `sudo`
lines; check 9 `workflows read: 9` with no `FORBIDDEN`; check 10 three
jobs and one `GRANTED`; check 11 its six `set -x` lines; check 12 `NO
PATTERN FILE`; check 13 a non-shallow repository, 167 commits against
166 scanned, with the container fallback reporting the one leak it
plants; check 14 `PUSH-AUDIT.md`; check 16 its four and four baseline
lines from this file and nothing from any other; check 17 the three
touched documents. Checks 5, 15 and 18 print nothing.

`pre-commit run --all-files` passes all eight hooks and rewrites
nothing, and the suites are green at 190 checks across 10 suites. The
fleet's `push-audit` criterion reports `pass` against the branch,
mutation checked both ways again: downgrading the embedded
`source-file-size` block to v1 and removing `AGENTS.md`'s reference each
make it fail, for the right reason. The runbook is 2,605 lines, up from
2,526 -- 79 lines, most of them the reasoning for the five changes to
the checks. The statement of reason is the one place a figure was
removed rather than added.

**Twelfth review round: 2 fix, 7 consider, 1 none** (from 1 fix, 1
document, 5 consider, 5 none). Both `fix` items were taken, and six of
the seven `consider` items. The seventh was declined.

* **Check 7 read no `export` in `build.sh`, which is the one region
  the defect it exists for would recur in** (item 1, `fix`). The check
  hunts the #8/#22 shape -- a value interpolating a variable assigned
  further down -- and skipped every indented line, on the stated
  grounds that inside a function the order of the lines is not the
  order of execution. But indentation is not function scope. Every
  `export` in `build.sh` is indented, inside `build_one()`, which is
  where this file's convention puts them and where its own comment
  says `${cwd}` can only be known. The check's clean census of 15
  top-level assignments read as coverage of a region it never opened.
  Proven rather than argued: an `export` planted at :600
  interpolating a variable assigned at :701, both inside
  `build_one()`, exits 0 on the shipped command and is reported by
  the replacement.

  **The review's suggested fix was wrong on the real tree, and that
  is the finding worth recording.** Scoping each function body as its
  own ordered scope -- the reviewer's first option -- reports four
  things in `build.sh`, all correct code: `LOKI_URL` read at :232
  against the top level's :197, `stop_reason` read at :427 against
  :411, `LOKI_JOB` read in `push_log_to_loki()` against the env
  prefix `finish_run()` sets, and `staging` read in
  `prune_published()`. A function body is ordered, but a function
  also reads what its caller set, so ordering alone is not the test.
  The rule that holds is both halves: the reference precedes the
  assignment *and* the name is assigned nowhere else in the file.
  That reports the planted shape and none of the four. The blind
  spot it chooses -- a name another scope also assigns -- is named in
  the check's comment, which is this file's standard.

* **Two hardcoded workflow counts were already stale against the
  merge target** (item 2, `fix`). Check 9's comment said a rename
  would leave the glob "still reading nine workflows" and check 10's
  said "the other eight workflows"; `develop` has since dropped
  `renovate.yml` (#62), so on merge those read nine and eight against
  a tree of eight and seven. The sixth round removed the same figure
  from check 9's prose and the eleventh removed the file's length
  apportionment, both on the grounds that a number written in prose
  is wrong the moment it lands; these two copies survived both
  sweeps. Both are now derived words rather than figures. A sweep for
  the class found no third copy: the remaining numbers in the file
  are observed baselines the checks print beside them every run, not
  claims about what a glob would still read.

* **Check 7's assignment scan recorded `--flag=value` and text inside
  quotes** (item 8, `consider`, taken). Matching `NAME=` anywhere on
  a line recorded `env` from `--preserve-env=A,B` and `biosdevname`
  from a quoted kernel command line. Taken rather than deferred
  because it is the same code item 1 rewrote, and because reading
  function bodies multiplies the chance such a name collides with a
  real reference -- and a false assignment is not loud, it masks a
  later real finding for that name. The scan now removes quoted spans
  and anchors each name to a word boundary, while still reading a
  leading `export`/`declare`/`local`, the `A=1 B=2 cmd` chain, and an
  assignment inside a compound command such as
  `if ! staging=$(mktemp -d)` -- which the first anchored version
  lost, and which the controls caught.

* **Check 8's `--preserve-env` filter suppressed whole lines** (item
  5, `consider`, taken). `grep -v -- '--preserve-env'` dropped any
  line on which the string appeared, so
  `sudo apt-get update && sudo --preserve-env=X ./build.sh` was
  suppressed although its first `sudo` is unguarded; the two-sudo
  shape is already in the tree at `gitleaks.yml:35`. Now counted per
  invocation in awk rather than per line, with `-E` treated as a
  guard too, and the comment names what the filter can still hide.

* **Check 10's diff grep matched a fixed list of seven scope names**
  (item 3, `consider`, taken). `security-events: write` is live in
  `codeql-analysis.yml` and was not in the list, nor were `checks`,
  `deployments`, `statuses`, `discussions`, `pages`, `attestations`
  or `repository-projects` -- so a scope added to an existing
  `permissions:` block in a workflow the YAML parse does not read was
  reported by nothing. Replaced with a shape match on
  `key: read|write|none`, which the comment states over-matches and
  is therefore a report to read against the inventory rather than a
  verdict, the way check 9's diff grep already reads.

* **Check 1 enumerated the pre-commit hooks and the list was short**
  (item 9, `consider`, taken), missing `check-merge-conflict` and
  `check-added-large-files`, the second being the only thing between
  this repository and a committed image. It now says to read
  `.pre-commit-config.yaml` -- the same derive-don't-restate rule the
  shellcheck pin follows -- and lists today's eight anyway.

* **Check 12's `NO PATTERN FILE` branch did not explain itself under
  sudo** (item 10, `consider`, taken). The pattern file resolves
  through `$HOME`, which `sudo` without `-E` sets to `/root`, so a
  run under sudo reports the gap for a reason unrelated to whether
  the file exists. The branch now says so and names the variable that
  points at the right file.

* **The exit condition's check list was not "in the same order" as
  the preamble's** (item 6, `consider`, taken): the preamble groups
  by reporting style and the exit condition sorts numerically. The
  membership matched, which is the property that matters, but the
  sentence existed to support an eye-diff. It now says "as a sorted
  set".

Declined: item 4 (`consider`), that wave 1's commands remain untested
fenced Markdown. The review says in terms that it asks for no change
here and that the recorded ordering is sound; this is the sixth
decline on the same grounds, and the item is this plan's own position
under *Future work*, whose figures and cases are updated this round.
The one `none` item records that the file is past 1,500 lines with its
statement of reason in place, which needs no change.

**A defect this round's own change introduced, and the floor that
caught it.** The first version applied the existing floor to the sum
of the top level and the function bodies. That sum is met by the
function bodies alone, so a top-level scan that stopped reading would
have passed behind a census that looked healthy -- this wave's failure
class wearing the census as cover. There are now two floors, 20 and
120, and `build.sh` reports 15 and 11 at the top level and 133 across
eight function scopes. Two further reports exist for the same reason:
a line that looks like a function opener but was not scoped fails the
check, the loose and strict counts being derived separately so that a
drift in the strict pattern is reported rather than inferred, and a
function body never closed at column zero fails because its lines
were read and never checked.

**Check 7 carries a second control**, the round's own shape: an
`export` inside a function body interpolating a variable assigned
later in the same body, beside a global the caller sets and the body
defaults. It must report `laterv` and say nothing about `GLOBAL` --
a report of `GLOBAL` means the "assigned nowhere else" half has gone,
and silence altogether means function bodies are not being scoped at
all, which is what the check did before.

**Thirteen mutations were run against check 7**, each one killed: the
original top-level shape; the same shape inside a function body; that
shape planted in the real `build.sh` inside `build_one()`; a
caller-set global read before its in-function default, which must stay
silent; `--flag=value` and quoted `x=1`, which must not record
assignments; an assignment inside a compound command, which must be
read; a function opener the strict pattern cannot see; a function body
never closed; the heredoc, comment and tab-terminator skips the
earlier control covers; an unclosed heredoc; and each of the two
floors against an impossible value. The suite is this round's, not an
extension of the carried 230-case planted-input set, which lives out
of tree and was not in this session.

**Wave 1 was then run end to end as written, not read**, over the
merge base to the working tree so that the round's own changes were in
the range. All ten fenced blocks parse under `bash -n`, and the
baselines hold: the setup records `AUDIT_ROOT` equal to `PWD` and
`origin/develop` at `44fe26d` with its date; check 2 prints 190
passed, 0 failed across its ten suite markers; check 6 its 34 rows
and both controls; check 7 `build.sh` clean with its nine census
lines and both controls reporting their planted defect; check 8 the
same nine `sudo` lines and nothing from the per-invocation diff scan;
check 9 `workflows read: 9` with no `FORBIDDEN` -- nine because the
branch is not rebased onto the `develop` that dropped `renovate.yml`,
which is the staleness item 2 was about; check 10 three jobs and one
`GRANTED`; check 11 its six `set -x` lines; check 12 `NO PATTERN
FILE` with its new sudo note; check 13 a non-shallow repository, 167
commits scanned, the native binary absent and the container fallback
reporting the one leak it plants; check 14 `PUSH-AUDIT.md`; check 16
its four and four baseline lines from this file and nothing from any
other; check 17 the three touched documents. Checks 5, 15 and 18
print nothing.

`pre-commit run --all-files` passes all eight hooks and rewrites
nothing, and the suites are green at 190 checks across 10 suites. The
fleet's `push-audit` criterion reports `pass` against the branch, and
is not a no-op on it: downgrading the embedded `source-file-size`
block to v1 makes it fail, naming the block and the version. The
runbook is 2,792 lines, up from 2,605 -- 187 lines, most of them the
reasoning for the five changed checks and the two new controls. The
statement of reason needed no edit, because the eleventh round took
the figures out of it.

**Thirteenth review round: 1 fix, 7 consider, 2 none** (from 2 fix, 7
consider, 1 none). The `fix` item was taken, and three of the seven
`consider` items. Four were declined.

* **Check 10 exited zero on `permissions: read-all`, in the check
  whose own comment says the level is not the gate** (item 1, `fix`).
  `grants()` reduces the blanket string form to the synthetic key
  `(all)`, and `reach` then tested `eff[k] == "write-all"` alone. So
  a top level, or a build job, carrying `read-all` printed its census
  line, matched nothing, `continue`d, and exited zero -- while
  granting the build job `issues: read`, which the comment four
  paragraphs above says is still the question this check asks. A
  check reading clean on the input it says it would flag is the one
  failure class the whole file is arranged around, and this is the
  second round running in which the check that found it was the
  file's own stated rule read against its own code.

  **Sweeping the class found two more shapes behind the reported
  one.** The reported fix is a word list of two, and a word list was
  the defect rather than its length: `permissions: read-everything`,
  or any blanket word GitHub adds later, cleared the job just as
  `read-all` did; and a `permissions:` value that is neither a
  mapping nor a string -- a list, a number -- becomes
  `(unreadable)`, whose `repr` is a string that matched no word
  either, so a value the check could not read cleared the job it
  could not read it for. Both are the direction the runner
  classifier directly above already rejects: be loud about a shape
  it could not classify rather than clear a job it never read. The
  fix is therefore keyed on the two synthetic names `grants()` gives
  the shapes it could not reduce, not on a list of words, so a new
  blanket word is reach with no edit here. The baseline does not
  move: `image-build.yml`'s top level is `contents: read`, a mapping,
  so the shipped tree prints the same three job lines and the same
  one `GRANTED` it did before, byte for byte.

* **`workflow_call` added to check 9's diff grep, and not to
  `FORK_WRITABLE`** (item 2, `consider`, taken). It is the third
  route fork-authored code takes to a job -- a reusable workflow runs
  with its caller's trigger and context -- but forbidding it outright
  would be wrong, because `ci.yml` legitimately calls one. So the
  grep reports it and the comment says how to read a hit: which
  workflows may now invoke the file, read against the trigger
  inventory the first command printed, with the gate being the
  caller rather than this line. `image-build.yml` needs none of it,
  its dispatch-only test being an equality against
  `["workflow_dispatch"]`, so what this covers is the other eight.
  No workflow carries the trigger today, and the grep reports the
  same nothing over the audit range that it did before.

* **Check 2's suite-marker pattern anchored to what `run-tests.sh`
  actually emits** (item 6, `consider`, taken). The awk keyed on
  `/^=== /`, which is a prefix a suite's own output can produce, so
  the marker count the floor of ten is checked against was
  inflatable by the thing being counted. Demonstrated rather than
  argued, on a planted log built from the real one: delete
  `test-verify-release.sh` and have a surviving suite print
  `=== group: credentials` with a per-group count under it, and the
  shipped awk reports ten markers, nine with a verdict, no
  `EXTRACTION FAILED`, and `EXTRA COUNTS: group:` against a name
  that is not a suite -- an auditor sent to debug `test-publish.sh`
  while a deleted suite goes unmentioned. The anchored pattern,
  `/^=== test-[^[:space:]]+\.sh$/`, is the runner's own `test-*.sh`
  glob translated, reports nine markers and the floor breach that
  names the real condition, and makes `name = $2` right by
  construction because the pattern forbids a space.

* **The runbook opens with an H1 rather than a greeting** (item 3,
  `consider`, taken). Its first two lines were "Thanks for your work
  on this. I appreciate it. Some final checks before I push." --
  session framing, carried in from how the file was first drafted,
  addressed to somebody who is not the reader arriving from the
  `AGENTS.md` link. Every other document here opens with a single
  `#` title, and the file had none for an outline or a nav to key
  on. Replaced with `# Push audit` and a sentence saying what the
  file is. Neither grep in check 16 gains a line from it, and the
  embedded blocks are untouched, so the fleet criterion is
  unaffected.

* **Four declined.** The pattern file for check 12 (item 4) is a
  precondition for Phase 8 rather than a change here, and writing it
  needs the deployment's own names; the runbook already prints the
  gap and says `SF_AUDIT_PRIVATE_NAMES` is how to point at a file
  elsewhere. The non-trusting shellcheck pin (item 5) is already
  disclosed in the comment above it, which says to read the rev
  before running the install against a branch that is not your own,
  and the derived form is correct for the pre-push use this file is
  written for. The file's length (item 8) asks for no change and
  names the same seam as item 7. And item 7 itself, the wave-1
  regression test, is declined for the seventh round on the same
  grounds: this phase touches no `tools/` code. The round's cases
  are added to the item's starting set below.

* **The commit history is per-round rather than the three the step
  plan names** (item 9, `consider`, recorded rather than squashed).
  Kept deliberately: thirteen rounds of fixes squashed into "Write a
  pre-push audit runbook." would discard the only record of which
  defect each change answers, and the reasoning in those messages is
  the same reasoning these notes exist to keep. The runbook's
  management checklist line -- "Commit history is clean: no fixups
  that should be squashed" -- is answered here rather than left
  silently true: these are not fixups, each is independently
  reviewable, and the history was already rebuilt once deliberately
  (to remove the `AKIA` literal from the seventh round).

**Thirteen cases were run against check 10**, as a planted-input
harness over a copy of the real `image-build.yml`: `read-all` at the
top level and on the build job, `write-all` at the top level, an
unrecognised blanket word, a list and an integer as the
`permissions:` value, `issues: read` and a flow-mapping `issues:
write` on the build job, `permissions: {}` granting nothing, no
`permissions:` key anywhere, `read-all` on the *hosted* job which
must be `GRANTED` and not `FORBIDDEN`, and no jobs at all. Six failed
against the shipped command -- the reported shape, the job-level
`read-all`, the unknown word, both unreadable values, and the hosted
`read-all` -- and all thirteen pass against the fix. Check 2 carries
two planted logs built from the real one, the inflating case above
and the same case without the deletion.

**Wave 1 was then run end to end as written, not read**, over the
merge base to the working tree so that the round's own changes were
in the range. All ten fenced blocks parse under `bash -n`, and every
baseline holds: check 2 prints 190 passed, 0 failed across its ten
suite markers under the anchored pattern; check 6 its 34 rows and
both controls; check 7 `build.sh`'s 15 top-level assignments plus 133
across eight function scopes, with both controls reporting their
planted defect; check 8 the same nine `sudo` lines; check 9
`workflows read: 9` with no `FORBIDDEN` and nothing from the widened
diff grep; check 10 three jobs, one `GRANTED`, no `FORBIDDEN`; check
11 its six `set -x` lines; check 12 `NO PATTERN FILE`; check 13 a
non-shallow repository, 169 commits, the native binary absent and the
container fallback reporting the one leak it plants; check 14
`PUSH-AUDIT.md` alone; check 16 its four and four baseline lines from
this file and nothing from any other; check 17 the three touched
documents. Checks 5, 15 and 18 print nothing.

`pre-commit run --all-files` passes all eight hooks and rewrites
nothing, and the suites are green at 190 checks across 10 suites. The
fleet's `push-audit` criterion reports `pass` against the branch, and
is not a no-op on it, mutated both ways: removing the `AGENTS.md`
reference and downgrading the embedded `source-file-size` block to v1
each make it fail, naming the right thing. The runbook is 2,841
lines, up from 2,792 -- 49 lines, almost all of them the reasoning
for the three changed checks. The statement of reason needed no edit,
because the eleventh round took the figures out of it.

**Fourteenth review round: 3 fix, 1 document, 4 consider, 4 none**
(from 1 fix, 7 consider, 2 none). All four `fix` and `document` items
were taken, and two of the four `consider` items. **Every one of the
three `fix` items was a defect in code an earlier round added**, which
is the signal the round was read for as much as the items themselves;
see the stop decision at the end.

* **The exit condition named three floors while check 7 shipped two**
  (item 1, `fix`). The twelfth round split check 7's floor in two --
  20 for the top level, 120 for the function bodies -- precisely
  because a single floor on their sum could be met by the function
  bodies while the top level read nothing. It did not update the exit
  condition, which still named the floors of 10, 30 and 20 and the
  census of 15 assignments with 11 references they are set under. The
  function-body floor and its census of 133 across eight scopes
  appeared nowhere in the gate, so an auditor reading the exit
  condition literally -- which this file insists is the right way to
  read it -- would check one of check 7's two floors and pass wave 1.
  A gate whose stated baseline does not match what the command
  enforces is the defect class the file keeps catching in its own
  commands, and this time it was in the gate itself. The clause now
  names all four floors and both censuses, and says check 7 fails
  below either of its two on its own, with the reason the split
  exists.

* **Check 7 printed its findings in gawk hash order** (item 2,
  `fix`). The `END` block walked `for (k in asgn)`, whose order gawk
  leaves unspecified. The fifth round removed exactly this from check
  6 on the recorded grounds that a non-deterministic order makes a
  control's expected output non-comparable and cries wolf every time
  an auditor compares strictly -- and check 7 was written with the
  defect still in it. It does not bite on the shipped controls
  because each plants a single finding, which is also why no control
  could have caught it. The keys are now recorded in an `aorder`
  array at first assignment, as check 6 records its own, and walked
  in that order. Verified against a planted file with four
  late-assignment findings: the ordered walk prints them in file
  order (`zulu`, `yankee`, `xray`, `whisky`) and the hash walk prints
  `yankee`, `whisky`, `xray`, `zulu` on this host.

* **check7 leaked its loop variable, falsifying check 6's comment**
  (item 4, `fix`). Check 6's `local floor` carries the comment that a
  bare assignment inside a function writes to the auditor's namespace
  "and this is the only shell assignment in wave 1 that does so from
  inside a function". The floor guard in check7 is
  `for a in "$1" "$2"`, which assigns `a` inside a function with no
  `local` and leaves it set in the interactive shell wave 1 is pasted
  into -- measured at `a=0` after a call. Trivial in effect, and the
  claim is the stated reason the `local` is there. check7 now
  declares `local a`, and check 6's comment says what is true and
  re-derivable: those two are every assignment wave 1 makes from
  inside a function body that could reach the auditor's shell, and
  `audit_private_hits` assigns `n` inside a `while` on the right of a
  pipe, which bash runs in a subshell, so it cannot.

* **The redaction rule was scoped to check 12 while seven other
  checks print diff lines verbatim** (item 3, `document`). Check 12
  argues that only a path and a count may leave the auditor's
  machine, because the audit record ends up in a pull request on a
  public repository, and puts the reduction in the command because
  this file does not ask an auditor to remember to redact a paste.
  But checks 5, 8, 11, 15, 16 and 18 and 2a's grep all print matched
  or added diff lines, and a private hostname or a deployment path on
  such a line reaches the same public record through any of them. The
  rule was right and its scope was narrower than the risk. The
  wave-1 preamble now says so beside the diff-grep line-number
  paragraph: check 12's discipline is the floor for every check here,
  the recorded output of any of them is read before it goes anywhere
  public, and only check 12 can put the reduction in the command
  because only check 12 knows which of the lines it printed are the
  private ones.

* **Check 7's loose/strict cross-check could fire on a correct
  function** (item 5, `consider`, taken as a one-line pattern
  change). The strict opener pattern accepts whitespace between the
  parens; the loose one required them adjacent. So `foo ( ) {` is
  scoped correctly and yet makes `loose` zero against one scope, a
  hard `EXTRACTION FAILED` whose message says the scoping drifted
  when it had not. `build.sh` is clean today at 8 against 8, and the
  direction is the loud one, but a check that fires on a correct file
  is the kind an auditor learns to wave through -- which is this
  file's own argument. The two patterns now differ in anchoring and
  in requiring a name rather than in paren spacing, which is the
  independence the cross-check wants, and the relaxation was checked
  not to blind it: an indented ` indented () {` still reports.

* **Check 16's baseline named a line inside a verbatim shared block**
  (item 6, `consider`, taken as one sentence). The fourth line of the
  suppression grep's four-line baseline is 2c's `audit-ok` block,
  which 6b copies byte for byte and may not edit, so a fleet bump
  rewording that sentence moves this repository's baseline through a
  path nobody here controls. The baseline paragraph now says to
  re-derive it from the canonical block rather than report it.

* **Declined: the file's size argument should recite its own growth**
  (item 7, `consider`). The suggestion is either to land the
  `tools/test-push-audit.sh` extraction before Phase 8 -- which is
  recorded future work and a `tools/` change this phase does not make
  -- or to have the statement of reason say it was first argued at
  ~1,500 lines and the file has since roughly doubled. The second is
  declined on the file's own rule: the eleventh round took the
  figures out of that statement because they rot on the next edit,
  and a line reciting a past line count rots the same way. The seam
  is named and the extraction is scheduled, which is what the block
  asks for.

* **Declined here: preserve the 230-case planted-input harness**
  (item 8, `consider`). The point is right and is not this PR's to
  take: the harness lives outside the tree and landing it is a
  `tools/` change with its own pull request. It stays recorded under
  Future work, which this round extended with the eight mutations and
  the three new properties they pin.

**This round's changes were verified by mutation, eight of them,
every one killed.** The hash-order walk restored, with a forced gawk
traversal as the second attempt; `local a` dropped, which leaks
`a=0`; the adjacent-paren loose pattern restored, which reports
`EXTRACTION FAILED: 0 line(s) look like a function opener but 1
scope(s) were entered` against a correct `foo ( ) {`; the relaxed
pattern still catching an opener the strict one cannot see; each of
check 7's two floors against an impossible value, and both at once,
which produce two independent failure lines rather than one masking
the other; and the census the exit condition now quotes read back off
the tree. The mutation script extracts `check7()` by its own
boundaries rather than by line number, and mutates a copy outside the
tree, so nothing it does can leave the working tree changed.

**A constraint the round found, and the reason it is recorded rather
than just fixed.** The first version of the ordering comment put an
apostrophe inside check 7's awk program, which is single-quoted in
the shell: the block stopped parsing, which is loud, and it was found
by running the extracted block rather than by reading it. A pair of
apostrophes would not be loud -- it hands the span between them to
the shell, where a `$` or a backtick would expand before awk ever saw
the program. That is this file's own failure class reached through its
comments, so the wave-1 preamble now states the rule, and editing a
comment in one of those two programs is named as the way it happens.

All ten fenced blocks parse under `bash -n`. Check 6 reports its 34
dispatch blocks with the clean verdict and its control the documented
UNPAIRED / MULTIPLE / UNVERSIONED, census of five and two MISMATCH
lines; check 7 reports `build.sh` clean with its nine census lines --
15 top-level assignments and 11 references, 133 across 8 function
scopes, unchanged -- and both controls their single planted finding
and nothing else. Check 16 still reports exactly four and four
baseline lines from this file and nothing from any other, which the
round's own additions were written to keep: the `audit-ok` mention
added to check 16's paragraph carries no colon, and the `sudo` and
`set -x` mentions added to the preamble are inside backticks and
outside those checks' pathspecs. Check 15 reports nothing, and the
file's ten over-120-column lines are the same ten it had before.

`pre-commit run --all-files` passes all eight hooks and rewrites
nothing, and the suites are green at 190 checks across 10 suites. The
fleet's `push-audit` criterion reports `pass` against the branch and
is not a no-op on it, mutated both ways again: removing the
`AGENTS.md` reference and downgrading the embedded `source-file-size`
block to v1 each make it fail, naming the right thing. Every hunk of
this round is above line 2000 and the first shared block begins at
2180, so none of it reached a block. The runbook is 2,899 lines, up
from 2,841.

**The review loop stops here.** Fourteen rounds have produced 49
`fix`-level defects, and the per-round count has been flat at three
to four for the last four rounds rather than falling. More to the
point, all three of this round's `fix` items were defects in code an
earlier round added -- the twelfth round's floor split, the fifth
round's ordering fix applied to check 6 and not to check 7, and a
comment an earlier round wrote claiming a uniqueness it did not have
-- while the diff has grown from 1,282 lines to 2,899. That is the
generator-loop signature: the reviewer reviews whatever is in the
diff, including the code the last round told it to add. The remaining
items are `consider`, both declined ones are recorded above with
where they go, and the thing that would actually change the defect
rate is the `tools/test-push-audit.sh` harness, which is its own pull
request. No re-review was requested.

### Phase 7. A regression test for the wave-1 commands

Status: Complete
Effort: high. Model: opus for 7a, 7b and 7c, which write and debug
the harness and then change the runbook on what it proves; sonnet
for 7d, which is a mode assertion and a documentation line. Review
effort: high -- this phase exists because a green static check
proved less than it looked, and a harness with the same property
would be worse than none. Planned 2026-12-06.
Depends on: Phase 6, landed as a2fdcb6 (#61). Phase 8 runs the
commands this phase tests, so it waits on this.

Make `PUSH-AUDIT.md`'s wave-1 commands executable by something
other than a reviewer reading them.

They are fenced Markdown. `pre-commit`, shellcheck and
`tools/run-tests.sh` never run them, so the only control over
them has been Phase 6's manual run, repeated once per review
round. Across fourteen rounds that control found **forty-nine**
`fix`-level defects in those commands -- 6, 4, 3, 1, 5, 3, 1, 3,
3, 3, 6, 4, 4 and 3 -- and almost every one was a check reporting
clean on input it should have flagged. That is the single failure
class the runbook is organised around, and it is the one a
reviewer is worst at seeing, because a command that prints
nothing looks the same whether it found nothing or read nothing.

Phase 8 runs these commands for real, over sixteen code-bearing
landings and five read thin, and
publishes a verdict on two years of this repository's work. The
defect rate above is the rate at which a hand-checked command is
wrong, so the audit Phase 8 produces is only as trustworthy as
the last review round happened to leave the commands. This phase
is the difference between an audit and the appearance of one.

#### Scope

In scope:

* `tools/test-push-audit.sh`: a new suite under `tools/run-tests.sh`'s
  `test-*.sh` glob that extracts each fenced wave-1 block from the
  shipped `PUSH-AUDIT.md` and runs it against a fixture repository
  planting the defect that check exists for.
* The planted-input cases Phase 6 accumulated and never landed: the
  thirteenth round's thirteen cases against check 10's permissions
  parse and two planted `run-tests.sh` logs against check 2, the
  fourteenth round's eight mutations against check 7, and the
  twelfth round's three named shapes. See the survey below for
  where they are and when they expire.
* Whatever the harness proves wrong in the shipped wave-1 commands,
  fixed in `PUSH-AUDIT.md`. A command the harness catches is a
  defect in the runbook, and this is the phase that owns it (D7
  bounds how far that goes).
* shakenfist/images#64: assert that every `elements/*/*.d/*` hook is
  committed executable. It lands here because a mode assertion in a
  `tools/` suite runs in CI on every pull request, which is what the
  issue asks for and what a once-before-a-push runbook cannot give
  it.

Out of scope:

* **Running the audit.** That is Phase 8. This phase's own landing
  then sits inside the range Phase 8 reads, which is the same split
  Phase 6 took and for the same reason.
* **Shortening `PUSH-AUDIT.md` by moving the commands into the
  script.** Future work names this as the seam that would bring the
  file back under 1,500 lines, and it is a different change: a
  harness reads the fenced blocks where they are, while shortening
  rewrites what an auditor reads. D2 keeps the runbook as the source
  of truth. The seam stays recorded under future work.
* **Wave 2.** The four briefs carry no commands, so there is nothing
  to execute and nothing to regress.
* **The `~/.sf-audit-private-names` pattern file.** Operator input,
  and Phase 8's precondition; recorded in Phase 8's section.
* **Any change to `build.sh`, `elements/`, the workflows or
  `block-device-compat.yaml`.** This phase adds one `tools/` script
  and edits `PUSH-AUDIT.md`; no line of the build changes. The
  element hooks are read for their mode and not otherwise touched.

#### What the survey found

Surveyed 2026-12-06 against `origin/develop` at a2fdcb6.

**Nothing this phase depends on was misstated, but the material it
builds from is not where the plan implies.** Future work says the
extractor "exists and has been carried through three rounds", and
so does "a 230-case planted-input set", which reads as something
in the repository. Neither is: `tools/` has no audit script
(`ls tools | grep -i audit` is empty) and never had one. They live
in Claude session scratchpads under the temp tree, which are reaped
after fourteen days idle. What survives, and when it goes:

| Material | Where | Reaped |
|---|---|---|
| Round 14: ten extracted blocks, `check7.sh`, `mutate-round14.sh`, a byte-identical `PUSH-AUDIT.md.bak` | `s/142461599758/scratchpad` | 2026-12-18 |
| Round 13: ten extracted blocks, a concatenated `wave1.sh` driver and its log, case dirs `c2`, `c9`, `c10` with `check10{,-before,-after}.py` and `harness.sh` | `s/933633871367/scratchpad` | 2026-12-18 |
| Step 6a: `verify-push-audit.py`, the first `wave1.sh` | the `images` project scratchpad, `d044c471-...` | 2026-12-12 |

All three were copied out on 2026-12-06, before anything was
planned, into this session's scratchpad under `phase07-harvest/`.
That copy is itself in the temp tree and buys weeks rather than
safety; 7a's first act is to bring what it needs under version
control.

Two things make the harvest better than a fresh start. Round 14's
`PUSH-AUDIT.md.bak` is byte for byte the shipped file, so its ten
extracted blocks are an extraction from the current runbook rather
than from a draft -- the extractor is proven against exactly the
input 7a has to handle. And round 13's `wave1.sh` is the whole of
wave 1 concatenated with an `AUDIT_RANGE` exported at the top,
which is the shape of the driver Phase 8 needs as well.

Three smaller findings:

* **Wave 1 is eighteen checks in nine fenced blocks.** The mapping
  is not one to one, so a harness keyed on check numbers and an
  extractor keyed on fenced blocks disagree by construction. 7a
  picks one and says which. (This item first said ten. The file
  holds ten fences, but the tenth, at lines 2287-2291, is wave 2's
  own command for brief 2a and sits after the `## Wave 2` heading at
  2070. Corrected 2026-12-06 by 7a, which found it while proving its
  extraction against the harvest. Wave 1 never held ten: walking
  Phase 6's commits, it was eight fences until 3922277 and nine from
  there on, while the file's total went nine to ten. So the later
  rounds' "all ten fenced blocks parse under `bash -n`" counts the
  whole file, which is what they ran, and the earlier rounds' "wave
  1's nine fenced blocks" counts the wave; both are right and only
  this item was wrong.)
* **`tools/run-tests.sh` reports ten suites, and its last line is
  not a total.** The run ends `24 passed, 0 failed.` followed by
  `All suites passed.`, and the 24 belongs to the final suite only.
  Check 2's floor is ten suites, counted from the per-suite
  markers. A brief that reads 24 as the total will write the wrong
  assertion.
* **Issue #64 is a missing guard, not a live defect.** All eleven
  element hooks are `100755` today, so 7d's case has to plant the
  `100644` itself to have anything to catch.

**Corrections made to Phase 8's section as part of this phase's
planning commit**, so the next reader does not trip over them: the
present-tense claim that there is "still no `PUSH-AUDIT.md` here";
#22's merge date, which read 2026-10-24 and was 2026-10-20 (the
24th is #23's); "plus whatever Phase 6 lands", now a2fdcb6 (#61);
the three landings after 4444246 that the range list stopped
before; the carve-out fallback that Phase 6 landing made moot; #15
described as filed when it is a pull request that fixed the leak;
and the two preconditions and the range-splitting rule, which
existed only inside Phase 6's review notes. Phase 8's range list
and status were already corrected once, by Phase 6's survey on
2026-11-28; this is the second pass over the same paragraph, which
is itself the argument for the audit reading the plan rather than
trusting it.

#### Decisions

**D1. The harness is its own phase, ahead of the audit, rather than
a step inside it.** The operator chose this on 2026-12-06 over two
alternatives: one phase that builds the harness and then runs the
audit, and leaving the harness as future work. Two reasons it is a
phase. An audit that ran in the same phase would be reading code
that phase had just written, which is the weakest possible
arrangement for the one check the plan ends on. And the push audit
block requires the audit to be the last row of the table, so work
that must precede it cannot live inside it.

**D2. The harness extracts from the shipped `PUSH-AUDIT.md`; it does
not keep its own copy of the commands.** A copy drifts, and a
drifted copy that passes is precisely the failure class this phase
exists to catch, one level down. The runbook stays the source of
truth and the suite stays its reader. The cost is that the
extractor has to track the file's fencing, which D4's
unresolved-signature rule turns into a failure rather than a
vacuous pass.

**D3. The runbook is not shortened in this phase.** See scope. The
1,500-line statement of reason Phase 6 wrote still stands, and
moving commands out would invalidate it in the same change that
adds a harness -- two arguments a reviewer would have to untangle
at once.

**D4. The suite builds its own fixture repository and never reads
`origin/develop`.** `tools/run-tests.sh` globs `tools/test-*.sh`,
so whatever lands there runs in CI under `actions/checkout`'s
shallow detached clone, where `origin/develop` is absent and a
range against it is empty -- and an empty range is what every one
of these checks reads as clean. Four constraints Phase 6's rounds
learned the hard way, each of which must hold:

* every fixture commit needs a guard that refuses a tree outside
  the fixture directory;
* an unresolved signature fails its case rather than passing
  vacuously;
* a mutation is a literal replacement that exits non-zero when it
  does not apply -- bash parameter substitution reads its pattern
  as a glob and fails silently when the command text moves, and a
  mutation that misses makes its case pass for nothing;
* every mutant runs under `timeout` with a stdin that will not
  block, because a mutant that removes a guard against reading
  stdin hangs by design; a timeout counts as the case passing.

**D5. #64 lands here rather than waiting for a plan of its own.**
It is one assertion over eleven files, it belongs to the same
"nothing executes this" family as the wave-1 commands, and Phase
6's eighth round already declined it as a nineteenth fenced block
on the grounds that a `tools/` suite is the right home. The issue
is closed from this phase's pull request body.

**D6. The harvest is brought under version control in 7a, before
anything is built on it.** It expires on dates this plan names, and
a phase whose inputs are reaped mid-flight restarts from the
runbook's text. What lands is the planted inputs and the mutation
list, not the scratch logs.

**D7. A command the harness proves wrong is fixed here; a check the
harness proves misconceived is recorded for Phase 8.** The
distinction bounds the phase. Changing a grep that misses a shape
it claims to cover is this phase's work. Concluding that a check
asks the wrong question is a finding, and findings are Phase 8's
pull request, per the push audit block. Without this line the
phase becomes review round fifteen and has no end.

**D8. The suite covers wave 1 only.** Wave 2 is four prose briefs
with no commands in them. The one executable thing about wave 2 --
that each brief opens with a literal range line the management
session substitutes -- is already checked by the runbook's own
instruction and by 2a's command failing at the shell, and a test
for prose is a test for the file not having been edited, which is
what the shared-block extraction diffs already do.

#### Step plan

| Step | Effort | Model | Isolation | Brief for sub-agent |
|------|--------|-------|-----------|---------------------|
| 7a | high | opus | none | **Land the harvest, then write the extractor and the suite skeleton.** Read first: `PUSH-AUDIT.md` wave 1 in full (lines 153-2069, eighteen checks in nine fenced blocks; the file's
tenth fence belongs to wave 2), `tools/run-tests.sh` (the `test-*.sh` glob and how a suite reports), and two existing suites for house style -- `tools/test-build-dispatch.sh` and `tools/test-freshness-issue.sh`. The harvested material is at `/srv/nobackups/claude-tmp/claude-1000/s/990544340816/scratchpad/phase07-harvest/`: `round14/` has ten extracted blocks plus a `PUSH-AUDIT.md.bak` that is byte for byte the shipped file, `round13/` has a concatenated `wave1.sh` driver and the `c2`, `c9` and `c10` case dirs. Start by copying the planted inputs and the mutation list you will need into the worktree under `tools/` fixtures -- not the scratch logs (D6). Then write `tools/test-push-audit.sh`: extract each fenced wave-1 block from `PUSH-AUDIT.md` (compare your extraction against `round14/blocks/block-0*.sh`, which must come out identical because the `.bak` is the same file -- that equality is your proof the extractor works), build a fixture git repository under a temporary directory, and run **one** case end to end to establish the shape. Follow D4 exactly: a guard on every fixture commit refusing a tree outside the fixture directory; an unresolved signature fails the case; mutations are literal replacements that exit non-zero when they do not apply; every mutant under `timeout` with a non-blocking stdin, a timeout counting as the case passing. Say in your report which of check number or fenced-block number the suite is keyed on and why, because they are eighteen against nine and the choice shapes 7b. Do **not** port the rest of the cases, change `PUSH-AUDIT.md`, or touch `build.sh`, `elements/` or the workflows. Verify: `bash -n tools/test-push-audit.sh`; the pinned shellcheck (`shellcheck-py==0.11.0.1`, `shellcheck -x`) clean, because `.pre-commit-config.yaml` covers `^(tools/.*|build\.sh)$`; `tools/run-tests.sh` reports eleven suites and passes; and the same under a shallow detached clone (`git clone --depth 1 file://$PWD`, checkout the sha, run the suite) to prove D4. Note that `run-tests.sh`'s last count line is the final suite's, not a total. |
| 7b | high | opus | none | **Port the carried planted-input cases.** Depends on 7a's keying choice; read its report and its suite first. The cases, with where they are: round 13's thirteen against check 10's permissions parse (`round13/c10/harness.sh`, with `check10-before.py` and `check10-after.py` showing which six failed against the shipped command -- cover the blanket string form in both directions, `FORBIDDEN` on a self-hosted job and `GRANTED` on a hosted one, a blanket word the parse does not recognise, a `permissions:` value that is neither mapping nor string, and the shapes that already worked so the fix cannot regress); round 13's two planted `run-tests.sh` logs against check 2 (`round13/c2`, a suite whose own output contains a line beginning `=== `, which inflated the marker count the floor of ten is checked against); round 14's eight mutations against check 7 (`round14/mutate-round14.sh` and `check7.sh`, including the first multi-finding fixture wave 1 has had -- four late-assignment findings in one file, which is the only input that can tell a file-order walk from a hash-order one -- plus the finding order, the two floors failing independently, and a function written `foo ( ) {` not failing the opener cross-check); and the twelfth round's three named shapes (an `export` inside a function body whose dependency is assigned later in the same body; the same shape where the name is also assigned at the top level, which must stay **silent**; and a permission scope outside check 10's old name list, such as `security-events: write` added to an existing `permissions:` block). Both of round 13's suites build their input from the real tree -- a fixture `image-build.yml` copied and edited, a log captured from a real run and then mutated -- and that is a constraint to keep, not an accident. State the final case count and, for each case, which check it exercises and whether it is expected to find something or to stay silent; a case that cannot be resolved to a signature fails rather than passes. Report any case you could not port and why. Do **not** change `PUSH-AUDIT.md` here -- a case that fails because the shipped command is wrong is 7c's input, and you should leave it failing and say so. |
| 7c | high | opus | none | **Fix the wave-1 commands the harness proves wrong.** Input: 7b's list of failing cases. For each, decide whether it is a defect in the command or a defect in the case, and say which -- a case that encodes a misreading of what the check promises is the case's bug. Fix the commands in `PUSH-AUDIT.md`, in place, inside their fenced blocks, keeping the comment above each check that records which blind spot it chose; the embedded shared blocks are **untouchable** (ten of them, `grep -c 'shared-block:'` must stay 10 and each must still diff empty against its canonical file). Respect D7's bound: a grep that misses a shape it claims to cover is yours to fix; a check that asks the wrong question is a finding to record under an *Execution notes* heading in this phase's section for Phase 8 to carry, not to redesign here. Every flag goes before `--`, never after it. No command may name `master` or `origin/master`. After each fix, re-run the case that caught it and the whole suite, and in the commit message name, per fix, the case that caught it and what the command did before. Verify: `tools/run-tests.sh` passes; `pre-commit run --all-files` passes, and if a whitespace hook wants to change a line inside an embedded block, stop and report rather than letting it; `grep -c 'shared-block:' PUSH-AUDIT.md` is 10; `grep -n ' -- .*--name-only\| -- .*--stat' PUSH-AUDIT.md` prints nothing; `grep -c 'origin/master\|refs/heads/master' PUSH-AUDIT.md` is 0; and the extraction equality from 7a still holds for every block you did not deliberately change. |
| 7d | medium | sonnet | none | **Assert the element hooks are executable, and document the suite.** First shakenfist/images#64: add a case to `tools/test-push-audit.sh` (or a sibling if 7a's shape argues for one -- read its report) asserting that every `elements/*/*.d/*` hook is committed executable, read from the index with `git ls-files -s` rather than from the working tree, because the mode that matters is the one that is committed. All eleven are `100755` today, so the guard catches nothing as it stands: plant a `100644` in the fixture to prove the case fails, and show that in the commit message, per this repository's convention of demonstrating each guard. Then the documentation. `docs/` is the home: add a short section to the developer-facing documentation saying that `PUSH-AUDIT.md`'s wave-1 commands are executed by `tools/test-push-audit.sh` on every pull request, that a change to a fenced wave-1 block is therefore a change CI checks, and that the suite builds its own fixture repository so it works under CI's shallow clone. Check the other three and change nothing without a reason you can state: `AGENTS.md` is 23 lines and already points at `PUSH-AUDIT.md`, so add a line only if "the wave-1 commands are tested" is a convention an agent cannot infer from the pointer -- argue it either way in your report rather than editing on reflex; `ARCHITECTURE.md` describes the build pipeline and the element system, and this phase changes neither; `README.md` is a pitch and gains no feature and no documentation link. Verify: `pre-commit run --all-files`, `tools/run-tests.sh`, and `wc -l AGENTS.md` is 24 or fewer. |
| 7e | -- | -- | management session | **Prove it in CI, then stop.** (1) Confirm the suite passes locally and under a shallow detached clone. (2) With the operator's go-ahead to push and open PR F: push, and confirm `ci.yml` runs `tools/run-tests.sh` and reports eleven suites passing on the pull request -- a harness that passes only on a developer's full clone is the defect D4 exists to prevent, and CI is the only place that is visible. (3) Record, under an *Execution notes* heading here, the final case count, every wave-1 command 7c changed with the case that caught it, and any finding handed on to Phase 8. (4) Close shakenfist/images#64 from the pull request body. **Never write a bot trigger phrase in any issue or comment body**: the match is a substring anywhere in the body, backticks included, and two of them start workflows that push commits -- grep the body for `retest`, `re-review` and `recheck` before posting and again afterwards. Then stop; merging PR F stays with the operator, and Phase 8 is planned separately. |

#### Risks and mitigations

**R1. The phase becomes review round fifteen.** The harness will find
defects, each fix invites another case, and there is no natural
stopping point in "test the commands harder". D7 is the bound: a
command that misses a shape it claims to cover is fixed here, a check
that asks the wrong question is recorded for Phase 8. The management
session enforces it at 7c by refusing a fix that changes what a check
promises rather than whether it delivers it.

**R2. The harness inherits the defect it exists to catch.** A case
that resolves to no signature, a mutation that does not apply, a
fixture that is silently empty -- each passes for nothing, which is
the same shape as a wave-1 command reporting clean on input it should
have flagged. D4's four rules are each a direct answer to one of
those, and all four were learned from a round that shipped the defect
first. The definition of done requires each to be demonstrated by
reverting it, not asserted.

**R3. CI's clone is not the developer's clone.** `actions/checkout`
gives a shallow detached tree with no `origin/develop`, and every
wave-1 check reads an empty range as clean, so a suite that depends on
the range would pass in CI while testing nothing. Mitigated by D4 and
checked twice: 7a runs the suite under a `--depth 1` clone, and 7e
will not accept the phase until CI itself has reported eleven suites
on the pull request.

**R4. The harvest is reaped before the phase runs.** Dated: 2026-12-12
for step 6a's scratchpad, 2026-12-18 for rounds 13 and 14. The copy
made on 2026-12-06 is in the same temp tree and under the same rule.
D6 makes 7a's first act bringing it under version control. If the
phase has not started by 2026-12-15, check the harvest still exists
before briefing 7a, and if it does not, the material is recoverable
only by re-deriving it from `PUSH-AUDIT.md` -- which is the fourteen
rounds over again.

**R5. The extractor and the runbook disagree about fencing.** Eighteen
checks live in nine fenced blocks, and a later edit to `PUSH-AUDIT.md`
can split or merge a block without anyone noticing the suite stopped
covering a check. Mitigated by 7a's extraction equality against
`round14/blocks`, which is a proof only for today, and properly by the
unresolved-signature rule: a block the suite cannot resolve to a case
fails rather than being skipped. 7a states which of the two numbering
schemes the suite keys on, so the next reader knows which one a
failure is about.

#### Verification and definition of done

Each item is something to run.

- [x] `tools/test-push-audit.sh` exists, and `tools/run-tests.sh`
      reports eleven suites and passes.
- [x] The same suite passes under a shallow detached clone:
      `git clone --depth 1 file://$PWD` into a temporary directory,
      checkout the sha, run `tools/run-tests.sh`. This is the CI
      shape and it is the one that would hide an empty range.
- [x] CI has reported eleven suites passing on the pull request.
      A local pass is not this item.
- [x] The suite's extraction of each fenced wave-1 block from
      `PUSH-AUDIT.md` is byte for byte
      `phase07-harvest/round14/blocks/block-0*.sh` for every block
      7c did not deliberately change, and the exceptions are named.
- [x] The final case count is stated, and every case names the check
      it exercises and whether it expects a finding or silence.
- [ ] Each of D4's four rules is demonstrated by reverting it: a
      fixture commit outside the fixture directory is refused, an
      unresolved signature fails, a mutation that does not apply
      exits non-zero, and a mutant that reads stdin times out and
      counts as passing. The commit message shows each.
- [ ] Every wave-1 command 7c changed is listed with the case that
      caught it and what the command did before.
- [x] `grep -c 'shared-block:' PUSH-AUDIT.md` is 10,
      `grep -c 'shared-block-end' PUSH-AUDIT.md` is 10, and each of
      the ten still diffs empty against its canonical file in
      `shakenfist/development`.
- [x] `grep -n ' -- .*--name-only\| -- .*--stat' PUSH-AUDIT.md`
      prints nothing, and
      `grep -c 'origin/master\|refs/heads/master' PUSH-AUDIT.md`
      is 0.
- [x] All eleven `elements/*/*.d/*` hooks are asserted `100755` from
      the index, and planting a `100644` in the fixture fails the
      case.
- [x] `pre-commit run --all-files` passes, including the pinned
      shellcheck over the new `tools/` script, and no whitespace hook
      changed a line inside an embedded shared block.
- [x] `wc -l AGENTS.md` is 24 or fewer, and any line added to it is
      argued in the step report.
- [x] shakenfist/images#64 is closed from the pull request body.
- [x] Any check the harness showed to be misconceived rather than
      merely wrong is recorded under *Execution notes* here, for
      Phase 8 to carry as a finding.

#### Back brief

Before executing, back brief the operator. Two gates, both because
the step is cheap to propose and expensive to redo:

* **Before 7b ports anything,** put up the case inventory: each
  check, how many cases, which are round-specific, and which expect
  silence rather than a finding. Porting 230-odd cases against the
  wrong keying is a rewrite, not an edit, and 7a's choice between
  check number and fenced-block number is the thing to confirm.
* **Before 7c changes `PUSH-AUDIT.md`,** put up the failing cases
  split into "the command is wrong" and "the case is wrong", with
  the D7 call on each. That split is the whole judgement of the
  phase, and getting it wrong either ships a broken check or
  rewrites a check that was right.

Confirm also that the harness extracting from `PUSH-AUDIT.md` rather
than owning a copy of the commands (D2) is the right trade, given
that it couples a `tools/` suite to a document's fencing.

#### Execution notes

**2026-12-06 (AEDT), back brief.** The operator confirmed D2: the
harness extracts the commands from `PUSH-AUDIT.md` rather than keeping
its own copy, accepting that this couples a `tools/` suite to the
file's fencing. The alternatives offered were the script owning the
commands, which would have brought D3 back into scope, and extracting
but failing the suite on any wave-1 edit at all. This session was also
given permission to push and open the pull request once the definition
of done is met, which is what 7e's CI item needs.

**Wave 1 is nine fenced blocks, not ten, corrected above.** 7a found
it while proving its extraction against the harvest. The file holds
ten fences; the tenth is wave 2's own command for brief 2a. Walking
Phase 6's commits settled that wave 1 never held ten -- eight until
3922277, nine after -- so the later rounds' "all ten fenced blocks
parse" counts the whole file, which is what they ran, and only this
plan's Phase 7 text was wrong.

**7a's cases are keyed by check number rather than by fenced block.**
Nine of the ten fences hold up to five checks, the first building a
venv over the network and the last tearing it down, so a block is not
a runnable unit; every surviving planted input is organised by check;
and a check is what the runbook promises something about, so a failure
names the thing to fix. The block and check inventory is asserted
separately, so a split or merged fence fails rather than quietly
dropping coverage. 7b ports onto that shape.

**The review sent 7a back once, over a rotting baseline.** The case
asserted `build.sh`'s census as a literal -- 15 top-level assignments,
11 references, 133 across 8 function scopes -- which pins the suite to
the live build system's contents. Demonstrated rather than argued: in
a throwaway clone, one ordinary variable assignment appended to
`build.sh` and committed turned the suite red, 3 passed and 1 failed,
while the finding the check exists for printed perfectly. That is the
failure the runbook's own check-14 comment warns about, a baseline
guaranteed to rot, and it would have landed as a red suite on whichever
unrelated pull request next touched `build.sh`. Replaced with a shape
assertion carrying a floor of one: a census line must be present for
the named file and its four counts must parse as integers above zero.
Re-proved both ways -- the same clone now passes with 16 and 12, and
asserting a census for a file the check never walks still fails with
"no census line ... so nothing says the check read it". The mutant is
still killed by the finding disappearing, not by the census, so the
weaker assertion did not weaken the case.

**Four design choices 7a made beyond its brief were examined and
kept.** Planted inputs are suffixed `.in`, which reads as "input, not
an artefact of this repository" and also keeps the captured logs out of
`.gitignore`'s `*.log` -- verified at `.gitignore:59`, where it had
already silently excluded them once. The recovered inputs 7b has not
wired yet are landed anyway and listed in the suite header as unread,
because D6's expiry is the reason they exist at all. The fixture is
built with `git archive HEAD` rather than copied from the working tree,
so it is the same whether or not the developer has edits in flight. And
a check's exit status is not asserted, because a fenced block is a
paste into an auditor's shell and its status is whatever its last line
returned, which is a cleanup; what it prints is the assertion, with a
status of 124 or more treated as the suite failing to run the check
rather than as a finding.

**Verified here, not taken from the report.** The extraction of all ten
fences is byte for byte the harvest's round-14 blocks. `tools/run-tests.sh`
reports eleven suites and passes, `pre-commit run --all-files` passes all
eight hooks, and the suite passes in the CI shape -- a `--depth 1` clone
with its remote removed, `git rev-parse --is-shallow-repository` true and
`origin/develop` absent -- which is the arrangement D4 exists for and the
one that would otherwise hide an empty range.

**7c had no failing cases, and fixed two baselines this phase's own
change invalidated instead.** 7b left nothing failing, so the step's
planned input was empty. The review found a defect class nobody was
looking for: adding an eleventh `tools/test-*.sh` suite made check 2's
floor of ten slack by one. With eleven suites, deleting one leaves ten
markers and clears the floor -- the exact condition the floor exists to
catch, and a check reporting clean on input it should flag, which is the
failure class this phase is about. Raised to eleven, with every place
the runbook states or depends on the figure moved with it, and
demonstrated in a throwaway clone: with one suite deleted the shipped
floor reports `EXTRACTION FAILED: 10 suite marker(s) against a floor of
11` and a verdict exit of 1, where the floor of ten printed the same
census and exited 0. `tools/test-push-audit.sh` now also asserts the
floor against the number of committed suites, so the next suite added
moves the floor in the same commit or the suite goes red; proved by
adding a twelfth suite in a clone, which fails the case.

**The second figure in check 2 is the same kind of baseline and is left
to Phase 8.** The total number of checks the suites report -- 190 before
this phase, and whatever check 2's comment states now -- is in check 2's
comment and again in the exit condition, and nothing derives or guards
it: any pull request that adds a test case to any suite moves it, and 7c
had to correct it twice inside one step, because its own added assertion
changed it. The figure is deliberately not restated here, because a plan
note restating it is a third copy to update; it was 256 when 7c ran and
262 after the first review round, which is the rate the Phase 8 finding
is about. Check 2
hedges the figure already ("or an explained fall") and the clauses the
exit condition really rests on are the floor and the 0-passed rule, so
whether the runbook should state a total at all is a question about what
the check asks rather than whether it delivers it. Recorded here as a
finding for Phase 8 under D7 rather than redesigned in 7c. Note for 7d:
adding a case moves the figure again, and the places to change are check
2's comment and the exit condition.

**The new suite is past check 14's 800-line threshold and stays whole.**
It is the only file this branch touches that check 14 reports. The
statement of reason is in the file's own header, following the precedent
`PUSH-AUDIT.md` sets for being past 1,500: what the length consists of,
the seam a split would follow, why that seam is not taken -- the split
that would follow it either creates a twelfth suite the runner globs or
the first shared library under `tools/` -- and what may not be cut to
shorten it.

**First review round: 1 fix, 3 document, 10 consider, 1 none.** The
`fix` item and all three `document` items were taken, with four of the
ten `consider` items. Nothing in the round was a defect in code an
earlier round of *this* phase added, there being no earlier round; two
items were about claims this phase's own commits made false.

* **The suite inherited the runbook's GNU-userland assumption without
  stating it** (item 1, `fix`). The literal-edit engine slurps a whole
  file with `RS = "\0"`, and `mutations.txt`'s `hash-order-forced`
  record injects `PROCINFO["sorted_in"]`, which only gawk honours --
  under any other awk that mutant survives and is reported as the case
  having passed with the check broken, which is a finding about the
  runbook that is really a finding about the host. The review named
  mawk as the implementation that breaks `RS = "\0"`; that part is
  wrong and was checked rather than taken on trust -- Debian's mawk
  1.3.4 reads it as a single NUL and gives one record, the same as
  gawk. `busybox awk` is the one that reads it as the empty string and
  splits into paragraphs, and with the guard removed and busybox awk
  first on `PATH` the run dies with `edit 'build-release-mismatch'
  matched 0`, naming the runbook and not the host. Fixed by asserting
  the preconditions rather than the one call: GNU awk, GNU grep --
  `PUSH-AUDIT.md`'s preamble already records that a BSD grep reads
  check 8's back-reference as a literal and reports clean, which is
  this file's worst failure class -- and a `python3` that can
  `import yaml`, which was item 6 (`consider`) and is the same class.
  `tools/run-tests.sh`'s header and `ci.yml`'s comment both advertised
  the suites as needing only bash, git and python3, and are corrected.

* **The runbook still called the suite future work** (found by sweeping
  item 12's class rather than reported). Item 12 said `docs/push-audit.md`
  was linked from nowhere. The root was worse: `PUSH-AUDIT.md`'s own
  preamble said the regression test was "recorded under future work in
  [the plan]" and that moving the commands "is a change to `tools/`,
  which this document does not make", and the bash-not-sh note said the
  exit-status problem was "the first thing to deal with when the
  recorded future work extracts these commands into a script". This
  phase's first commit made all three false. Rewritten to say what the
  suite does, with the pointer item 12 asked for put in the first of
  them, where someone about to edit a fenced block is reading.

* **`docs/push-audit.md` overstated what CI executes** (item 3,
  `document`). It read as though every fenced wave-1 block is run. Five
  of the eighteen checks are: 2, 6, 7, 9 and 10. The page now names
  them, says what the other thirteen get instead -- extracted, counted,
  inventoried, not run -- and says plainly that editing an uncovered
  command is still reviewed only by eye.

* **The coverage boundary was nowhere in the suite** (item 2,
  `consider`, taken). `WANT_CHECKS=18` makes a nineteenth check fail
  the run, but the fix for that failure is to write 19, with no case
  and no complaint -- which is the same shape as the slack floor of ten
  this phase's second commit found, a figure that stayed green while
  the thing it measured went slack. The suite now carries `COVERED` and
  `UNCOVERED` with a reason per exemption, and asserts that every check
  the extraction found is in exactly one of them. Item 10, which asks
  for the same treatment of the runbook's prose restatements of the
  suite floor ("Eleven suites", "floor of eleven"), is declined: the
  slack there runs the harmless way -- prose reading low while the
  derived floor is right is a readability defect, not a check reporting
  clean -- and the mechanism would need a number-word table in the
  suite, which is itself a new unguarded thing.

* **Three smaller items in new code, taken.** The index-only hook case
  committed without the fixture guard, because `fixture_commit`'s
  `git add -A` would undo the `update-index --chmod=-x` it is about --
  so the header's claim that every fixture commit is guarded was true
  by accident; `fixture_guard` is now its own helper and that case
  calls it (item 5). `git ls-files | head -n 1` under `pipefail` is a
  latent SIGPIPE abort with no message, in a suite whose whole point is
  that silence cannot pass for a result; replaced with `mapfile` (item
  13). `assert_census` and `assert_read` carried byte-identical
  twelve-line census parsers, where a format change missing one copy
  would make that helper report "nothing says the check read it" -- a
  finding about the runbook caused by the helper; extracted as
  `census_counts` (item 8).

* **Declined, with the reason.** Item 4 asks for an assertion tying
  every non-blank line inside a wave-1 fence to the check extracted
  from it, on the grounds that R5's guarantee is only implemented at
  fence-count granularity. R5's text is about a block being split or
  merged, which the fence and check counts do catch; the gap the item
  names -- a check's opening lines moved above its own header -- is
  real but is not what R5 claims, and the assertion for it is fragile.
  Item 7 (deriving the three near-duplicate check-2 logs from the real
  one) and item 9 (collapsing the three `-quiet` check 10 cases into
  the runs before them) are a readability point and a cost point on
  frozen inputs and correct code; both are restructuring, and the loop
  this phase exists to leave is the one where addressing a `consider`
  item introduces the regression the next round finds. Item 14 asks for
  the definition-of-done item citing the expiring harvest path to be
  reworded; the equality it names was verified on 2026-12-06 and is
  recorded above, and rewriting a checklist a reviewer has already read
  against is worth less than leaving it with its result beside it.
  Item 15 is informational: CI already globs and executes PR-authored
  `tools/test-*.sh` on that runner, so the trust boundary is unchanged.

* **The verification.** Ten mutations, in a script carried for the next
  round rather than improvised: each of the three preconditions broken
  in turn (including a real `busybox awk` first on `PATH`, and a
  `python3` stub that cannot import yaml), a check dropped from both
  coverage lists, a check renumbered so the count still passes but the
  membership does not, a covered check moved to the exemption list, the
  hook case's guard pointed at this checkout, the shared census parser
  made unable to parse, and the hook glob made to match nothing. Ten
  killed, none survived. `tools/run-tests.sh` now reports eleven suites
  and 262 checks, up from 260 -- the two added assertions are the
  precondition line and the coverage-boundary line -- and `PUSH-AUDIT.md`
  and this note are both moved with it.

**Two small plan corrections, 2026-12-06.** 7d's row asked for "the
markdown and mermaid linters" to pass. This repository has neither:
`.pre-commit-config.yaml` carries actionlint, the pinned shellcheck,
the whitespace pair, check-yaml, merge-conflict and large-file checks,
and skillsaw, and nothing that reads Markdown or Mermaid. The clause
is removed from the row rather than left as a criterion nothing can
meet. Phase 3's row 3c carries the same phrase and is left as it
stands, being the brief of a step that has already run; it was
vacuous there too, which is how the wording reached this phase.

**Close-out, 2026-12-25.** Phase 7 merged as 38400f8 (#66) on
2026-12-09, sixteen days before this was written, and the status cells
were not updated at the time. Closed out here, with four things the
close-out found.

* **Review round 2 was never triaged.** Two automated reviews ran on
  #66: 2026-12-05T21:34Z and 2026-12-05T22:44Z. The only triage comment
  is "Round 1", posted 22:35Z -- nine minutes before the second review
  arrived -- so round 2's 2 document, 10 consider and 1 informational
  items were never dispositioned, and the plan recorded only round 1.
  Both document items are fixed in this close-out: the first is below;
  the second is `docs/push-audit.md`, which now states that the suite
  uses the system `python3` and system PyYAML in place of the
  runbook's pinned venv, with the consequence that a break in those
  pins is a wave-1 failure the suite does not catch. The ten consider
  items are not addressed, deliberately: several are restructuring, and
  this phase exists to leave the loop in which addressing a `consider`
  item introduces the regression the next round finds. They are carried
  to Phase 8's plan as inputs rather than silently dropped.
* **The runbook misdescribed its own suites' dependencies, and wave 2
  would have repeated it.** `PUSH-AUDIT.md`'s wave-2 test brief said
  all eleven `tools/test-*.sh` "need only bash, git and python3".
  `tools/test-push-audit.sh` asserts GNU awk, GNU grep and a `python3`
  that imports PyYAML at startup and dies without them; the other ten
  declare no such requirement. This is a false claim inside a brief
  Phase 8 hands to a sub-agent, which would have stated the wrong
  figure in an audit report, so it is corrected at source rather than
  left for the audit to find.
* **CI's green result rests on another repository.** The runner has GNU
  awk only because Mach33Labs/33fl b20b97cf (#1465) added `gawk` to the
  self-hosted runner image. Nothing here installs it. Recorded in
  `docs/push-audit.md`, because a dependency that lives in another
  repository's provisioning is exactly the kind that is invisible until
  it moves. The two reverted lane commits in this phase's own range
  (ce41598, 356abf1, 7eb9df0, reverted by a0f47cb) are that question
  being asked and set aside.
* **The final case count, and three criteria that are not met.** The
  suite reports **72 assertions, 0 failed**, and `tools/run-tests.sh`
  reports eleven suites and 262 checks. By check: 2 (8 assertions), 6
  (2), 7 (18), 9 (8), 10 (18), element hooks (4), three structural or
  census assertions, and 11 mutation kills. The suite has no case
  counter -- its unit is the assertion -- so #66's "49 cases, 70
  assertions" has no counterpart in the output and is not restated.
  Every assertion names the check it exercises, and the eleven that
  assert silence call `refute_signature`, so that criterion is now met.
  Two criteria are left unticked because nothing evidences them: D4's
  four rules each
  demonstrated by reverting it, and the list of every wave-1 command 7c
  changed with the case that caught it and what the command did before.
  The second matters to Phase 8: forty-nine fix-level defects were
  found in those commands across fourteen rounds, and without the list
  there is no per-command record of which were weak, so Phase 8 cannot
  weight its trust in a wave-1 command by its history. Carried to Phase
  8 as a finding rather than back-filled here from a merged diff.

### Phase 8. Push audit

Status: In progress
Plan: [PLAN-image-build-modernisation-phase-08-push-audit.md](PLAN-image-build-modernisation-phase-08-push-audit.md)

**Executed 2026-12-25 and 2026-12-26.** The audit ran by the split
decisions D1 and D4 record: seventeen read-only sub-agents, wave 1's
whole-tree checks once, its diff greps and wave 2d per batch, and
wave 2a-2c once over the final tree. The result is in the phase file
under *Audit result*, with a verdict for each of the eighteen checks,
each finding laid at the commit that introduced it, verdicts for the
shared block's five-item management checklist, and the D3 residual in
D3's words.

The phase stays `In progress` rather than reaching `Complete` here,
and its `Merged` cell stays empty, which is what the
`plan-push-audit-phase` block asks of a push-audit phase. One
definition-of-done item is deliberately unmet: the findings pull
request. There are findings to land, and which are fixed and which
declined is the operator's call, because a declined finding is a
written statement in the plan rather than a silence. That pull request
is step 8h; it records this phase's merge commit and marks the plan
`Complete`.

Two findings of the audited class were introduced by this phase's own
close-out commit, `f51f5fd`, and are recorded in the phase file rather
than quietly repaired.


The audit was run on 2026-10-08 by the push audit phase of
shakenfist/development's `PLAN-image-supply-chain.md`, over the
accumulated diff of #5, #6, #7, #8, #9 and #14, rather than by this
repository: there was no `PUSH-AUDIT.md` here at the time, and that
plan's checklist plus the three shapes below stood in for one. (Phase
6 has since written one; see the correction note at the end of this
section.) It landed #15, a pull request that removed a deployment name
from the README, and filed #16, seven findings that all sat in paths
that report a failure rather than cause one, and all failed
quietly. #16 is resolved in one pull request:

* the preamble before the first image build -- apt, the
  diskimage-builder pull and patching -- now reports a stop through
  an exit trap, with the output that explains it;
* a stale `temp.qcow2` can no longer be published under a later
  image's label;
* the freshness watchdog's check step no longer depends on the
  step's shell having no `pipefail`, and its issue no longer calls an
  unreachable image stale;
* a run without `SF_IMAGES_LOKI_URL` says so, both variables are
  documented, and the manual build documents passing them through
  `sudo` and gains `--no-push`. (That documentation was
  `docs/build-host.md` when #22 landed. #27 removed that file; the
  content is now `docs/nightly-build.md:94-95` and `:174-181`.)

The one finding not fixed in code is that GitHub disables a
scheduled workflow after 60 days without a commit; it is recorded
under future work below, and in a comment on the schedule.

**That run was an interim audit, not this phase.** #16's fixes
landed in 8a179b6 (#22) on 2026-10-20. The push audit block requires
this phase to be the last thing the plan does, over the whole plan's
work, and Phases 2, 3 and 5 had not started when the interim run
happened, so it can cite that run for #5, #6, #7, #8, #9 and #14 and
has to read everything else itself.

**The range list, corrected 2026-11-28 by Phase 6's survey.** The
paragraph here used to name three merges and "every Phase 2, 3 and 5
landing", which left out five landings and over-counted what the
interim run covered. Enumerated from `gh pr list --state merged`
against `origin/develop` at 4444246, the thirteen code-bearing
landings this phase must read are 3423343 (#12), 46ddb37 (#18),
a75db0b (#20), 8a179b6 (#22), da7683b (#23), abc3791 (#24),
81b51e2 (#26), 65deaf6 (#27), 76d080a (#34), b04af56 (#40),
4151831 (#42), 77d8e76 (#43) and d927bd5 (#53). Three more are read
thin: 39303ef (#3) and 6cfe4b7 (#4) touch only plan documents and
`PLAN-TEMPLATE.md`, and are read for false factual claims alone;
576818b (#21) is `export-repo-config`'s own output and gets a one-line
verdict. #12 predates the interim run by a week and was not in its
list, so "everything after #14" was the wrong cut as well as an
incomplete one.

**Three more landings, added 2026-12-06 by Phase 7's survey.** The
list above was enumerated against `origin/develop` at 4444246 and
stops there. Since then: 9503ab5 (#62) deletes
`.github/workflows/renovate.yml` and rewrites `renovate.json`, which
is checklist item 4's question -- a removed workflow that held a write
token -- and checks 4 and 9; 44fe26d (#63) pins twelve action
references across six workflows, which is checks 9 and 10; and
a2fdcb6 (#61) is Phase 6's own landing, documents only, read thin for
false factual claims. The "plus whatever Phase 6 lands" this paragraph
used to end with is now that sha. **Phase 7's landing has since merged,
as 38400f8 (#66) on 2026-12-09, and is code-bearing rather than thin:**
it adds `tools/test-push-audit.sh` and its fixtures under
`tools/fixtures/push-audit/`, and changes `tools/run-tests.sh`,
`.github/workflows/ci.yml`, `PUSH-AUDIT.md` and `docs/push-audit.md`.
That makes sixteen code-bearing landings.

**Two landings were in no category at all, found 2026-12-25 by Phase
8's survey.** Reconciling all fifty merged pull requests against this
section's four categories -- enumerated, read thin, cited to the
interim run, deliberately excluded -- left exactly two unaccounted, and
both are now dispositioned in Phase 8's plan under its D2.

* **#2 (07c5586)** changes `build.sh` by 96 lines, adds
  `tools/check-block-device-config.sh` and adds
  `block-device-compat.yaml`. It merged at 06:23Z on 2026-09-12,
  before #3 bootstrapped this plan at 11:12Z the same day, so it is
  prior work rather than the plan's work and is **excluded** -- but
  explicitly, because it is the only unenumerated landing that touches
  `build.sh` or `tools/` at all, and so is the one counter-example to
  the safety argument below.
* **#15 (13d3b34)** is `README.md` only and is the interim run's own
  remediation, the pull request that removed a deployment name from a
  public repository. Nothing audited its diff. It joins #3, #4, #21 and
  #61 as **read thin**.

**What is deliberately excluded, stated 2026-12-06.** The enumeration
leaves out the renovate and housekeeping merges -- #28, #30, #31,
#35-#39, #44, #46, #47, #49, #51, #54-#56, #59 and #60, each a
one-line bump of a file #62 later deleted; #29 and #52, which bump the
skillsaw rev; #32 and #33, which pin Renovate's node. None is this
plan's work, and none touches `build.sh`, `elements/` or `tools/`.
This is a decision rather than an oversight. Stated here because an
audit that silently drops **twenty-two** landings is indistinguishable
from one that forgot them. (This paragraph said "seventeen" until
2026-12-25, while the list it gives has always held twenty-two:
eighteen renovate bumps, two skillsaw bumps and two node pins. The
list was right and the sentence counting it was wrong.)

**The safety argument, corrected 2026-12-25.** This paragraph used to
say the exclusion was safe because the checks that would catch anything
those landings did all run over the final tree. That is only partly
true: checks 4, 5, 12, 14-18 and the diff commands of 9, 10 and 11 are
range-driven and never read an excluded range. What rescues the
exclusion is narrower and worth stating exactly, because check 12 --
private hostnames and IP addresses, in a public repository -- is
diff-only. Secrets in those landings are still covered, because check
13 reads the history reachable from `HEAD` rather than a diff.
Surviving content is still covered, because the whole-tree checks read
the tip. What is read by nothing is a private hostname or IP address
that entered in an excluded landing and was removed again before the
tip. Phase 8's plan carries that residual as its sharpest stated gap
and takes the one mitigation available without operator input.

**The status was wrong, corrected 2026-11-28.** This phase read
`In progress` from 2026-10-21 -- set by aad9335, part of #22; the
`2026-10-24` this paragraph gave until 2026-12-25 was inherited from
an earlier wrong date for #22 -- on the reasoning that #16's fixes had
landed. They were another plan's phase-7 findings landing here, not
work of this phase, and no work of this phase has begun, so it is
`Not started`. A phase whose status says work is under way when none
is, is the same class of defect as a `Merged` cell naming a pull
request that landed something else.

Per the `plan-push-audit-phase` shared block, which lives at
`PLAN-TEMPLATE.md:165-256` rather than in this file. **Phase 6 takes
the first
of the two options that block offers**, so by the time this phase
runs there is a `PUSH-AUDIT.md` to run rather than an absence to
record. It landed as a2fdcb6 (#61) on 2026-12-04, so the carve-out
fallback this paragraph used to describe no longer applies and has
been removed.

The audit reads the accumulated diff of every phase against
`origin/develop`, not the diff of the last phase alone. Record each
phase's merge commit in the `Merged` column above as it lands;
once merged, a diff against the default branch is empty and the
range is not reliably recoverable afterwards.

Specific things for this repository's audit to look for, drawn
from the three defects in the Situation section: a release codename
that does not match the element it is paired with; a variable
exported before the value it interpolates is assigned; and a
`sudo` invocation that assumes an environment variable survives
into it. All three are checks in the shipped runbook -- 6, 7 and 8
respectively -- so this paragraph is a restatement, and the runbook
is the copy to trust if the two ever disagree.

**Two preconditions, recorded here 2026-12-06 because they were
otherwise only in Phase 6's review notes.**

* **The private-name pattern file does not exist.** Check 12 reads
  `~/.sf-audit-private-names`, with `SF_AUDIT_PRIVATE_NAMES` to point
  somewhere else, and the file is on no host. The check does not fail
  without it: it prints a `NO PATTERN FILE` line and the two built-in
  patterns still run, so the absence is a stated gap in the report
  rather than a silent pass. Writing it needs the deployment's own
  names, which makes it operator input rather than a step this phase
  can brief. Decide before the phase starts whether to write it or to
  run with the gap recorded.
* **gitleaks is not installed on this host.** Check 13's fallback is
  the pinned `zricethezav/gitleaks` container, which needs Docker and
  a clone that is not shallow. The venv setup for checks 3, 9 and 10
  needs network access to PyPI.

**How the range splits, and why Phase 7 comes first.** The runbook
takes one range in one variable and has no multi-range driver, but it
says how a plan with many merges divides: the checks that read the
tree whole -- 1, 2, 3's first command, 6, 7's `build.sh`, 8's first
four commands, the first command of 9, 10 and 11, and 13 -- run once
over the final tree, and the diff greps and the whole of wave 2 run
once per merge, because a hit has to be laid at the landing that
introduced it. A spanning `<first>^1..<last>` is explicitly not a
substitute: it carries every unrelated commit merged in between. At
sixteen code-bearing landings the per-merge half is four sub-agents
each, which is
past the point the runbook warns an audit gets truncated and reports
clean, so how to batch wave 2 is a decision Phase 8's own plan has to
make rather than inherit, and Phase 8's plan makes it in its D1.
Phase 7 exists because the commands that per-merge half runs had
never been executed by anything but a reviewer's hand. **Narrowed
2026-12-25:** Phase 7's suite covers checks 2, 6, 7, 9 and 10, which
is mostly the whole-tree side; the diff greps of 5, 8, 11, 12, 15, 16
and 18 are still hand-run only, so the sentence holds for the
per-merge half it was written about.

## Administration and logistics

### Success criteria

* A single failing image no longer prevents any other image from
  building, demonstrated by a run in which one image fails and the
  rest publish.
* An image that fails to build produces a GitHub issue without a
  human looking for it.
* An image that stops being rebuilt for any reason -- including
  the build never running -- produces a GitHub issue within 72
  hours, from a check that does not depend on the build system or
  on sfyow.
* The operating system the images are built on is a value someone
  chose and can see, not a property of whichever machine happened
  to run the build.
* The cron entry on sfyow is gone, and exactly one scheduler owns
  the nightly build.
* `AGENTS.md` and `ARCHITECTURE.md` describe how builds are
  actually triggered once Phase 2 lands.

### Future work

* **Boot-test published images.** Nothing checks that a published
  image boots. This is the largest remaining quality gap in this
  repository and it is deliberately out of scope here only because
  it is a plan of its own.

  The other half of this item -- checking that an image is the
  distribution it claims to be -- was delivered on 2026-09-13 as the
  `verify-release` element, under phase 2 of shakenfist/development's
  `PLAN-image-supply-chain.md`. It needed no boot: `finalise.d` hooks
  run in the chroot while the image is being assembled, so the check
  reads `/etc/os-release` in place.

  This item used to claim the mislabelling "would have been caught in
  one night by a check that booted the image and read
  `/etc/os-release`". That was wrong in a way worth recording,
  because it is the reason the element is built the way it is.
  Nothing in that build disagreed with itself: `build.sh` passed
  `DIB_RELEASE=bullseye`, diskimage-builder built bullseye, and the
  image honestly reported bullseye. Any check comparing the image
  against what the build asked for would have passed every night for
  two years and two months. What was wrong was the name it was
  published under, so that is what the element compares against.
* **A Fedora image that builds.** `fedora:43` and `fedora:44` have
  never built successfully -- both fail on `grpcio-tools` needing
  a C++ compiler. Fedora is currently absent from the default list
  entirely, and the `fedora` convenience symlink points at
  `fedora:42`, which is end of life and frozen.
* **The convenience symlinks.** `debian` points at `debian:12` and
  should probably point at `debian:13`; `debian-docker` points at
  `debian-docker:12`, which served Debian 11 for two years;
  `fedora` has nowhere good to point until the item above is done.
* **Retention and the size of the published site.** The repository
  is 166GB. Retention keeps the seven newest builds per image,
  which is a reasonable default nobody has revisited against what
  the images are actually used for.
* **A watchdog that cannot be switched off by quiet.** GitHub
  disables the `image-freshness.yml` schedule after 60 days with no
  commits to this repository, and says so only in the Actions tab.
  This repository is often quiet for that long. Phase 2 moving the
  build into Actions may change the answer; until then the options
  are a periodic commit, which is noise, or a second watcher outside
  this repository that notices the watchdog has stopped reporting,
  and the second is a design decision rather than a patch.

  **Moved into Phase 2 on 2026-10-24.** Once the build's own
  schedule lives in this repository, the same 60 days switches off
  the build and its watchdog together, so this item stopped being
  optional. Phase 2's D8 makes the decision: a Grafana alert in 33fl
  on the absence of `{job="image-build-summary"}`.

  **Still open for the watchdog itself.** Phase 2 moved the build to a
  conductor dispatch, so the 60-day disable no longer reaches it. The
  freshness watchdog, `image-freshness.yml`, still runs from GitHub's
  `schedule`. The fleet found that trigger late by hours and sometimes
  skipped from 2026-08-26. A late watchdog run is harmless, but a run
  of skipped ones hides a stale site until the D8 alert fires. Giving
  the watchdog a conductor dispatch too is the obvious fix.
* **Publishing checksums and signatures.** Consumers currently
  fetch `latest.qcow2` over HTTPS with no way to verify what they
  got.
* **Pin diskimage-builder.** `build.sh` clones and patches DIB from
  upstream `master` every run, so the builder's most important
  dependency is still an undeclared input. That is the same class of
  defect as the unpinned build host. Phase 2 makes the build host a
  declared value and leaves this alone, because it changes what is
  built rather than where. A pinned commit that renovate bumps would
  make every DIB change a reviewable pull request, and it would
  reduce Phase 2's R1, which is upstream code running as root on a
  runner that holds the CI mesh key.
* **Build affected images on pull requests.** Once Phase 2 exists, a
  pull request that touches `build.sh` or `elements/` could build the
  affected image on a VM runner with `--no-push`. That would automate
  the template's "at least one affected image actually built" check.
  It needs the fork guard from `actions/docs/ci.md`, and it is a trust
  decision Phase 2 deliberately does not take (Phase 2, D2).
* **A regression test for `PUSH-AUDIT.md`'s wave-1 commands.**

  **Moved into Phase 7 on 2026-12-06.** This is now a phase of its
  own, ahead of the audit, for the reason the paragraphs below give.
  What stays future work is the second half of the last paragraph
  here: moving the commands out of the runbook to bring it back under
  1,500 lines. Phase 7's D3 declines that, because a harness reads
  the fenced blocks where they are and shortening rewrites what an
  auditor reads. The rest of this item is kept as written, because it
  is the argument the phase rests on and Phase 7's section cites it.

  They are fenced Markdown, so pre-commit, shellcheck and
  `tools/run-tests.sh` never run them. Phase 6's R3 mitigation is a
  manual run, and across fourteen review rounds that control has
  found **forty-nine** `fix`-level defects in the wave-1 commands --
  6, 4, 3, 1, 5, 3, 1, 3, 3, 3, 6, 4, 4 and 3, counting both the ones
  a review reported and the ones a round found by sweeping the class
  behind a report --
  almost every one a check reporting clean on input it should have
  flagged, which is the single failure class the runbook is organised
  around. The shape is the
  one the existing suites already use: a `tools/test-push-audit.sh`
  that extracts each fenced wave-1 block from the shipped file and
  runs it over a fixture repository planting the defect that check
  exists for. Phase 6 stopped short of it because it does not touch
  `tools/`. Moving the commands into that script would also be the
  seam that brings `PUSH-AUDIT.md` back under 1,500 lines.

  **This is the one piece of future work here that is worth doing
  before Phase 8 rather than after.** Phase 8 runs this runbook for
  real, and the defect rate above is the rate at which a hand-checked
  command is wrong -- so the audit Phase 8 produces is only as
  trustworthy as the last round of review happened to leave the
  commands. Two things make it cheap now rather than later. The
  extractor exists and has been carried through three rounds (sixth
  round note: fenced-block split, statement grouping with real quote
  scanning, selection by unique signature), and so does a 230-case
  planted-input set with a control showing which cases are
  round-specific. What is left is making it survive CI:
  `tools/run-tests.sh` globs `tools/test-*.sh`, so a harness landed
  there runs under `actions/checkout`'s shallow detached clone, and
  must build its own fixture repository rather than reading
  `origin/develop`. Two further constraints the harness learned the
  hard way: every fixture commit needs a guard that refuses a tree
  outside the fixture directory, and an unresolved signature has to
  fail the case rather than pass it vacuously. A third, learned in the
  eighth round: a mutation applied with bash parameter substitution
  reads its pattern as a glob and fails silently when the command text
  moves, so each one must be a literal replacement that exits non-zero
  when it does not apply -- a mutation that misses makes its case pass
  for nothing, which is the same defect the harness exists to catch
  one level down. A fourth, learned in the tenth round: a mutant that
  removes a guard against reading stdin hangs by design, so every
  mutant runs under `timeout` with a stdin that will not block
  forever, and a timeout counts as the case passing rather than as a
  stuck run.

  The twelfth round named three cases for it, all of them shapes only
  an executed command catches: an `export` inside a function body
  whose dependency is assigned later in the same body, which is the
  region check 7 did not read until that round; the same shape where
  the name is also assigned at the top level, which must stay silent;
  and a permission scope outside check 10's old name list, such as
  `security-events: write` added to an existing `permissions:` block.
  The thirteen-case suite that round ran against check 7 is the
  starting point for the first two.

  The thirteenth round added two suites of its own, both of which
  belong here rather than in a session's scratch directory. Thirteen
  cases against check 10's permissions parse, six of which failed
  against the shipped command, cover the blanket string form in both
  directions (`FORBIDDEN` on a self-hosted job, `GRANTED` on a
  hosted one), a blanket word the parse does not recognise, a
  `permissions:` value that is neither a mapping nor a string, and
  the shapes that already worked so the fix cannot regress them.
  Two planted `run-tests.sh` logs against check 2 cover a suite
  whose own output contains a line beginning `=== `, which inflated
  the marker count the floor of ten is checked against. Both suites
  build their input from the real tree, which is the constraint the
  harness has to keep: a fixture `image-build.yml` copied and edited
  in memory, and a log captured from a real run and then mutated.

  **shakenfist/images#64 belongs with this work**, and lands in
  Phase 7 as its step 7d. Nothing asserts
  that the element hooks under `elements/*/*.d/*` are committed
  executable, and a hook committed `100644` is skipped silently: the
  build exits zero and the image publishes without the configuration.
  All eleven are `100755` today. The eighth round declined it as a
  nineteenth fenced block and filed it instead, because a mode
  assertion in a `tools/` suite runs in CI on every pull request
  rather than once before a push.

  The fourteenth round added eight mutations against check 7, and
  with them the first multi-finding fixture wave 1 has had: four
  late-assignment findings in one file, which is the only input that
  can tell a file-order walk from a hash-order one. Both shipped
  controls plant a single finding, so neither could. Three of the
  eight are new properties for the harness to keep -- the finding
  order, the two floors failing independently, and a function written
  `foo ( ) {` not failing the opener cross-check -- and the last of
  those needs a fixture no real tree supplies. The round also found
  the constraint that the extractor itself has to respect, below.

### Bugs fixed during this work

The issue tracker for this repository holds one closed issue
(#1, an in-cloud pollinate seeding service for Ubuntu images) and
nothing open, so there was no related work to fold in.

Fixed in shakenfist/images#2, before this plan was written:

* Nightly builds producing nothing for sixteen days, caused by
  `ubuntu:20.04` failing under `bash -e` at the head of the build
  order.
* `grub-install: error: unknown filesystem` on every guest with
  grub older than 2.12, caused by e2fsprogs 1.47 enabling
  `orphan_file` and `metadata_csum_seed` by default on the
  upgraded build host. Fixed with `block-device-compat.yaml`.
* `debian-docker:12`, `debian-gnome:12` and `debian-xfce:12` built
  from bullseye while naming the `debian-12-extras` element, since
  2024-07-06.

Related work tracked elsewhere: shakenfist/private-ci#38 collates
where the fleet still consumes obsolete images, #39 moves the CI
dependencies disk off `debian:11`, and #40 retires the unused
`debian-11` runner label.

### Back brief

Before executing any step of this plan, please back brief the
operator as to your understanding of the plan and how the work you
intend to do aligns with that plan.
