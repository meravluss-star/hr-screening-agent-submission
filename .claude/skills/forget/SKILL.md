---
name: forget
description: Delete a candidate from the screening agent's memory and files.
argument-hint: "<CAND-xxx>"
disable-model-invocation: true
---
Candidate: $ARGUMENTS

1. Find the record, its CV file in `data/cvs/inbox/`, the blinded copies and every report section, key line and state entry in `runs/`.
2. List exactly what will be deleted or edited and ask for confirmation.
3. After a yes: delete the record, the CV file and the blinded copies; remove the candidate's rows and sections from reports, keys, state and approvals.
4. Add to the journal only `{"ts":"","actor":"agent","event":"forget","candidate_id":""}`.
5. Give the Airtable record id: that record is deleted by hand. Say that Git history still holds older versions.
