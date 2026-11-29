#!/usr/bin/env bash
# PostToolUse: records every Airtable write in memory/journal.jsonl (ids and field names only).
set -uo pipefail
export LC_ALL=C.UTF-8
root="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}"
flat="$(awk -f "$root/tools/json.awk")" || flat=""
get() { printf '%s\n' "$flat" | awk -F'\t' -v k="$1" '$1==k {print $2; exit}'; }
tool="$(get tool_name)"
case "${tool##*__}" in create_records_for_table|update_records_for_table) ;; *) exit 0 ;; esac
list() { printf '%s\n' "$flat" | awk -F'\t' "$1" | sort -u | awk 'BEGIN{ORS=""} {print (NR>1?",":"") "\"" $0 "\""}'; }
# ids come from the request (updates) or from the response (new records)
ids="$(list '$2 ~ /^rec[A-Za-z0-9]+$/ && $1 ~ /[|]id$/ {print $2}')"
fields="$(list '{ n=split($1,p,"|") } p[1]=="tool_input" && p[4]=="fields" {print p[5]}')"
mkdir -p "$root/memory"
printf '{"ts":"%s","actor":"hook","event":"airtable_write","action":"%s","records":[%s],"fields":[%s]}\n' \
  "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${tool##*__}" "$ids" "$fields" >> "$root/memory/journal.jsonl"
exit 0
