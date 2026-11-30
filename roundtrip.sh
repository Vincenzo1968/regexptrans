#!/bin/bash
tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

regexes=(
  'a' 'ab' 'abc'
  '[a-z]' '[0-9]' '[^a-z]' '[abc]'
  'a*' 'a+' 'a?'
  'a{3}' 'a{2,5}' 'a{2,}'
  '.' '\d' '\w' '\s' '\.'
  '(ab)+' 'a|b' '(a|b)c' 'a(b|c)d'
  '^abc$' '^a.*b$'
  '^a|b$' 'a|^b' 'a$|b' '(^a)'
  'a{2}?b' 'a{2,3}+b' 'a{2,}?b'
  '[.]' '[[:^digit:]]'
  '(a|b)\1' '(a)(b)\2'
  'a{0,}' 'a{0,}?b'
  'a\\b' 'a\\' 'a"b' '[a\]]' '[a\-c]' '[\^a]' '[\\a]'
  '\p{L}' '\P{Nd}' '[\p{Lm}\p{Z}]' '\p{Zs}\p{Me}'
  '\p{Hebrew}\p{Hiragana}' '\p{Inherited}' '\p{InGujarati}' '[\p{InCyrillic}]'
  '\ba\B' '\<a\>' 'a*+b'
)

for r in "${regexes[@]}"; do
  echo "============================================================"
  echo "REGEX: $r"

  if ! retoit "$r" > "$tmpdir/full.txt" 2> "$tmpdir/err.txt"; then
    echo "retoit ERRORE:"; cat "$tmpdir/err.txt"; echo; continue
  fi

  echo "--- A) ittore su output completo ---"
  ittore "$tmpdir/full.txt" 2>&1
  echo "(exit $?)"

  grep -v '^#' "$tmpdir/full.txt" \
    | sed '/^[[:space:]]*$/d' \
    | sed 's|/\*[^*]*\*/||g' > "$tmpdir/clean.txt"

  echo "--- B) ittore su input pulito ---"
  cat "$tmpdir/clean.txt"
  echo ">>> output:"
  ittore "$tmpdir/clean.txt" 2>&1
  echo "(exit $?)"

  echo
done
