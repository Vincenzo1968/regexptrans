#!/bin/bash
set -u

RETOIT="${RETOIT:-$(command -v retoit || echo ./re_to_it/retoit)}"
ITTORE="${ITTORE:-$(command -v ittore || echo ./it_to_re/ittore)}"

if ! command -v valgrind >/dev/null 2>&1; then
  echo "Errore: valgrind non trovato nel PATH." >&2
  exit 1
fi
if [ ! -x "$RETOIT" ] || [ ! -x "$ITTORE" ]; then
  echo "Errore: binari non trovati ($RETOIT / $ITTORE)." >&2
  exit 1
fi

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

VG_OPTS=(
  --leak-check=full
  --show-leak-kinds=all
  --errors-for-leak-kinds=all
  --track-origins=yes
  --error-exitcode=42
)

pass=0
fail=0

run_vg() {
  local label="$1"
  local expect_ok="$2"
  shift 2

  local log="$tmpdir/vg.log"
  local out="$tmpdir/out.txt"
  local err="$tmpdir/err.txt"

  valgrind "${VG_OPTS[@]}" --log-file="$log" "$@" >"$out" 2>"$err"
  local rc=$?

  if [ "$rc" -eq 42 ]; then
    echo "[FAIL][VALGRIND] $label"
    cat "$log"
    fail=$((fail + 1))
    return 1
  fi
  if [ "$rc" -ge 129 ] && [ "$rc" -le 192 ]; then
    echo "[FAIL][CRASH rc=$rc] $label"
    cat "$err"; cat "$log"
    fail=$((fail + 1))
    return 1
  fi
  if [ "$expect_ok" -eq 1 ] && [ "$rc" -ne 0 ]; then
    echo "[FAIL][RC=$rc != 0] $label"
    cat "$err"
    fail=$((fail + 1))
    return 1
  fi
  if [ "$expect_ok" -eq 0 ] && [ "$rc" -eq 0 ]; then
    echo "[FAIL][ATTESO ERRORE, RC=0] $label"
    fail=$((fail + 1))
    return 1
  fi

  echo "[OK] $label"
  pass=$((pass + 1))
  return 0
}

if [ "$#" -gt 0 ]; then
  step_valid=("$@")
  step_invalid=()
else
  step_valid=(
    '(?|(a)|(b))\1' '(?|(a)(b)|(c))(?2)' '(?|(?<m>a)|(?<m>b))\k<m>'
    '(?|(?:(a)|(b))|(c))(d)\3' '(?|(?<a>x)|(?<a>y))(?J)(?<a>z)'
  )
  step_invalid=(
    '(?|(?<a>x)|(?<b>y))' '(?J)(?|(?<a>x)|(?<b>y))'
    '(?|(a)|(b))\2' '(?|(?<a>x)|(?<a>y)(?<a>z))' '(?|(?<m>a)|(b))(?<m>c)'
  )
fi

for r in "${step_valid[@]}"; do
  if run_vg "retoit: $r" 1 "$RETOIT" "$r"; then
    cp "$tmpdir/out.txt" "$tmpdir/full.txt"
    run_vg "ittore: $r" 1 "$ITTORE" "$tmpdir/full.txt" || true
  fi
done

for r in "${step_invalid[@]}"; do
  run_vg "retoit invalida: $r" 0 "$RETOIT" "$r" || true
done

echo "============================================================"
echo "RIEPILOGO VALGRIND STEP: $pass passati, $fail falliti"
[ "$fail" -eq 0 ]
