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
  '(a)(?(1)yes|no)|foo(*SKIP)(*F)'
  '(?|(a)|(b))\1'
  '(?x) a b # commento' '(?x: a + ) b'
  '\h\H\V\R\N' '[\h\H\V]' '\o{101}\o{12}[\o{101}-\o{132}]' '\N{U+0041}' '\p{^L}\P{^L}\p{^Latin}\P{^InCyrillic}' '(?x) [a b] \ \#' '(?x)(?-x) a b' $'(?x) a # comm\n b' '(?|(a)(b)|(c))(?2)' '(?|(?<m>a)|(?<m>b))\k<m>' '(?|(?:(a)|(b))|(c))(d)\3' '(?|(?<a>x)|(?<a>y))(?J)(?<a>z)'
  '[a-c-e]' '[a-c--e]' '[[:digit:]-a]' '(a)(?(-1)x|y)' '(?(+1)x|y)(a)'
  '(?<!foo)(?>\d+|bar)'
  '(?<n>a)(?&n)'
  '(a)(?-1)' '(?+1)(a)' 'a(?R)?b' '(a)(?1)+' '(a)?(?(1)b|c)+' '(?(R)a|b){2,3}?'
  '(?<n>a)\g<n>' "(?<n>a)\g'n'" '(a)\g<1>' "(a)\g'1'" '\g<0>' "\g'0'" '(a)\g<-1>' '\g<+1>(a)'
  '(?(2)x)(a)(b)' '(?(zz)a)(?<zz>b)' '(?(R1)a)(x)' '(?(R&zz)a)(?<zz>b)'
  '(?J)(?<m>a)(?<m>b)' '(?J:(?<m>a)(?<m>b))' '(?<m>a)(?:(?J)(?<m>b))' '(?iJ)(?<m>a)(?<m>b)\k<m>'
  '\0\Q1\E' '\01\Q2\E' 'a\Eb' '[\Qa-z\E]' 'a\Kb|c' '^a\Kbc$' '[a(?#c)b]' 'a(?#commento)b'
  '\c"' '[\c"]' '\c\' '[\c\]'
  '(a)\g1' '(a)\g-1' '(a)\g{-1}' '(a)(b)\g{-2}\g{-1}0' '(a\g{-1})' '\g{+1}(a)' '\g+2(a)(b)'
  '\2(a)(b)' '(?:\2|(a))+(b)' '\g{10}(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)' '(a)(b)(c)(d)(e)(f)(g)(h)(i)(j)\10' '\k<n>(?<n>a)' '(?P=n)(?<n>a)'
  '(*MARK:x)a' '(*:x)' '(*SKIP:x)b' '(*PRUNE:p)(*THEN:t)(*COMMIT:c)' '(*ACCEPT:a)|(*FAIL:f)' '(*MARK:a b "c" \d è)' '(*SKIP:)'
  'à' 'à+' '[àè]' '[à-è]' 'perché'
)

