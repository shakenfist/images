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
| 8e | high | sonnet | none | Wave 2's briefs 2a, 2b and 2c as written at `PUSH-AUDIT.md:2089`, `:2321` and `:2445`, run once over the final tree with the whole range available, per D1. Substitute `<RANGE>` before handing over -- the brief says to stop if the placeholder is still present. Note for 2b that the runbook's statement of the suites' dependencies was corrected on 2026-12-25: ten need only bash, git and python3, and `tools/test-push-audit.sh` needs GNU awk, GNU grep and PyYAML. Three runs, one per brief. |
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

## Verification and definition of done

Each item is something to run or to point at.

- [ ] All eighteen checks in `PUSH-AUDIT.md` have a verdict in this
      file, or a sentence saying why the check does not apply.
- [ ] The sum in R5 still holds: `gh pr list --state merged` returns
      fifty, and each is in exactly one category.
- [ ] Every finding names the sha it is laid at, and no finding cites a
      spanning range.
- [ ] Checks 4, 14 and 17 report against the union of touched files,
      and the union is printed in this file.
- [ ] Check 12's `NO PATTERN FILE` line is quoted in the report, and
      the D3 residual is stated in D3's words rather than as "a gap was
      recorded".
- [ ] The 8d supplement is reported and is labelled a supplement.
- [ ] Each of D6's five carry-ins has a verdict.
- [ ] Where the audit found nothing, that is stated in one sentence.
- [ ] `pre-commit run --all-files` passes and `tools/run-tests.sh`
      reports eleven suites passing, unchanged by this phase.
- [ ] `PUSH-AUDIT.md` is byte-identical to its state at 38400f8, except
      for the dependency correction made in this phase's close-out
      commit.
- [ ] The findings pull request is open or the plan says, in writing,
      that there are no findings to land.

## Back brief

Before executing any step, back brief the operator on the plan and how
the intended work aligns with it. Two gates in particular:

1. **Before 8c and 8f**, which are seven runs each and the bulk of the
   phase's cost: confirm D1's split and D5's batches. Both are cheap to
   change now and expensive after fourteen sub-agents have run.
2. **Before 8h**, which is a second pull request: confirm which findings
   are to be fixed and which declined, since a declined finding is a
   written statement in the plan rather than a silence.
