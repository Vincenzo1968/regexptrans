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
  '((a)\2)'
  '(?:ab)+c' '(?:a)(b)\1'
  '(?=a)b' '(?!a)b' '(?<=a)b' '(?<!a)b' 'a(?=b)'
  'a*?' 'a+?' 'a??' 'a{2,3}?' 'a{2,}?' 'a*+'
  '\012' '[\012]'
  '\Aabc\z' '\A^a$\z'
  '(a)\g{1}0'
  '()' '(?:)' '(a|)' '(|a)' '(a||b)' 'a|' '|a' '(?=)' '()+' 'foo\Kbar|baz'
  '[\x{20}-\x{7e}]' '[\x20-\x7e]' '[\u0041-\u005a]' '[\012-\015]' '[\0-\037]' '[\101-\132]' '[\x41-Z]' '[A-\x5a]'
  '(?<id>\d+)-(a)\2\k<id>' "(?'w'\w+)\k'w'" '(?P<a>x)(?P=a)' '(?<n>a)\g{n}' '(?<a>(?<b>x)\k<b>\k<a>)'
  '(?i)ciao' '(?-i)ciao' '(?im-s)a' '(?i:abc)' '(?ms:^a.*b$)' '(?i)(?<id>\d+)\k<id>'
  '\cM'
  '[\cA-\cZ]'
  '\((?:[^()]++|(?R))*\)'
  '(?(1)yes|no)|foo(*SKIP)(*F)'
  '(?<!foo)(?>\d+|bar)'
  '(?<n>a)(?&n)'
  'à' 'à+' '[àè]' '[à-è]' 'perché'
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
  
echo "============================================================"
echo 'TEST ITTORE: (a) seguito da gruppo 1 seguito da "0"'
printf '(\n"a"\n)\nseguito da gruppo 1\nseguito da "0"\n' | ittore /dev/stdin
echo "(exit $?)"

done
