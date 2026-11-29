#!/usr/bin/env bash
# PreToolUse guard for every MCP tool call.
# exit 2 = block. Allowed Airtable writes are always escalated to a human ("ask").
# Fails closed: anything it cannot parse or recognise is blocked.
set -uo pipefail
export LC_ALL=C.UTF-8
root="${CLAUDE_PROJECT_DIR:-$(cd "$(dirname "$0")/../.." && pwd)}"

block() { echo "guard-airtable blocked this call: $1" >&2; exit 2; }

input="$(cat)"
flat="$(printf '%s' "$input" | awk -f "$root/tools/json.awk")" || block "unreadable tool input"
get() { printf '%s\n' "$flat" | awk -F'\t' -v k="$1" '$1==k {print $2; exit}'; }
tool="$(get tool_name)"
[ -n "$tool" ] || block "no tool name"
action="${tool##*__}"

# sending messages is never allowed
case "${tool,,}" in
  *gmail*|*slack*|*send_message*|*send_email*|*sendmail*) block "sending messages is not allowed" ;;
esac

case "$action" in
  create_records_for_table|update_records_for_table) ;;
  delete_*|create_base|create_table|create_field|update_field|update_table|update_view|submit_form|revert_action|\
  create_automation|update_automation|create_interface|publish_*|update_page|create_page|create_skill|update_skill|create_record_comment)
    block "deleting and structure changes are not allowed ($action)" ;;
  *) exit 0 ;;   # reads and unrelated tools: normal permission rules apply
esac

cfg() { awk -f "$root/tools/json.awk" "$root/config.json" 2>/dev/null | awk -F'\t' -v k="$1" '$1==k {print $2; exit}'; }
base="$(cfg baseId)"; table="$(cfg cvsTableId)"
[ -n "$base" ] && [ -n "$table" ] || block "config.json is missing"
[ "$(get 'tool_input|baseId')" = "$base" ] || block "rule 1: wrong base"
[ "$(get 'tool_input|tableId')" = "$table" ] || block "rule 1: wrong table"

# only these top-level and record-level keys may appear (no upsert, no typecast)
while IFS=$'\t' read -r path _; do
  case "$path" in
    tool_input\|baseId|tool_input\|tableId|tool_input\|fieldIds\|*) ;;
    tool_input\|records\|*\|id|tool_input\|records\|*\|fields\|*) ;;
    tool_input\|*) block "rule 2: unexpected parameter ${path#tool_input|}" ;;
  esac
done <<< "$flat"

count="$(printf '%s\n' "$flat" | awk -F'\t' '{ split($1, p, "|") } p[1]=="tool_input" && p[2]=="records" && !seen[p[3]]++ { n++ } END { print n+0 }')"
[ "$count" -ge 1 ] || block "no records"
[ "$count" -le 10 ] || block "rule 4: more than 10 records"

status_ids="fldl5BJtsR4GZrWFE|Status"
stage_ids="fldXZ5s3N2vUjY9fI|Stage"
update_fields="$status_ids|$stage_ids|fldY7aUd0BqL1h17K|Notes"
create_fields="$update_fields|fldPiCQ6LRZMHq2r4|Full name|fldaZYrGeQNw9P34Z|ID number (ת.ז)|fldNZOsKhRKA3zwTr|Phone|fldSl8pP7AqamoUL7|Email|fldPUwDoVwNDDkYVl|Job|fldVl8hGVYK2jXMlI|Job type|fldgemGXJ6bzV2VtX|Applied|fldyA077Ejv8ga8Tr|Source|fldTk7fiME2xeIl2v|Experience (years)"
allowed="$update_fields"
[ "$action" = "create_records_for_table" ] && allowed="$create_fields"
in_list() { local item; local IFS='|'; for item in $2; do [ "$item" = "$1" ] && return 0; done; return 1; }

while IFS=$'\t' read -r path val; do
  IFS='|' read -r a b idx c field extra <<< "$path"
  [ "$a" = "tool_input" ] && [ "$b" = "records" ] && [ "$c" = "fields" ] || continue
  [ -z "${extra:-}" ] || block "rule 2: nested value in $field"
  in_list "$field" "$allowed" || block "rule 2: field not allowed: $field"
  if in_list "$field" "$status_ids"; then
    case "$val" in
      "In progress"|selNUbwaodDEe5GT4) ;;
      "Rejected"|sel8mP3B0zFdjoo3k)
        [ "$action" = "update_records_for_table" ] || block "rule 5: a new record cannot be Rejected"
        rec="$(get "tool_input|records|$idx|id")"
        [[ "$rec" =~ ^rec[A-Za-z0-9]{14}$ ]] || block "rule 5: missing record id"
        cat "$root"/runs/*/approvals.txt 2>/dev/null | tr -d '\r' | grep -qE "^reject $rec CAND-[0-9]{3}( |$)" \
          || block "rule 5: no approval file entry for rejecting $rec" ;;
      "Hired"|sel9CL2fpxdn05mmH) block "rule 3: Status=Hired is never set by the agent" ;;
      *) block "rule 2: unknown Status value" ;;
    esac
  fi
  if in_list "$field" "$stage_ids"; then
    case "$val" in
      "Screening"|"Phone interview"|selQbmAQ4cPHYiEhv|selUPnbe4t5SRqG7Z) ;;
      *) block "rule 2: the agent may only set Stage to Screening or Phone interview" ;;
    esac
  fi
done <<< "$flat"

printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"ask","permissionDecisionReason":"Airtable write (%s record(s)) needs human approval"}}\n' "$count"
exit 0
