---
name: learn
description: Teach the screening agent a new preference.
argument-hint: "<preference>"
---
Preference: $ARGUMENTS

1. Refuse, with a short explanation, any rule about gender, age, origin, religion, family status, pregnancy, disability, military service or place of residence, directly or through a proxy.
2. Phrase the rule in one sentence, say which job it applies to (or all), and ask "לשמור?". Save nothing without a clear yes.
3. If it contradicts an existing rule, ask which one stays. At most 30 active rules.
4. Add a row to `memory/preferences.md` (id PREF-xxx, date, source), raise `rubric_version` of the affected job files (this asks for permission), and add a journal line.
