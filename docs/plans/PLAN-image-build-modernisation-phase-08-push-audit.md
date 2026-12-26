# Phase 8: the push audit

Phase 8 of
[PLAN-image-build-modernisation.md](PLAN-image-build-modernisation.md).
This phase runs `PUSH-AUDIT.md` over the accumulated work of the whole
plan and triages what it finds.

Planning effort: high. Review effort: high. This is the last phase of
the plan and the only one whose output is a judgement about every other
phase, so a truncated run that reports clean is the failure mode, and it
is the one the runbook names at `PUSH-AUDIT.md:92-94`.

**Why this phase has a file when the others are sections.** The
repository convention is phases as sections
(`docs/plans/index.md`), and `PLAN-TEMPLATE.md:82` makes the
exception: "a plan large enough to want phase files should use them
rather than argue with the block." Phase 2 took it. This phase reads
twenty landings through eighteen checks and four wave-2 briefs, and the
batching alone needs a table; as a section it would be the longest in a
file already past four thousand lines.

## Scope

In scope: running every check in `PUSH-AUDIT.md` over the recorded
range, triaging each result, recording a verdict for every check
including the ones that find nothing, and writing the findings up.

Out of scope, deliberately:

* **Fixing what the audit finds.** The `plan-push-audit-phase` shared
  block (`PLAN-TEMPLATE.md:224-227`) requires findings to land as their
  own pull request against the default branch. This phase's pull
  request carries the audit report; the fixes are a second one. The
  plan is not complete until each finding is resolved or declined in
  writing.
* **Re-auditing what the interim run covered.** The 2026-10-08 run over
  #5, #6, #7, #8, #9 and #14 is cited, not repeated.
* **Redesigning check 2.** Its hand-maintained total is carried as a
  finding, not fixed here.

## What the survey found

Two sub-agents verified this phase's premises against the tree at
38400f8 on 2026-12-25. The section had been corrected twice before, on
2026-11-28 and 2026-12-06, and was wrong again in ten places. All ten
are corrected at source in the master plan as part of this phase's
planning commit; they are recorded here so a later reader does not redo
the work.

**Two landings were in no category at all.** The section sorted every
merge into enumerated, read-thin, cited-to-the-interim-run or
deliberately-excluded. Reconciling all 50 merged pull requests against
those four categories leaves exactly two unaccounted:

* **#2 (07c5586)** changes `build.sh` by 96 lines, adds
  `tools/check-block-device-config.sh` and adds
  `block-device-compat.yaml`. It is the only unenumerated landing that
  touches `build.sh` or `tools/` at all, which matters because the
  exclusion paragraph's safety argument rests on none of them doing so.
  See D2.
* **#15 (13d3b34)** is `README.md` only, and is the interim audit's own
  remediation -- the pull request that removed a deployment name from a
  public repository. Nothing audited its diff. See D2.

