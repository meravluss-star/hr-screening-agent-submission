---
name: recruit
description: Give the screening agent a free-text goal, for example "prepare the new candidates for J-102". Also used by the daily run.
argument-hint: "<goal>"
---
Goal: $ARGUMENTS

You decide how to reach this goal (see CLAUDE.md). If the goal is empty, use: "new CVs for all open jobs".

Manual run on a repository with a remote: `git pull` first. A question such as "why did CAND-003 get less?" is answered from memory, with no screening and no new run.

Capabilities you may use, in the order you judge right:
- `bash tools/prepare.sh` (add `--job` when the goal is one job). Its manifest says what is new, duplicate, already screened, incomplete, too large or over the limit.
- Nothing new: write a short report and finish. Do not call subagents.
- Airtable read: compare `runs/<run-id>/keys.tsv` with the `ID key` and `Phone key` fields. Never copy keys into memory or the report.
- For each new file: hr-scorer, then hr-reviewer. On invalid output or a failed review retry the scorer once with the problems; if it fails again mark "manual review".
- A file that ends in manual review still gets its `missing_info`, flags and the review problems in the report.
- Timestamps come from the manifest run id or a tool result; never invent a time.
- Save candidate records, one journal line per run (`{"ts":"","actor":"agent","event":"run","run_id":"","goal":"","scored":0}`) and the report.
- Keep `runs/<run-id>/state.json` (what is done) so an interrupted run can continue. If one exists for an unfinished run, offer to continue it.

Report `runs/<run-id>/report.md`, in Hebrew:
1. Goal and result in two lines.
2. Ranked table: candidate id, source file, total, recommendation, review result, flags.
3. Per candidate: criterion, level, points, quote.
4. Duplicates, incomplete or skipped files, questions for the recruiter, conflicts.
5. "התוכנית שבחרתי": the steps you chose, what you skipped, what you changed and why.
6. Proposed Airtable actions (not performed): 75-100 Status "In progress" + Stage "Phone interview";
   50-74 Stage "Screening" + note; 0-49 suggest rejection, to be approved per candidate.

Then stop. Show the recruiter a short summary and say that `/approve <run-id>` performs approved actions.

If the goal says this is the scheduled daily run: nobody can answer. Ask nothing, write nothing to Airtable, record questions in the report and mark those candidates "manual review".

At the end of a run on a repository with a remote: `git add memory runs`, commit "Run <run-id>", `git push origin main`.
If the push is rejected: `git pull --rebase`, try once more, then report. Never force push.
