# Minimal JSON flattener: prints "path<TAB>value" for every leaf value.
# String values are printed raw (escape sequences are not decoded), so callers
# that compare against an allow-list fail closed on escaped input.
# Exits 1 on malformed JSON.
{ src = src $0 "\n" }
END {
  n = length(src); i = 1; bad = 0
  value("")
  skip()
  if (bad || i <= n) exit 1
}
function skip() { while (i <= n && index(" \t\r\n", substr(src, i, 1))) i++ }
function str(    s, c) {
  i++; s = ""
  while (i <= n) {
    c = substr(src, i, 1)
    if (c == "\\") { s = s substr(src, i, 2); i += 2; continue }
    if (c == "\"") { i++; return s }
    s = s c; i++
  }
  bad = 1; return s
}
function value(path,    c, k, idx, lit) {
  if (bad) return
  skip(); c = substr(src, i, 1)
  if (c == "{") {
    i++; skip()
    if (substr(src, i, 1) == "}") { i++; return }
    while (!bad) {
      skip()
      if (substr(src, i, 1) != "\"") { bad = 1; return }
      k = str(); skip()
      if (substr(src, i, 1) != ":") { bad = 1; return }
      i++
      value(path == "" ? k : path SUBSEP k)
      skip(); c = substr(src, i, 1); i++
      if (c == "}") return
      if (c != ",") { bad = 1; return }
    }
  } else if (c == "[") {
    i++; skip()
    if (substr(src, i, 1) == "]") { i++; return }
    idx = 0
    while (!bad) {
      value(path == "" ? idx "" : path SUBSEP idx); idx++
      skip(); c = substr(src, i, 1); i++
      if (c == "]") return
      if (c != ",") { bad = 1; return }
    }
  } else if (c == "\"") {
    emit(path, str())
  } else {
    lit = ""
    while (i <= n && !index(",]} \t\r\n", substr(src, i, 1))) { lit = lit substr(src, i, 1); i++ }
    if (lit !~ /^(true|false|null|-?[0-9]+(\.[0-9]+)?([eE][-+]?[0-9]+)?)$/) { bad = 1; return }
    emit(path, lit)
  }
}
function emit(path, v) { gsub(SUBSEP, "|", path); gsub(/[\t\n]/, " ", v); print path "\t" v }