**The exclusion paragraph miscounts itself.** It says an audit that
drops "seventeen landings" is indistinguishable from one that forgot
them. The list it gives holds twenty-two: eighteen renovate bumps
(#28, #30, #31, #35-#39, #44, #46, #47, #49, #51, #54-#56, #59, #60),
two skillsaw bumps (#29, #52) and two node pins (#32, #33). None
touches `build.sh`, `elements/` or `tools/`; #33 also adds sixteen
lines to `renovate.json`.

**The exclusion's safety argument is only partly true.** It claims the
checks that would catch anything those landings did all run over the
final tree. Checks 4, 5, 12, 14-18 and the diff commands of 9, 10 and
11 are range-driven, so they never read an excluded range. Check 12,
the private-name check, is diff-only. See D3, which is where this
matters most.

**"Sixteen landings" rested on an unstated definition.** Counting
code-bearing landings it is sixteen once #66 is included; counting
everything in the range it is twenty. The section never said which, and
the figure appears twice. Corrected at source to say both.

**The claim that the per-merge commands have never been machine-run is
now stale.** `tools/test-push-audit.sh` covers checks 2, 6, 7, 9 and 10
(`COVERED=(2 6 7 9 10)`, `tools/test-push-audit.sh:322-336`). Thirteen
are uncovered: 1, 3, 4, 5, 8, 11, 12, 13, 14, 15, 16, 17, 18. The
stale claim survives in weakened form and is worth keeping in that
form: what Phase 7 mechanised is mostly the whole-tree side, so the
diff greps of 5, 8, 11, 12, 15, 16 and 18 are still hand-run only.

**Four smaller staleness findings**, all corrected at source: the
`In progress` status was set on 2026-10-21 by aad9335, not 2026-10-24;
`docs/build-host.md` no longer exists, #27 removed it and its content
is now `docs/nightly-build.md:94-95` and `:174-181`; "the push audit
shared block above" is in `PLAN-TEMPLATE.md:165-256`, not in the plan
file; and #16's "seven findings" is the issue's own title against six
numbered headings in its body.

**What the survey confirmed.** All thirteen enumerated sha/PR pairs
resolve and match. The three read-thin landings are as described. The
gitleaks container pin is real and is
`zricethezav/gitleaks:v8.16.0@sha256:3a96a8a11de...` at
`PUSH-AUDIT.md:1878` and `:1885`. The 60-day scheduled-workflow item is
recorded both in Future work and as a comment at
`.github/workflows/image-freshness.yml:25-29`. #22's six fixes are all
present in the tree at the lines the plan claims. Checks 6, 7 and 8 are
the three defect shapes. No part of the audit itself has shipped: Phase
6 trial-ran wave 1 once over `4151831^1..4151831`, and Phase 7 added
the harness, but there is no per-merge driver.

## Decisions

**D1. Wave 2 splits by what each brief reads, not by merge.** This is
the judgement of the phase and the one most likely to be argued with.

Running the whole of wave 2 per merge is sixteen landings times four
briefs, which is sixty-four sub-agents. The runbook names that outcome
directly (`PUSH-AUDIT.md:91-94`): "at a dozen merges that is hundreds
of command runs and dozens of sub-agents, and an audit that size gets
truncated, which is a partial run that reports clean."

The same sentence gives the principle to apply: "a plan whose phases
landed as several merges **splits the checks by what they read**,
rather than running everything once per merge." The runbook applies
that principle to wave 1's eighteen checks and then, two clauses later,
sends the whole of wave 2 per merge. This phase applies the principle
to wave 2 as well, because the briefs differ in what they read:

* **2a (code quality), 2b (test review) and 2c (documentation) run
  once**, over the final tree with the full range available to them.
  Comment proportion, file size, test coverage and documentation
  accuracy are properties of the tree as it now stands. A finding is
  laid at the tree, and the fix lands in the tree; knowing which of
  three merges first made `build.sh` too long changes nothing about
  either. 2c in particular is the brief the cross-phase question
  belongs to -- the doc page phase 2 made wrong and phase 5 never
  revisited -- and that question is invisible to an agent reading one
  merge.
* **2d (security and publishing) runs per batch**, because its subject
  matter is the kind that can be introduced and then removed. A secret,
  a private hostname, or an `issues: write` that was granted in one
  landing and withdrawn in the next is absent from the tip and visible
  only in a diff. That is precisely where "a hit has to be laid at the
  landing that introduced it" bites, and it is the only brief for which
  it does.

Cost: three plus seven, so ten wave-2 sub-agents rather than sixty-four.

**D2. #2 is excluded with its reason stated; #15 is read thin.**

#2 merged at 06:23Z on 2026-09-12, before #3 bootstrapped the plan at
11:12Z the same day. The shared block scopes the phase to "the whole
plan's work", and #2 is not the plan's work -- the master plan names it
twice as prior work (`:185`, `:4167`). It is therefore excluded, but
the exclusion is stated rather than silent, because it is the one
unenumerated landing that touches `build.sh` and `tools/` and so is the
one counter-example to the exclusion paragraph's safety argument. The
residual is recorded in D3.

#15 joins #3, #4, #21 and #61 as read thin: `README.md` only, read for
false factual claims and for whether the deployment name it removed
stayed removed.

**D3. Check 12 runs with its gap recorded, and the gap is stated
precisely rather than generally.** `~/.sf-audit-private-names` is
absent and `SF_AUDIT_PRIVATE_NAMES` unset; the operator has chosen to
run without writing it. Check 12 then prints `NO PATTERN FILE`
(`PUSH-AUDIT.md:1786-1792`) and its two built-in patterns still run
(`:1756-1757`), and it does not fail wave 1 (`:2048`).

Stating that as "check 12 recorded a gap" would be true and useless.
The precise residual is the intersection of three facts: check 12 is
diff-only, so it never reads the twenty-two excluded landings or #2;
without a pattern file it runs two built-in patterns rather than the
deployment's own names; and check 13 (gitleaks) reads history rather
than the diff, so **secrets** in those landings are covered even though
private names are not. What is therefore read by nothing is: *a private
hostname or IP address that entered in an excluded or pre-plan landing
and was removed again before the tip.* This repository is public and
#15 was exactly a leaked deployment name, so this is the audit's
sharpest stated gap and it goes in the report in those words.

One mitigation is available without operator input, and step 8d takes
it: run check 12's two built-in patterns over the full history
reachable from `HEAD` rather than over the range. That is not the
runbook's command and is recorded as a supplement, not as check 12
passing. It closes the history half of the residual, leaving only
"a name the two built-in patterns do not match".

**D4. Checks 4, 14 and 17 are a third category the runbook's split does
not have.** The split is binary -- read whole at the tip, or grep the
diff -- and these three fit neither. Each uses the range to *select*
files (shell files touched, touched files over the size threshold,
documentation touched) and then evaluates a property of those files
*at the tip*: syntax, length, content. Running them per merge would
re-evaluate the same tip file once per landing that touched it and
report it as several findings.

They run once, over the union of files touched across the whole range.
This phase names the category -- range-selected, tip-evaluated -- and
the runbook should gain it; that is recorded as a finding for the
runbook rather than edited in here, because changing `PUSH-AUDIT.md`
mid-audit invalidates Phase 7's extraction-equality guarantee.

**D5. Seven batches, by coherent work unit.** Each is at most three
landings, and every finding names its sha; an agent given three
landings diffs each against its own first parent
(`git diff <sha>^1 <sha>`) and never a spanning range.

| Batch | Landings | What it is |
|---|---|---|
| A | 3423343 (#12), 8a179b6 (#22) | Phase 1 and its remediation |
| B | da7683b (#23), 65deaf6 (#27), 76d080a (#34) | Phase 2, the move |
| C | 46ddb37 (#18), abc3791 (#24), 81b51e2 (#26) | CI VM build environment |
| D | b04af56 (#40) | Phase 3 |
| E | a75db0b (#20), 4151831 (#42), 77d8e76 (#43) | Phase 5, standards |
| F | d927bd5 (#53), 9503ab5 (#62), 44fe26d (#63) | Branch rename, supply chain |
| G | 38400f8 (#66) | Phase 7, the harness |

Batches A-G are the sixteen code-bearing landings. #3, #4, #15, #21
and #61 are read thin and get no batch and no wave 2. Note that #22, #18, #24,
#26, #53, #62 and #63 belong to no numbered phase, so the Execution
table's `Merged` column neither does nor can record them -- which is
this phase's answer to the management checklist's first question for
those seven.

**D6. Five items carried in from elsewhere.** Each gets a verdict:
check 2's hand-maintained suite total, unguarded and rotting
(master plan `:3670-3686`); R3, the reach of `issues: write`, to be
checked under checklist item 3 (`:635-637`); the reason #53 is in range
at all, which is the publish gate (`:945-951`); round 2's ten
untriaged `consider` items from #66; and Phase 7's two unmet
definition-of-done criteria, of which the list of what each wave-1
command did before 7c changed it is the one that bears on how far this
audit should trust a wave-1 command.

## Step plan

| Step | Effort | Model | Isolation | Brief for sub-agent |
|------|--------|-------|-----------|---------------------|
| 8a | medium | sonnet | none | Run wave 1's whole-tree checks over the tip at the phase branch head: 1, 2, 3's first command, 6, 7's `build.sh` loop, 8's first four commands, the first command of each of 9, 10 and 11, and 13. Build the venv first (`PUSH-AUDIT.md:316-346`, pinned `shellcheck-py` and `pyyaml>=6,<7`, needs PyPI). Check 13 needs the `zricethezav/gitleaks:v8.16.0@sha256:3a96a8a11de...` container at `:1878`; Docker is present, the image is not pulled, the clone is not shallow. Report every command's output verbatim, **including the ones that print nothing** -- a command that prints nothing looks identical whether it found nothing or read nothing, which is the failure class this runbook is organised around. Do not fix anything. |
| 8b | medium | sonnet | none | Run checks 4, 14 and 17 once over the union of files touched across the whole range, per D4. Build the union with `git diff --name-only <sha>^1 <sha>` for each of the sixteen code-bearing shas in D5, concatenated and deduplicated; put every flag before `--`. Then evaluate each check against those paths **at the tip**, not at the landing. Report the union itself as well as the verdicts, so the next reader can check the file set. |
| 8c | high | opus | none | Run wave 1's per-merge diff greps for one batch of D5: checks 5, 8's diff commands, 11, 12, 15, 16, 18, and the second command of each of 9, 10 and 11. Diff each landing against its own first parent, never a spanning range (`PUSH-AUDIT.md:98-103` says why). Every finding names the sha. Check 12 will print `NO PATTERN FILE`; record that line rather than treating it as a pass. Seven runs, one per batch. |
| 8d | medium | sonnet | none | The D3 supplement, not a runbook command: run check 12's two built-in patterns (`PUSH-AUDIT.md:1756-1757`) over the full history reachable from `HEAD` rather than over a range, and report hits with the commit that introduced each. Label the result a supplement in the report; it does not make check 12 pass. |
| 8e | high | sonnet | none | Wave 2's briefs 2a, 2b and 2c as written at `PUSH-AUDIT.md:2089`, `:2321` and `:2445`, run once over the final tree with the whole range available, per D1. Substitute `<RANGE>` before handing over -- the brief says to stop if the placeholder is still present. Note for 2b that the runbook's statement of the suites' dependencies was corrected on 2026-12-25: the suites between them also need rsync, curl, ssh-keygen, GNU awk, GNU grep and PyYAML, and `tools/test-push-audit.sh` asserts its own at startup. Three runs, one per brief. |
| 8f | high | opus | none | Wave 2's brief 2d (security and publishing, `PUSH-AUDIT.md:2616`) for one batch of D5, per D1. This is the brief that runs per batch, because a secret, a private hostname or an `issues: write` granted and withdrawn is absent from the tip and visible only in a diff. Carry R3 (`:635-637`) into the batches that touch workflow permissions. Answer the runbook's own question for this repository: does a broken change publish nothing, or publish something wrong? Seven runs, one per batch. |
| 8g | high | opus | none | Triage everything 8a-8f returned. Every one of the eighteen checks gets a verdict or a sentence saying why it does not apply; every finding gets a severity and the sha it is laid at; the D3 residual is stated in D3's words. Give the five D6 carry-ins a verdict each. Write the result into this file under *Audit result*, and record in one sentence where the audit found nothing -- the shared block says that is a real result. Do not fix anything. |
| 8h | medium | sonnet | worktree | Only after 8g is reviewed. Open the findings pull request, separate from this phase's, per `PLAN-TEMPLATE.md:224-227`. One commit per finding. A finding declined rather than fixed says why, in the plan, where the next reader finds it. |

## Risks and mitigations

**R1. The audit gets truncated and reports clean.** This is the failure
the runbook names and the reason D1 exists. Mitigated by the step count
being ten wave-2 runs rather than sixty-four, and by 8g's requirement
that every one of the eighteen checks carries a verdict: a missing
verdict is visible, where a check that silently did not run is not.
Checked by the management session against the eighteen-item list, not
by the sub-agents.

**R2. A sub-agent reports a command that printed nothing as a pass.**
Phase 6 found forty-nine fix-level defects of exactly this shape across
fourteen rounds. Mitigated by 8a's brief requiring verbatim output for
the silent commands, and by Phase 7's suite covering checks 2, 6, 7, 9
and 10 -- but only those five, so the thirteen uncovered checks carry
the original risk and the report says which.

**R3. The venv or the gitleaks pull fails and a check is skipped.**
PyPI is reachable and Docker works as of 2026-12-25, but the gitleaks
image is not local and needs a pull. Mitigated by 8a reporting the
setup as part of its output; an unavailable tool is recorded as a check
that did not run, never as one that passed.

**R4. `PUSH-AUDIT.md` changes during the audit.** Phase 7's guarantee is
that the suite extracts what ships; an edit mid-audit breaks the
correspondence between what was run and what is recorded. Mitigated by
D4: findings about the runbook are recorded, not applied, until 8h.

**R5. The range is wrong a third time.** It was wrong on 2026-11-28 and
again on 2026-12-06, and this survey found two more landings in no
category. Mitigated by the reconciliation being arithmetic rather than
narrative: fifty merged pull requests, sorted into sixteen code-bearing (D5), five
read thin (#3, #4, #15, #21, #61), six cited to the interim run (#5-#9,
#14) and twenty-three excluded (the twenty-two housekeeping merges plus
#2), which sums to fifty exactly. Any future landing breaks the sum,
which is the point: the range was wrong twice before because it was
checked as a narrative rather than as arithmetic.

## Audit result

Run on 2026-12-25 over `origin/develop...HEAD` with
`AUDIT_RANGE` set in every shell, by the split D1 and D4 decided:
wave 1's whole-tree checks once, its diff greps and wave 2d per batch,
and wave 2a-2c once over the final tree. Twenty read-only sub-agents,
plus the 8g triage: one whole-tree reader (8a), one range-selected
reader (8b), seven batch readers (8c), the supplement reader (8d),
three wave-2 readers (8e) and seven wave-2d security readers (8f). Fifty merged
pull requests were dispositioned -- sixteen code-bearing in batches
A-G, five read thin, six cited only as interim states, twenty-three
excluded (twenty-two housekeeping and #2 per D2).

Nothing was fixed. Findings land in their own pull request, per the
shared block.

### The result in one paragraph

The audit's own harness is the thing it found most wrong with. Of the
twenty-odd findings below, the largest group is a single class: **a
check or a test that reports clean because it read nothing, or a claim
of coverage that the code does not provide.** Four findings are a
comment or a document stating a guarantee that is demonstrably absent,
one of them in a close-out commit written during this phase. Three
wave-1 checks have a scope narrower than their own titles imply. The
runbook was written to catch exactly this failure mode in the code it
audits; it does not yet apply it to itself.

### Wave 1: the eighteen checks

| # | Verdict | Evidence |
|---|---|---|
| 1 | **FINDING** | `check-added-large-files` is inert without `--enforce-all`: with a 600 KB file present and `--all-files` it printed `(no files to check) Skipped`. Check 1's comment calls it "the only thing standing between this repository and a committed image". |
| 2 | CLEAN, with a carried finding | 11 suites, 262 passed, 0 failed, rc 0. The total is hand-maintained; see D6 and the systemic finding. |
| 3 | CLEAN | Silent, exit 0, read all 1,179 lines of `build.sh`. |
| 4 | CLEAN | 20 shell files parsed over the union of 56 touched files, 0 failed, 33 skipped as non-shell, 3 absent at the tip. Run once per D4. |
| 5 | **FINDING** | Reason-free `SC2016` suppressions: six in #22 (four reason-free, all test fixtures) and three live at `tools/test-publish.sh:270,:297,:301`. |
| 6 | CLEAN at the tip, **and structurally unasserted** | 34 dispatch blocks parsed, control exited 1 as expected. No release mismatch today. But see the highest-severity finding: nothing runs check 6 against the real `build.sh`. |
| 7 | CLEAN | Census only; 18 assertions in the suite. |
| 8 | CLEAN | First four commands over the final tree; 8.4 printed the expected nine lines. |
| 9 | CLEAN, **and blind** | 8 workflows parsed. The diff grep returned nothing on all three of batch F's ranges, including #53's four `branches:` rewrites and all five gate rewrites. See the harness findings. |
| 10 | CLEAN, **and narrower than its title** | `GRANTED: report-build-failures is granted issues and runs no build code`. The parser reads one file; the repository has five `issues: write` grants. |
| 11 | **FINDING** | Baseline says six `set -x` lines; the tree has seven. The extra is `tools/test-push-audit.sh:326`, from `ce41598`. |
| 12 | Ran with its gap recorded, per D3 | `NO PATTERN FILE`; two built-in patterns ran. Step 8d supplemented it over full history: 237 commits, three hits. See the residual below. |
| 13 | CLEAN | Pinned `zricethezav/gitleaks:v8.16.0@sha256:3a96a8a1…` container pulled, digest matched, 185 commits scanned, no leaks; the control found one. |
| 14 | **FINDING** | Three files over the size rule, none pre-existing: `PUSH-AUDIT.md` 2,917, `tools/test-push-audit.sh` 1,527, `build.sh` 1,179. |
| 15 | **FINDING** | Six lines over 120 characters at the tip, all in `tools/`: `image-matrix.sh:69`, `test-build-failure-issue.sh:261`, `test-push-audit.sh:536`, `:580`, `:1014` and `:1166`. The first run reported only the first; the other five were found when the verdict was cross-checked against the tip. |
| 16 | CLEAN | One accepted `# audit-ok: github-hosted-runner` in #40. |
| 17 | CLEAN | Documentation touched in the range. |
| 18 | CLEAN by vacuity, **and blind** | Read nothing on five of seven batches. Its token list omits `temp.qcow2`, the filename from the defect it exists to catch. |

### Wave 2

2a, 2b and 2c ran once over the final tree; 2d ran per batch. 2b's
mutation testing was the single most informative step of the phase and
is the source of the highest-severity finding.

### Findings

Each is laid at the commit that introduced it, or at the runbook where
the defect is the runbook's own.

**Highest. The two-year defect this plan exists to prevent is
structurally unasserted.** `38400f8` (#66).
`tools/test-push-audit.sh:1000-1016` runs check 6 against
`new_fixture check6-release-mismatch` and asserts the *planted*
MISMATCH strings. No invocation runs check 6 against the real
`build.sh`. 2b's mutation testing executed all 34 dispatch sites and
found the glued-space mutant caught 34/34 and the dropped-agent-arg
31/31, but a wrong release, a wrong element, a wrong output filename
and a whole deleted block each survived **0/34** -- that is, the
`debian-gnome:12`-from-bullseye defect itself survives all 262 checks.
The build-time control (`elements/verify-release`) is real and is why
this is a coverage finding rather than a live defect, but no CI gate
would catch a regression of it. 2b's recommendation, which this audit
endorses: replace the unguarded 262 with a base-versus-HEAD per-suite
comparison that reports any count that fell.

(Issue #83.) **High. Fork pull requests execute pull-request-controlled code on a
self-hosted runner, with no fork guard.** `a75db0b` (#20),
`.github/workflows/ci.yml:7-59`. `:8` is `on: pull_request` with no
`head.repo` condition; `:17` and `:53` are
`runs-on: [self-hosted, static]`; `:39` runs `pre-commit run
--all-files`, which executes hook repositories named in the pull
request's own `.pre-commit-config.yaml`; `:62` runs
`tools/run-tests.sh`, which globs and executes `tools/test-*.sh` from
the pull request's tree. The only `if:` in the file is `always()`.
This repository knows the risk and applied the guard elsewhere:
`codeql-analysis.yml:110` carries
`github.event.pull_request.head.repo.full_name == github.repository`,
and its comment says "running a stranger's build there is the worse
risk". `ci.yml` is the only workflow at the tip that reaches
pull-request code on a self-hosted runner without it. Whether it is
exploitable today turns on a repository setting that is not exported
(see the low finding below), so this needs an operator check as well as
a fix. The fix is that expression on two jobs.

*Nothing owns this gap, which was checked before reporting it.*
`PLAN-fork-guards.md:887` records that `images` "carries the guard",
which is true of `codeql-analysis.yml` and was never a claim about
`ci.yml`; the same passage records that `images` is "audited for
`eol-distro` and `security-policy` only … so no criterion in this plan
will ever read it", and `:897` that the fleet survey "omits `images`
for that reason". So the fleet sweep will not reach `ci.yml`, and
`plan-blockers` records nothing for `fork-guards` in this repository.

**High, regression exposure. The `temp.qcow2` guard's protection is a
comment.** `8a179b6` (#22). The guard at `build.sh:694-706` is correct
on its own terms, and the relative-path coherence of `:702`, `:731`,
`:757` and `:762` was verified. But `temp.qcow2` occurs nowhere in any
test: no `tools/test-*.sh` mentions it, none exercises `build_one`'s
guard, and check 18's token list omits it. The most severe finding of
the 2026-10-08 audit -- the runbook's own canonical "publishes
something wrong" shape -- is defended by prose alone, and any reorder
of `build_one` reintroduces it with `shellcheck`, `bash -n` and
`tools/run-tests.sh` all green.

(Issue #84.) **Medium. GitHub secrets reach `disk-image-create` and every element
hook, and the comment denying it is false.** `da7683b` (#23).
`build.sh:730` strips `SF_IMAGES_PUBLISH_TARGET` and `RSYNC_RSH`;
`image-build.yml:153,155` preserve those two plus `SF_IMAGES_LOKI_URL`
and `SF_IMAGES_LOKI_TENANT`, both sourced from `secrets.*` at
`:147-148`. The comment at `:725-726` claims the strip "keeps them out
of the build and its log", which is false for the Loki pair.

*Latent, not published -- and the margin is thinner than it looks.*
Nothing under `elements/` references `SF_IMAGES_*` or `LOKI` (zero
hits), and the only environment serialisation in diskimage-builder is
`disk-image-create:28`, which exports `DIB_*` alone. But the common
defence offered for this -- that `set -x` output escapes to the masked
Actions log -- is **false**: `disk-image-create:216` is
`exec 1> >( … outfilter.py … ) 2>&1`, so diskimage-builder merges its
own stderr into stdout for the whole run, and `build.sh:731` pipes
stdout into `tee`. Element hook traces do reach the published log.
The only thing standing between the Loki pair and publication is that
nothing currently prints it. The fix costs two tokens: both variables
are read at `build.sh:190-191` and passed explicitly by
`push_log_to_loki`, so `disk-image-create` never needs them.

*Attribution: omission, not decision.* `099d210` took an automated
review item whose wording named exactly the publish target and
`RSYNC_RSH`, and the scrub inherited that scope; the same pull request
had already added the Loki pair to `--preserve-env`. Its claim that
"a sweep found nothing else that writes the environment into a
published file" answers what prints, not what else is secret. No text
anywhere argues the pair should stay.

(Issue #85.) **Medium. Editing a fence in `PUSH-AUDIT.md` changes what CI executes,
and nothing lints it.** `38400f8` (#66).
`tools/test-push-audit.sh:237-258` extracts fences and `:472-484` runs
them as `bash` under `tools/run-tests.sh` in `ci.yml`'s `unit-tests`
job. Proved in a disposable clone: one line added inside check 2's body
leaves a diff reading `PUSH-AUDIT.md | 1 +`, `tools/run-tests.sh` exits
0 printing "All suites passed.", the suite prints 72 passed -- and the
injected command runs five times. The inventory assertions constrain
fence and check *structure* only; adding a fence or a check dies,
editing one does not. `.pre-commit-config.yaml:26` scopes shellcheck to
`^(tools/.*|build\.sh)$` and `identify` tags `PUSH-AUDIT.md` as
markdown, so these are the only executed-in-CI shell lines in the
repository that neither shellcheck nor `bash -n` reads, and no
CODEOWNERS exists to compensate. This compounds with the fork-guard
finding: that same unguarded job is the executor.

**Medium. A documented guarantee the suite does not provide.**
`b04af56` (#40). `tools/build-failure-issue.sh:208` keys on
`'Build ' + image` and must match `image-build.yml:80`
`name: Build ${{ matrix.image }}`; the coupling is duplicated with no
guard, and `tools/test-build-failure-issue.sh` never reads the workflow
at all. Its comment at `:10-11` nonetheless states that "a rename of
the build job breaks this suite rather than quietly filing nothing".
Renaming the job leaves all 262 checks green while every image is filed
as a failure every night. Direction is safe -- never a false
`resolve` -- but it floods the one reporting channel the plan says must
stay trustworthy. Fix: have the suite parse `name:` out of the workflow.

**Medium. A test comment claims this repository's worst historical
defect and does not cover it.** `77d8e76` (#43).
`tools/test-build-dispatch.sh:88-94` says the guard-label/output-label
set diff "catches … the copy-paste slip that published Debian 11 under
three Debian 12 names for two years". It does not: in that defect
nothing disagreed with itself, as the master plan's own correction at
`:4102-4111` records. The set diff compares only the directory
component; the release assertion is merely non-empty-and-no-slash; the
element list merely non-empty; the filename asserted only to end
`.qcow2`. The cited defect passes every check in the suite. Fix the
comment and point at `verify-release` as the real control; do not
extend the test, since a table of expected release tuples would
duplicate the table under test.

**Medium. The run summary cannot record what was published.**
`3423343` (#12). `build.sh:355-357` reports Requested, Stopped,
Published, Built, Failed and Not attempted, but `Published` only ever
says "nothing; --no-push was given". There is no per-image
publish-or-announce record, so the one durable record of a run cannot
distinguish "published and announced" from "published but not
announced".

**Medium. `build.sh` crossed the size rule during this plan.**
`8a179b6` (#22). 467 lines at `07c5586`, 785 at #12, **1,003 at #22**,
1,249 at #23, 1,270 at #27, 1,172 at #34, 1,179 at the tip. The
crossing is #22's, not pre-existing, and no reason is stated anywhere.

**Medium, documentation. A documented verification cannot work.**
`docs/nightly-build.md:63-73` tells the reader to fetch
`…/debian:13/latest.qcow2.log`, which cannot exist: `build.sh:769-770`
and `:839` create and rsync only `latest.qcow2`, and logs ship under
dated names. The documented `curl | grep` prints nothing, so the
answer to "is my change live?" is a silent empty result.

**Low. Keeper names from the far end decide what is deleted, without a
containment guard.** `da7683b` (#23), `build.sh:916-924` and
`:975-979`. The parser accepts any name matching `*.qcow2` with no `/`
rejection and no `realpath` confinement, and the name is then used as
`touch "${staging}/keep/${keeper}"`. A listed `../x.qcow2` would touch
outside `keep/`, succeed, and leave the keep list silently missing that
entry -- so the `--delete` rsync removes an image the arithmetic chose
to keep. This is `path-traversal-review`'s exact shape and the guard it
asks for is absent. Not reachable from anything in this repository:
`rsync --list-only` never emits `../` and the far end is
`rrsync`-restricted, so it needs a compromised publish host. It is
listed low for reachability but it fails as *publishes something
wrong*, which is the unrecoverable half. Fix: reject any listed name
containing `/`.

**Low. Interrupted uploads leave unreclaimable partials on the
document root.** `da7683b` (#23), with frequency raised by `81b51e2`
(#26); `build.sh:835` and the sweep at `:987-989`. Proved by
experiment: mid-transfer the destination holds
`.img-<date>.qcow2.XXXXXX`, dot-prefixed and mode 0600; after `kill -9`
it remains; and the sweep can never delete it, because the dot-name
matches neither `--include` and excluded files are protected from
`--delete`. Each is up to ~1.9 GB on the document root the whole fleet
boots from, with no alert. No delete decision is corrupted --
`prune_published_in` correctly ignores it. Cheapest fix: have the sweep
count the dot-prefixed entries it already sees in the listing and warn.

**Low. The configuration export omits the two settings that decide the
fork-guard finding.** `.github/exported-config/repository-settings.json`
records fourteen merge and feature flags and nothing about Actions
policy -- neither the fork-pull-request approval requirement nor
`default_workflow_permissions` -- and `rulesets-summary.json` is `[]`.
The export exists so the configuration is reviewable in-tree; on the
one question a reviewer of a self-hosted CI repository most needs to
ask, it is silent.

**Low. `PLAN-TEMPLATE.md` describes a repository that no longer
exists.** `:45-50` says `build.sh` runs from cron and that cron mails
root -- no cron reference survives anywhere -- and `:27-28` says "There
are no unit tests", against eleven suites and 262 cases.

**Low, test harness.** `tools/test-push-audit.sh`: `fixture_guard`
(`:403-421`) resolves with `pwd -P` and rejects anything outside
`${WORK}`, but `new_fixture` (`:434-438`), `plant_script` (`:445-456`)
and `plant` (`:572-580`) write with no guard, safe today only because
every argument at every call site is a literal; and `expect_killed`
(`:676-680`) counts `rc == 124` as a kill unconditionally while
`assert_ran` (`:508-514`) counts the same status as a failure to
measure, so a slow runner turns real cases red and mutant cases green.

**Low, latent.** `build.sh:290-294`:
`urllib.request.Request(os.environ['LOKI_URL'], …)` sits outside the
`try`, so a URL with no scheme raises an uncaught `ValueError` printing
the value verbatim; `|| true` swallows the status, not the output. It
reaches the Actions log and cron mail, never `${output}.log`. Predates
this plan (`bc576dd`) and is recorded as an issue, not a finding.

### Systemic

**At least five hand-maintained numeric baselines, of which one
self-asserts.** Check 2's suite floor, check 11's `set -x` count, the
`WANT_BLOCKS`/`WANT_CHECKS` inventory, the size thresholds and the
dispatch-site count are each a number a human must remember to update;
only check 2's floor is asserted by the suite itself. Two of this
audit's findings are instances (check 11's six-versus-seven, and the
suite total). This is the mechanism behind the audit's dominant class,
and it is the one worth fixing structurally rather than finding by
finding.

**`tools/test-push-audit.sh` is a self-reporting file that nothing
excludes.** Its `UNCOVERED` array carries one comment per uncovered
check, and those comments are themselves matched by the checks they
name: check 11's pattern fires on its own `set -x` comment line and
check 16's on its own TODO line. Check 8's shape escapes only because
`sudo-` has a hyphen where the pattern wants a space.

### Self-findings

Two defects of exactly the audited class were introduced by this
phase's own close-out commit, `f51f5fd`, and are recorded rather than
quietly fixed:

1. It grew `PUSH-AUDIT.md` from 2,910 to 2,917 lines with no stated
   reason, against the rule the file embeds at `:2209-2213` that a file
   already over 1,500 lines may not grow without a reviewed baseline
   edit.
2. Its correction to the wave-2b dependency brief is **still false**.
   It replaced "all eleven need only bash, git and python3" with "ten
   of them need only bash, git and python3", but `tools/test-publish.sh`
   needs `rsync`, `tools/test-check-image-freshness.sh` needs `curl`,
   and `tools/test-publish-credentials.sh` needs `rsync` and
   `ssh-keygen`. `tools/run-tests.sh` omitted them too. The headline
   claim was fixed and the remainder was not checked -- the same
   incompleteness this audit keeps finding. Corrected in this pull
   request: the brief and `tools/run-tests.sh` now name the tools.

### The residual from D3, in D3's words

*A private hostname or IP address that entered in an excluded or
pre-plan landing and was removed again before the tip.*

Step 8d took the one mitigation available without operator input and
ran check 12's two built-in patterns over the full history reachable
from `HEAD`: 237 commits, three hits. One is a private hostname
readable in public history at a pre-plan commit, in two blobs, removed
from the tree by #15 and #6 and absent at the tip, and also present in
that commit's message, which check 12 never reads. One is RFC1918 CIDR
in a 2022 playbook, removed in 2022. Because the hostname entered
before the plan, it is an issue to file rather than a finding, and it
is an operator decision because the remedy is history rewriting on a
public repository. The name itself appears nowhere in this record.

That supplement closes the history half of the residual. What remains
unread by anything is a private name the two built-in patterns do not
match.

### The union checks 4, 14 and 17 ran against

Fifty-six files, the union of those touched by the sixteen
code-bearing landings, each diffed against its own first parent. Twenty
are shell by extension or shebang and were parsed by check 4 (0 failed);
thirty-three are not shell; three no longer exist at the tip and are
marked. Recomputed for this record rather than taken from the step
report, and it agrees with it.

* `AGENTS.md`
* `ARCHITECTURE.md`
* `build.sh`
* `docs/build-host.md` -- absent at the tip
* `docs/nightly-build.md`
* `docs/plans/PLAN-image-build-modernisation.md`
* `docs/plans/PLAN-image-build-modernisation-phase-02-move-the-build.md`
* `docs/push-audit.md`
* `elements/sf-agent/element-deps`
* `.github/actionlint.yaml`
* `.github/workflows/ci.yml`
* `.github/workflows/codeql-analysis.yml`
* `.github/workflows/export-repo-config.yml`
* `.github/workflows/gitleaks.yml`
* `.github/workflows/image-build.yml`
* `.github/workflows/image-freshness.yml`
* `.github/workflows/pr-re-review.yml`
* `.github/workflows/pr-retest.yml`
* `.github/workflows/renovate.yml` -- absent at the tip
* `PLAN-TEMPLATE.md`
* `.pre-commit-config.yaml`
* `PUSH-AUDIT.md`
* `README.md`
* `renovate.json`
* `tools/build-failure-issue.sh`
* `tools/check-image-freshness.sh`
* `tools/fixtures/push-audit/check2-run-tests-planted.log.in`
* `tools/fixtures/push-audit/check2-run-tests-real.log.in`
* `tools/fixtures/push-audit/check2-run-tests-short.log.in`
* `tools/fixtures/push-audit/check2-run-tests-silent.log.in`
* `tools/fixtures/push-audit/check7-fn-also-top-level.sh.in`
* `tools/fixtures/push-audit/check7-fn-late-export.sh.in`
* `tools/fixtures/push-audit/check7-late-export.sh.in`
* `tools/fixtures/push-audit/check7-multi-finding.sh.in`
* `tools/fixtures/push-audit/check7-spaced-opener.sh.in`
* `tools/fixtures/push-audit/check7-unscoped-opener.sh.in`
* `tools/fixtures/push-audit/check9-added-triggers.yml.in`
* `tools/fixtures/push-audit/check9-list-triggers.yml.in`
* `tools/fixtures/push-audit/check9-planted-triggers.diff.in`
* `tools/fixtures/push-audit/mutations.txt`
* `tools/fixtures/push-audit/substitutions.txt`
* `tools/freshness-issue.sh`
* `tools/image-matrix.sh`
* `tools/publish-credentials.sh`
* `tools/run-tests.sh`
* `tools/test-build-arguments.sh`
* `tools/test-build-dispatch.sh`
* `tools/test-build-failure-issue.sh`
* `tools/test-check-image-freshness.sh`
* `tools/test-freshness-issue.sh`
* `tools/test-image-matrix.sh`
* `tools/test-publish-credentials.sh`
* `tools/test-publish.sh`
* `tools/test-push-audit.sh`
* `tools/test-run-summary.sh`
* `tools/test-self-update.sh` -- absent at the tip
### D6's five carry-ins

| Carry-in | Verdict |
|---|---|
| Check 2's hand-maintained suite total | **Confirmed rotting.** The real figures are 262 cases and 72 push-audit assertions, not the 260 and 70 recorded. Generalised into the systemic finding above. |
| R3, the reach of `issues: write` | **Answered, and wider than the question assumed.** Scoped correctly to `report-build-failures` within `image-build.yml`, verified with the parser before and after #40 -- but the repository has five grants, two of them workflow-level. |
| Why #53 is in range: the publish gate | **Confirmed in range, and the gate fails safe.** All five expressions moved consistently to `develop`; `git grep -nIi master -- .github/` returns nothing. Publishing something wrong would need the ref check removed *and* the environment policy widened -- two changes, one outside this repository. |
| Round 2's ten untriaged `consider` items from #66 | **Dispositioned in the close-out**, which recorded the untriaged round, the runbook dependency correction and the `gawk` dependency. One of its corrections is itself a self-finding above. |
| Phase 7's two unmet definition-of-done criteria | **Both remain unmet and both are now moot for trust.** The list of what each wave-1 command did before 7c changed it was the one bearing on how far this audit should trust a wave-1 command; this audit instead measured the commands directly, and found three blind (checks 9, 10, 18) and one inert (check 1), which is a stronger result than the list would have given. |

### Where the audit found nothing

Batches C, D, F and G produced no critical or high finding of their
own, and the credential handling was clean everywhere it was read: the
publishing key is written to `RUNNER_TEMP`, never passed as an
argument, parse-checked with `ssh-keygen -y` before any build, used
with `IdentitiesOnly`, `BatchMode`, `StrictHostKeyChecking=yes` and a
pinned `UserKnownHostsFile`, and shredded under `if: always()`. The
trigger surface is `workflow_dispatch` only on `image-build.yml` across
every landing that touched it, with no `pull_request_target` anywhere
in the repository at any point in the range. Suppressions in batch E
were verified empirically, by deleting each directive and re-running
pinned shellcheck, and only the suppressed code reappeared. Twelve
action pins were verified upstream. The two-rsync ordering, the
`--existing --ignore-existing` no-send property and the keep-set clamp
are correct. `#34` removed a root-run `git pull` and `exec` that ran
before the build, which was a path where the code that publishes is not
the code that was dispatched; that is a security improvement.

### What step 8h fixed, and what it declined

The operator chose to fix the high and medium findings and to decline
the low ones in writing. Twelve commits, one per finding except where
four runbook corrections shared one file and non-overlapping prose.

**Fixed.** Check 6 is now asserted against the shipped `build.sh`,
verified by planting the historical release mismatch and committing it:
the suite as it shipped reported 72 passed, 0 failed, and the new case
fails on it. The `temp.qcow2` guard has three cases, mutation-checked
against the guard deleted, moved below the build, defeated by a
recreated file, and its failure branch gutted. The build job's name is
derived from the workflow rather than duplicated. The dispatch guard's
comment claims what the check does. The Loki pair is stripped from the
build, with a second assertion that compares the workflow's
`--preserve-env` list against the strip's own `-u` list so the coupling
is checked rather than remembered -- and both halves fail when their
input is empty, which is the failure this audit found everywhere else.
A run now records which images it published and which went out
unannounced. `build.sh` states why it is long. Check 9 reads the
default branch and asserts the publish gate names it. The large-files
hook runs with `--enforce-all` and is no longer inert. The documented
log URL exists. Checks 10, 11 and 18 and the range rules say what they
can and cannot see, and `docs/push-audit.md` and `AGENTS.md` record
that editing a fence executes shell on a self-hosted runner.

The suite went from 262 cases to 282, and `tools/test-push-audit.sh`
from 72 assertions to 83.

**Declined, with the reason.** Each of these is recorded rather than
fixed, which is the point of saying so here.

* *Keeper names from the far end are used without a containment guard*
  (`build.sh:916-924`, `:975-979`). Declined because it is unreachable
  from anything in this repository: `rsync --list-only` never emits a
  `../` component and the far end is `rrsync`-restricted, so it needs
  an already-compromised publish host. It is listed low for that
  reason and not because its consequence is small -- it destroys
  published images, which is the unrecoverable direction -- so it is
  the first of the declined set to revisit if the publish target ever
  stops being `rrsync`-restricted.
* *An interrupted upload leaves an unreclaimable partial.* Declined as
  a change to the retention sweep, which is the one piece of this
  system that decides what gets deleted; a warn-only probe there is
  the right fix and belongs with the unannounced-image probe, not
  bolted on beside it. The partial is served under no name, so it
  wastes space rather than publishing anything.
* *The configuration export omits Actions policy.* Declined here
  because the export is generated by a fleet workflow rather than by
  this repository, so the fix belongs where the exporter lives.
* *`PLAN-TEMPLATE.md` describes a cron build and claims no unit tests.*
  Declined in this pull request: the template is a shared document and
  editing it from a findings branch would drift it from the fleet copy.
* *Two test-harness weaknesses* -- `fixture_guard` is not called from
  `new_fixture`, `plant_script` or `plant`, and `expect_killed` counts
  a timeout as a kill unconditionally. Both are safe as the code
  stands, the first because every call site passes a literal and the
  second because the red fires before the green. Declined as
  tidying rather than defects.
* *The `Request()` construction sits outside its `try`*
  (`build.sh:290-294`). Not a finding at all: it predates this plan,
  so it is an issue to file rather than something this phase fixes.

**Not fixed and not declined, because it is the operator's.** The
pre-plan private hostname in public history, the fork-pull-request
approval setting that decides whether the `ci.yml` finding was ever
live, the `images-publish` deployment-branch policy, whether `master`
is non-pushable, and the orphaned `RENOVATE_TOKEN`. Issues #83, #84
and #85 track the three security findings; #84 and #85 are closed by
this pull request and #83 remains open on the setting only.

### The shared block's five-item management checklist

The block requires a verdict on each, applied to the recorded ranges.

1. **Every recorded landing takes one of the forms the block allows.**
   All sixteen code-bearing landings are merge commits with two parents,
   each diffed against its first parent; no step used a spanning range,
   and D5 forbade one. The five thin reads are stated as such. Seven of
   the sixteen (#22, #18, #24, #26, #53, #62, #63) belong to no numbered
   phase, so the Execution table's `Merged` column neither does nor can
   record them; that is this phase's answer for those seven, and it is
   why the enumeration in the master plan rather than the table is the
   authority on what was audited.
2. **What runs unattended, and whether it reports its own failure.**
   The nightly build reports through `report-build-failures`, and
   `tools/check-image-freshness.sh` is the independent watchdog behind
   it. But `report-build-failures` is **terminal in the job graph** --
   `needs: [list, build]`, and no job needs it -- so any breakage in the
   reporter itself goes unreported rather than mis-published, and the
   freshness watchdog is the only backstop. Two named gaps: a bad image
   list exits 0 and files nothing by deliberate design, and the
   job-name coupling finding above would flood the channel rather than
   silence it. The self-update that ran unattended was removed by #34.
3. **No secret or token entered, and no private name entered a more
   public repository.** Gitleaks over 185 commits with the pinned
   container found nothing; the control found its planted leak. One
   private hostname is readable in public history, but it entered
   before this plan and is recorded as an operator decision, not a
   finding. The Loki pair reaches the build environment but is not
   printed; that is the medium finding above.
4. **What was removed or renamed has no consumer left.** Checked by
   `git grep -nI <token> -- . ':!docs/plans/'` for each, all returning
   zero: `build-host.md`, `renovate.yml`, `test-self-update.sh`,
   `self_update`, `SF_IMAGES_SELF_UPDATED`, `no-self-update`,
   `RENOVATE_TOKEN` and `RENOVATE_BASE_DIR`. `docs/build-host.md`'s
   content survives at `docs/nightly-build.md:94-95` and `:174-181` and
   as comments at `build.sh:601-617`. The `RENOVATE_TOKEN` repository
   secret has zero consumers in the tree and is an operator item below.
5. **A broken change fails closed.** Answered per batch, and the answer
   is yes in every path read but one. Within `build.sh` the publish
   gate is complete: `publish_image` and `prune_published` are called
   only from `build_one:779-789` under `do_not_push == 0`;
   `do_not_push` is assigned only at `:71` and `:104`; `publish_target`
   only at `:162` and `:176`; and the gate at `:162-178` is
   unconditional top-level code reached before any build. Two
   independent guards exit 2 on an empty publishing environment. A
   mis-edited gate yields a `--no-push` build or a loud pre-build
   failure, never a wrong publish. The interrupted-upload cases were
   proved by experiment to leave no file under a final name. **The one
   exception** is the seconds-wide window between the image rsync and
   the `latest.qcow2` rsync, which publishes something *right but
   unannounced*: it costs one of seven keep slots and leaves `latest`
   one night stale, and two readers independently reached the same
   warn-only fix. The unrecoverable direction is reached only by the
   far-end keeper-name finding, which needs a compromised publish host.

### Corrections this audit owes the runbook

Recorded here rather than edited into `PUSH-AUDIT.md`, because changing
the runbook mid-audit would invalidate Phase 7's extraction-equality
guarantee. All belong in the findings pull request.

1. **The split needs D4's third category**, range-selected and
   tip-evaluated, for checks 4, 14 and 17.
2. **Check 18's token list must include `temp.qcow2`**, which currently
   appears once in the whole runbook, inside 2d's brief.
3. **Check 9 needs a branch-semantics assertion.** Nothing in the
   repository checks it: not wave 1, not actionlint, not CodeQL. The
   closing direction -- a gate narrowed off the nightly's branch --
   produces a green, silent run, because `environment` evaluates to the
   empty string so no protection rule fires. The only detector left is
   the 72-hour freshness watchdog, which reports "stale" rather than
   "the gate is wrong". Assert that the five gate expressions name one
   branch and that it equals
   `git symbolic-ref refs/remotes/origin/HEAD`.
4. **Check 10's title should match its parser's scope**, or the parser
   should read every workflow.
5. **Check 1 should run `check-added-large-files` with
   `--enforce-all`**, or stop describing it as a guard.
6. **Wave 2b's dependency brief is still wrong** after this phase's
   correction; see the second self-finding.
7. **A note that editing a covered fence executes shell on a
   self-hosted runner**, and that this is why the `unit-tests` job must
   never gain a secret or a write token.

### Pre-existing, to file as issues rather than findings

The private hostname in public history (operator decision, above); the
`Request()`-outside-`try` value leak; `build.sh:737` and `:752` failing
open on a missing log, where `[ "" -lt 1 ]` exits 2 and the
success-marker assertion is skipped; the unanchored `grep -c "$label"`
dispatch match, where `.` is a regex metacharacter and a short label is
a prefix match, bounded today by `image-matrix.sh`'s character-set
validation on the CI path only; four third-party pre-commit hook
repositories pinned to mutable tags while actions are pinned to
digests; and `ARCHITECTURE.md:13-14` and `image-freshness.yml:15-17`
carrying stale descriptions.

A reported dangling pointer in `renovate.json` was **not** confirmed and
is not filed: at the tip the file is four lines extending
`local>shakenfist/development:renovate-fleet`, with no `prBodyNotes` and
no reference to the workflow #62 deleted. The step that reported it was
reasoning about the pre-#62 state.

The five first-party `@main` action references are **not** filed: the
fleet's `renovate-fleet.json` sets `pinDigests: false` for
`shakenfist/**` deliberately, justified by a branch ruleset requiring
review. The control exists outside this worktree.

## Verification and definition of done

Each item is something to run or to point at.

- [x] All eighteen checks in `PUSH-AUDIT.md` have a verdict in this
      file, or a sentence saying why the check does not apply.
- [x] The sum in R5 still holds: `gh pr list --state merged` returns
      fifty, and each is in exactly one category.
- [x] Every finding names the sha it is laid at, and no finding cites a
      spanning range.
- [x] Checks 4, 14 and 17 report against the union of touched files,
      and the union is printed in this file.
- [x] Check 12's `NO PATTERN FILE` line is quoted in the report, and
      the D3 residual is stated in D3's words rather than as "a gap was
      recorded".
- [x] The 8d supplement is reported and is labelled a supplement.
- [x] Each of D6's five carry-ins has a verdict.
- [x] Where the audit found nothing, that is stated in one sentence.
- [x] `pre-commit run --all-files` passes and `tools/run-tests.sh`
      reports eleven suites passing, unchanged by this phase.
- [x] `PUSH-AUDIT.md` is byte-identical to its state at 38400f8, except
      for the dependency correction made in this phase's close-out
      commit.
- [x] The findings pull request is open or the plan says, in writing,
      that there are no findings to land. Met by step 8h: the high and
      medium findings are fixed, and every declined finding is stated
      above with its reason rather than left as a silence.

## Back brief

Before executing any step, back brief the operator on the plan and how
the intended work aligns with it. Two gates in particular:

1. **Before 8c and 8f**, which are seven runs each and the bulk of the
   phase's cost: confirm D1's split and D5's batches. Both are cheap to
   change now and expensive after fourteen sub-agents have run.
2. **Before 8h**, which is a second pull request: confirm which findings
   are to be fixed and which declined, since a declined finding is a
   written statement in the plan rather than a silence.
