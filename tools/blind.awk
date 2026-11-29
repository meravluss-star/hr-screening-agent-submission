# Removes identifying details from a CV body.
# Environment: B_NAME, B_ADDRESS, B_BIRTH
BEGIN {
  name = ENVIRON["B_NAME"]; address = ENVIRON["B_ADDRESS"]; birth = ENVIRON["B_BIRTH"]
  nparts = split(name, parts, /[ \t]+/)
}
# drop whole lines that carry personal details
tolower($0) ~ /^[ \t*-]*(date of birth|birth date|address|id number|national id|gender|marital status|nationality|religion)[ \t]*:/ { next }
/^[ \t*-]*(תאריך לידה|כתובת|ת\.ז|תעודת זהות|מין|מצב משפחתי|לאום|דת)[ \t]*:/ { next }
{
  line = $0
  gsub(/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]+/, "[EMAIL]", line)
  line = numbers(line)
  line = literal(line, name, "[CANDIDATE]", 0)
  for (p = 1; p <= nparts; p++)
    if (length(parts[p]) >= 2) line = literal(line, parts[p], "[CANDIDATE]", 1)
  line = literal(line, address, "[ADDRESS]", 0)
  line = literal(line, birth, "[DATE]", 0)
  print line
}
# phone and ID numbers: any run of digits/separators holding 9 digits or more
function numbers(s,    out, m, digits) {
  out = ""
  while (match(s, /\+?[0-9][0-9 ().-]*[0-9]/)) {
    m = substr(s, RSTART, RLENGTH); digits = m; gsub(/[^0-9]/, "", digits)
    out = out substr(s, 1, RSTART - 1) (length(digits) >= 9 ? "[NUMBER]" : m)
    s = substr(s, RSTART + RLENGTH)
  }
  return out s
}
# case-insensitive literal replacement; whole=1 only replaces whole words
function literal(s, find, repl, whole,    out, at, before, after) {
  if (find == "") return s
  out = ""
  while ((at = index(tolower(s), tolower(find))) > 0) {
    before = (at > 1) ? substr(s, at - 1, 1) : ""
    after = substr(s, at + length(find), 1)
    if (whole && (before ~ /[A-Za-z0-9]/ || after ~ /[A-Za-z0-9]/))
      out = out substr(s, 1, at + length(find) - 1)
    else
      out = out substr(s, 1, at - 1) repl
    s = substr(s, at + length(find))
  }
  return out s
}
