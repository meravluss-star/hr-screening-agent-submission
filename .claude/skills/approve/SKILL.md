---
name: approve
description: Approve, reject or correct the proposals of a screening run and write the approved ones to Airtable.
argument-hint: "<run-id>"
disable-model-invocation: true
---
Run: $ARGUMENTS

1. Read `runs/<run-id>/report.md`. If the run id is empty, list the runs that have pending proposals and ask which.
2. Show the proposals. The recruiter decides per candidate. A rejection needs its own explicit approval naming the candidate.
3. Before writing, re-read each record from Airtable. If it changed since the report, show the difference and ask again.
4. For an approved rejection, after the recruiter's explicit yes, add the line `reject <recordId> CAND-xxx <date>` to `runs/<run-id>/approvals.txt`.
5. Write with at most 10 records per call. Updates use only Status, Stage, Notes. Notes are append-only: keep the old text and add `[date time][AI agent] ...`.
6. Never set Status "Hired". If a write fails, report what was and was not updated; do not retry without approval.
7. Record `human_decision` and `human_reason` in memory. When the recruiter overrules a recommendation, ask why and offer to save a rule with /learn.
