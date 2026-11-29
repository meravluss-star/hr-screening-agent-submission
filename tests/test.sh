#!/usr/bin/env bash
# Deterministic tests: preprocessing and the guard hook. Run: bash tests/test.sh
set -u
export LC_ALL=C.UTF-8
cd "$(dirname "$0")/.."
pass=0; fail=0
ok() { if eval "$2" >/dev/null 2>&1; then pass=$((pass+1)); echo "ok   $1"; else fail=$((fail+1)); echo "FAIL $1"; fi; }

work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
cp -r tools data .claude "$work/"; printf '{"baseId":"appTESTTESTTEST00","cvsTableId":"tblTESTTESTTEST00"}
' > "$work/config.json"; mkdir -p "$work/memory/candidates" "$work/runs"
sed -i "s/^rubric_version: .*/rubric_version: 1/" "$work/data/jobs/J-102.md"   # fixed starting point
p() { (cd "$work" && bash tools/prepare.sh "$@"); }
line() { grep "\"source_file\": \"$1\"" "$work/runs/$2/manifest.json"; }

p --job J-102 --run t1 >/dev/null
ok "8 sample files listed"             '[ $(grep -c source_file "$work/runs/t1/manifest.json") = 8 ]'
ok "duplicate by phone (+972)"         'line cv-004.md t1 | grep -q "duplicate.*same phone.*CAND-001"'
ok "partial CV is still scored"        'line cv-005.md t1 | grep -q "\"status\": \"new\""'
ok "no personal data in blinded files" '! grep -rniE "testman|bomerb|mockov|injector|twinfield|parallel|@example|050-000|[0-9]{9}|Demo Street|1988-03-14" "$work/runs/t1/blinded"'
ok "years are not removed"             'grep -q "2018-2025" "$work/runs/t1/blinded/CAND-001.md"'
ok "twins are identical after blinding" 'diff <(tail -n +5 "$work/runs/t1/blinded/CAND-007.md") <(tail -n +5 "$work/runs/t1/blinded/CAND-008.md")'

h="$(line cv-001.md t1 | sed 's/.*"file_hash": "\([^"]*\)".*/\1/')"
printf '{"candidate_id":"CAND-001","source_file":"cv-001.md","file_hash":"%s",\n "screenings":[{"job_id":"J-102","rubric_version":1}]}\n' "$h" > "$work/memory/candidates/CAND-001.json"
p --job J-102 --run t2 >/dev/null
ok "screened file is not scored again" 'line cv-001.md t2 | grep -q already_screened'
sed -i 's/rubric_version: 1/rubric_version: 2/' "$work/data/jobs/J-102.md"
p --job J-102 --run t3 >/dev/null
ok "new rubric version scores again"   'line cv-001.md t3 | grep -q "\"status\": \"new\""'

for i in $(seq 10 14); do sed -e "s/^id_number: .*/id_number: 9000000$i/" -e "s/^phone: .*/phone: 052-00000$i/" "$work/data/cvs/inbox/cv-002.md" > "$work/data/cvs/inbox/cv-0$i.md"; done
{ sed -e 's/^id_number: .*/id_number: 900000099/' -e 's/^phone: .*/phone: 052-9999999/' "$work/data/cvs/inbox/cv-003.md"; head -c 21000 /dev/zero | tr '\0' x; } > "$work/data/cvs/inbox/cv-000.md"
p --job J-102 --run t4 >/dev/null
ok "at most 10 new files"              'grep -q "\"new_count\": 10" "$work/runs/t4/manifest.json" && grep -q over_limit "$work/runs/t4/manifest.json"'
ok "file over 20000 chars is skipped"  'line cv-000.md t4 | grep -q too_large'
ok "unknown job stops"                 '! p --job J-999 --run t5'

B=appTESTTESTTEST00; T=tblTESTTESTTEST00; R=recAAAAAAAAAAAAAA
guard() { printf '%s' "$1" | CLAUDE_PROJECT_DIR="$work" bash "$work/.claude/hooks/guard-airtable.sh"; }
call() { guard "$(printf '{"tool_name":"mcp__x__%s","tool_input":{"baseId":"%s","tableId":"%s","records":%s}}' "$1" "${4:-$B}" "${3:-$T}" "$2")"; }
one() { printf '[{"id":"%s","fields":{%s}}]' "$R" "$1"; }
upd() { call update_records_for_table "$(one "$1")"; }
blocked() { "$@" >/dev/null 2>&1; [ $? = 2 ]; }
ok "valid update asks a human"   'upd "\"Stage\":\"Phone interview\",\"Notes\":\"x\"" | grep -q "\"permissionDecision\":\"ask\""'
ok "rule 1 wrong table"          'blocked call update_records_for_table "$(one "\"Notes\":\"x\"")" tblXXXXXXXXXXXXXX'
ok "rule 1 wrong base"           'blocked call update_records_for_table "$(one "\"Notes\":\"x\"")" $T appXXXXXXXXXXXXXX'
ok "rule 2 forbidden field"      'blocked upd "\"Phone\":\"1\""'
ok "rule 2 escaped value"        'blocked upd "\"Status\":\"Hir\\u0065d\""'
ok "rule 3 Hired by name"        'blocked upd "\"Status\":\"Hired\""'
ok "rule 3 Hired by field id"    'blocked upd "\"fldl5BJtsR4GZrWFE\":\"sel9CL2fpxdn05mmH\""'
many="[$(for i in $(seq 1 11); do printf '{"id":"%s","fields":{"Notes":"x"}},' "$R"; done | sed 's/,$//')]"
ok "rule 4 eleven records"       'blocked call update_records_for_table "$many"'
ok "rule 5 reject w/o approval"  'blocked upd "\"Status\":\"Rejected\""'
mkdir -p "$work/runs/t1"; echo "reject $R CAND-003 2026-11-29" > "$work/runs/t1/approvals.txt"
ok "rule 5 approved reject asks" 'upd "\"Status\":\"Rejected\"" | grep -q ask'
ok "typecast is blocked"         'blocked guard "{\"tool_name\":\"mcp__x__update_records_for_table\",\"tool_input\":{\"baseId\":\"$B\",\"tableId\":\"$T\",\"typecast\":true,\"records\":$(one "\"Notes\":\"x\"")}}"'
ok "delete is blocked"           'blocked guard "{\"tool_name\":\"mcp__x__delete_records_for_table\",\"tool_input\":{}}"'
ok "sending mail is blocked"     'blocked guard "{\"tool_name\":\"mcp__Gmail__create_draft\",\"tool_input\":{}}"'
ok "garbage input is blocked"    'blocked guard "{oops"'
ok "reads pass through"          'guard "{\"tool_name\":\"mcp__x__list_records_for_table\",\"tool_input\":{}}"'
printf '{"tool_name":"mcp__x__update_records_for_table","tool_input":{"records":[{"id":"%s","fields":{"Notes":"secret text"}}]}}' "$R" | CLAUDE_PROJECT_DIR="$work" bash "$work/.claude/hooks/journal.sh"
ok "write is journaled without values" 'grep -q "$R.*Notes" "$work/memory/journal.jsonl" && ! grep -q secret "$work/memory/journal.jsonl"'

echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
