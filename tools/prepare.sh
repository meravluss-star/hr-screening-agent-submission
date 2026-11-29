#!/usr/bin/env bash
# Deterministic pre-processing: validate, de-duplicate, skip already screened, blind.
# Usage: bash tools/prepare.sh [--job J-102] [--run run-id]
# Writes runs/<run-id>/manifest.json, blinded/CAND-xxx.md and keys.tsv (never committed).
set -euo pipefail
export LC_ALL=C.UTF-8
cd "$(dirname "$0")/.."

MAX_FILES=10
MAX_CHARS=20000
job_filter=""
run_id="run-$(date +%Y%m%d-%H%M%S)"
while [ $# -gt 0 ]; do
  case "$1" in
    --job) job_filter="$2"; shift 2 ;;
    --run) run_id="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 64 ;;
  esac
done
[[ "$job_filter" =~ ^(J-[0-9]{3})?$ ]] || { echo "bad job id" >&2; exit 64; }
[[ "$run_id" =~ ^[A-Za-z0-9_-]+$ ]] || { echo "bad run id" >&2; exit 64; }
if [ -n "$job_filter" ]; then
  [ -f "data/jobs/$job_filter.md" ] || { echo "job $job_filter does not exist" >&2; exit 2; }
fi

out="runs/$run_id"
mkdir -p "$out/blinded"
: > "$out/keys.tsv"

# front-matter value
field() { awk -v k="$2" '{ sub(/\r$/, "") } NR==1 && $0=="---" {f=1; next} f && $0=="---" {exit}
  f && index($0, k ":")==1 { v=substr($0, length(k)+2); gsub(/^[ \t"]+|[ \t"]+$/, "", v); print v; exit }' "$1"; }
body() { awk '{ sub(/\r$/, "") } NR==1 && $0=="---" {f=1; next} f && $0=="---" {f=0; next} !f' "$1"; }
norm_id() { local d="${1//[^0-9]/}"; if [ -n "$d" ] && [ ${#d} -le 9 ]; then printf '%09d' "$((10#$d))"; else printf '%s' "$d"; fi; }
norm_phone() { local d="${1//[^0-9]/}"; [[ "$d" == 972* ]] && d="0${d#972}"; printf '%s' "$d"; }

# existing memory: "file|id|source" and "hash|job|version"
known=""; screened=""
for m in memory/candidates/*.json; do
  [ -e "$m" ] || continue
  flat="$(awk -f tools/json.awk "$m")" || { echo "warning: unreadable memory file $m" >&2; continue; }
  get() { printf '%s\n' "$flat" | awk -F'\t' -v k="$1" '$1==k {print $2; exit}'; }
  cid="$(get candidate_id)"; hash="$(get file_hash)"
  known+="$(get source_file)|$cid"$'\n'
  i=0
  while j="$(get "screenings|$i|job_id")"; [ -n "$j" ]; do
    screened+="$hash|$j|$(get "screenings|$i|rubric_version")"$'\n'
    i=$((i+1))
  done
done
next_num=$(printf '%s' "$known" | awk -F'|' '{ n=$2; sub(/CAND-/, "", n); if (n+0>max) max=n+0 } END { print max+1 }')

# oldest first: time the file was first committed, then name; uncommitted files last
files="$(for f in data/cvs/inbox/*.md data/cvs/inbox/*.txt; do
  [ -e "$f" ] || continue
  t="$(git log --diff-filter=A --format=%ct -1 -- "$f" 2>/dev/null || true)"
  printf '%s\t%s\n' "${t:-9999999999}" "$f"
done | sort -t$'\t' -k1,1n -k2,2 | cut -f2)"

declare -A seen_id seen_phone
entries=(); new_count=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  base="$(basename "$f")"
  status="new"; reason=""; dup=""; version=0
  name="$(field "$f" name)"; job="$(field "$f" job_id)"
  idk="$(norm_id "$(field "$f" id_number)")"; phk="$(norm_phone "$(field "$f" phone)")"
  hash="sha256:$(tr -d '\r' < "$f" | sha256sum | cut -d' ' -f1)"

  cid="$(printf '%s' "$known" | awk -F'|' -v s="$base" '$1==s {print $2; exit}')"
  if [ -z "$cid" ]; then cid="$(printf 'CAND-%03d' "$next_num")"; next_num=$((next_num+1)); fi

  # duplicates are detected across all files, also those outside the job filter
  if [ -n "$idk" ] && [ -n "${seen_id[$idk]:-}" ]; then dup="${seen_id[$idk]}"; reason="same ID number"
  elif [ -n "$phk" ] && [ -n "${seen_phone[$phk]:-}" ]; then dup="${seen_phone[$phk]}"; reason="same phone"; fi
  if [ -z "$dup" ]; then
    [ -n "$idk" ] && seen_id[$idk]="$cid"
    [ -n "$phk" ] && seen_phone[$phk]="$cid"
  fi

  [ -n "$job_filter" ] && [ "$job" != "$job_filter" ] && continue

  if [ "$(wc -m < "$f")" -gt "$MAX_CHARS" ]; then status="too_large"; reason="over $MAX_CHARS characters"
  elif [ -z "$name" ] || [ -z "$job" ] || { [ -z "$idk" ] && [ -z "$phk" ]; }; then
    status="needs_info"; reason="missing name, job, or both ID and phone"
  elif ! [[ "$job" =~ ^J-[0-9]{3}$ ]] || [ ! -f "data/jobs/$job.md" ]; then status="needs_info"; reason="unknown job"
  elif [ "$(field "data/jobs/$job.md" open)" != "true" ]; then status="job_closed"; reason="job is closed"
  else
    version="$(field "data/jobs/$job.md" rubric_version)"
    if [ -n "$dup" ]; then status="duplicate"
    elif printf '%s' "$screened" | grep -qxF "$hash|$job|$version"; then status="already_screened"; reason="same file, job and rubric version"
    elif [ "$new_count" -ge "$MAX_FILES" ]; then status="over_limit"; reason="more than $MAX_FILES new files; next run"
    else
      new_count=$((new_count+1))
      { printf -- '---\ncandidate_id: %s\njob_id: %s\n---\n' "$cid" "$job"
        body "$f" | B_NAME="$name" B_ADDRESS="$(field "$f" address)" B_BIRTH="$(field "$f" birth_date)" awk -f tools/blind.awk
      } > "$out/blinded/$cid.md"
    fi
  fi

  printf '%s\t%s\t%s\n' "$cid" "$idk" "$phk" >> "$out/keys.tsv"
  safe_job="${job//[^A-Za-z0-9-]/}"
  blinded=""; [ "$status" = "new" ] && blinded="$out/blinded/$cid.md"
  entries+=("$(printf '    {"candidate_id": "%s", "source_file": "%s", "file_hash": "%s", "job_id": "%s", "rubric_version": %d, "status": "%s", "reason": "%s", "duplicate_of": "%s", "blinded_file": "%s"}' \
    "$cid" "${base//[\"\\]/_}" "$hash" "$safe_job" "${version:-0}" "$status" "$reason" "$dup" "$blinded")")
done <<< "$files"

{
  printf '{\n  "run_id": "%s",\n  "job_filter": "%s",\n  "new_count": %d,\n  "files": [\n' "$run_id" "$job_filter" "$new_count"
  for k in "${!entries[@]}"; do
    [ "$k" -gt 0 ] && printf ',\n'
    printf '%s' "${entries[$k]}"
  done
  printf '\n  ]\n}\n'
} > "$out/manifest.json"
cat "$out/manifest.json"
