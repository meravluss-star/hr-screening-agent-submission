---
name: audit
description: Report what the screening agent did, from its journal.
---
Read `memory/journal.jsonl` and show in Hebrew, newest first: runs, Airtable writes (with record ids and fields), preference changes and deletions. Flag any Airtable write with no matching approval in `runs/`. Change nothing.