# Casi in cui ittore restituisce una forma diversa ma equivalente
atteso() {
  case "$1" in
    '[[:^digit:]]')                 printf '%s' '[\D]' ;;
    '[\x20-\x7e]')                  printf '%s' '[\x{20}-\x{7e}]' ;;
    '[\x41-Z]')                     printf '%s' '[\x{41}-Z]' ;;
    '[A-\x5a]')                     printf '%s' '[A-\x{5a}]' ;;
    "(?'w'\w+)\k'w'")               printf '%s' '(?<w>\w+)\k<w>' ;;
    '(?P<a>x)(?P=a)')               printf '%s' '(?<a>x)\k<a>' ;;
    '(?<n>a)\g{n}')                  printf '%s' '(?<n>a)\k<n>' ;;
    '\0\Q1\E')                       printf '%s' '\0001' ;;
    '\01\Q2\E')                      printf '%s' '\0012' ;;
    'a\Eb')                         printf '%s' 'ab' ;;
    '[\Qa-z\E]')                     printf '%s' '[a\-z]' ;;
    'a(?#commento)b')               printf '%s' 'ab' ;;
    '(a)\g1')                        printf '%s' '(a)\1' ;;
    '(a)\g-1')                       printf '%s' '(a)\g{-1}' ;;
    '\g+2(a)(b)')                     printf '%s' '\g{+2}(a)(b)' ;;
    '(?P=n)(?<n>a)')                 printf '%s' '\k<n>(?<n>a)' ;;
    '(*:x)')                         printf '%s' '(*MARK:x)' ;;
    '(*SKIP:)')                      printf '%s' '(*SKIP)' ;;
    '[a-c-e]')                       printf '%s' '[a-c\-e]' ;;
    '[a-c--e]')                      printf '%s' '[a-c\-\-e]' ;;
    '[[:digit:]-a]')                 printf '%s' '[\d\-a]' ;;
    '(?x) a b # commento')           printf '%s' '(?x)ab' ;;
    '(?x: a + ) b')                  printf '%s' '(?x:a+) b' ;;
    '(?x) [a b] \ \#')              printf '%s' '(?x)[a b] #' ;;
    '(?x)(?-x) a b')                 printf '%s' '(?x)(?-x) a b' ;;
    $'(?x) a # comm\n b')            printf '%s' '(?x)ab' ;;
    '\N{U+0041}')                    printf '%s' '\x{0041}' ;;
    '\p{^L}\P{^L}\p{^Latin}\P{^InCyrillic}') printf '%s' '\P{L}\p{L}\P{Latin}\p{InCyrillic}' ;;
    '(?<n>a)\g<n>')                  printf '%s' '(?<n>a)(?&n)' ;;
    "(?<n>a)\g'n'")                 printf '%s' '(?<n>a)(?&n)' ;;
    '(a)\g<1>')                      printf '%s' '(a)(?1)' ;;
    "(a)\g'1'")                     printf '%s' '(a)(?1)' ;;
    '\g<0>')                         printf '%s' '(?R)' ;;
    "\g'0'")                        printf '%s' '(?R)' ;;
    '(a)\g<-1>')                     printf '%s' '(a)(?-1)' ;;
    '\g<+1>(a)')                     printf '%s' '(?+1)(a)' ;;
    *)                              printf '%s' "$1" ;;
  esac
}

# controlla "uscita di ittore" "codice di uscita"
controlla() {
  printf '%s\n(exit %s)\n' "$1" "$2"
  if [ "$2" -ne 0 ] || [ "$(printf '%s' "$1" | sed '/^$/d')" != "$atteso_r" ]; then
    echo "DIVERSO! atteso: $atteso_r"
    errori=$((errori + 1))
  fi
}

errori=0

for r in "${regexes[@]}"; do
  echo "============================================================"
  echo "REGEX: $r"

  if ! retoit "$r" > "$tmpdir/full.txt" 2> "$tmpdir/err.txt"; then
    echo "retoit ERRORE:"; cat "$tmpdir/err.txt"; echo
    errori=$((errori + 1)); continue
  fi

  atteso_r=$(atteso "$r")

  echo "--- A) ittore su output completo ---"
  out=$(ittore "$tmpdir/full.txt" 2>&1)
  controlla "$out" $?

  grep -v '^#' "$tmpdir/full.txt" \
    | sed '/^[[:space:]]*$/d' \
    | sed 's|/\*[^*]*\*/||g' > "$tmpdir/clean.txt"

  echo "--- B) ittore su input pulito ---"
  cat "$tmpdir/clean.txt"
  echo ">>> output:"
  out=$(ittore "$tmpdir/clean.txt" 2>&1)
  controlla "$out" $?

  echo
done

echo "============================================================"
echo 'TEST ITTORE: (a) seguito da gruppo 1 seguito da "0"'
atteso_r='(a)\g{1}0'
out=$(printf '(\n"a"\n)\nseguito da gruppo 1\nseguito da "0"\n' | ittore /dev/stdin 2>&1)
controlla "$out" $?

echo "============================================================"
echo "RIEPILOGO ROUNDTRIP: $errori differenze o errori"
[ "$errori" -eq 0 ]
