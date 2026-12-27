#!/bin/sh
# Native fallback: UTF-8 only, literal matches; no Unicode normalization.
set -u
umask 077
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
error(){ echo 'ERROR (native local scanner unavailable or input invalid; do not delegate)';exit 30; }
[ "$#" -gt 0 ] || error
[ "$1" != -- ] || shift
[ "$#" -gt 0 ] || error
for cmd in iconv grep awk tr wc mktemp; do command -v "$cmd" >/dev/null 2>&1 || error; done
tmp=$(mktemp -d "${TMPDIR:-/tmp}/deepseek-scan.XXXXXXXX") || error
trap 'rm -f "$tmp/block" "$tmp/review" "$tmp/text"; rmdir "$tmp" 2>/dev/null || :' EXIT HUP INT TERM
[ -f "$here/Keywords/upstream-review.txt" ] || error
[ "$(wc -l < "$here/Keywords/upstream-review.txt" | tr -d '[:space:]')" -ge 100 ] || error
: > "$tmp/block"; : > "$tmp/review"
for kind in block review; do
 for f in "$here/Keywords/$kind-terms.txt" "$here/Keywords/local-$kind-terms.txt"; do
  if [ -f "$f" ]; then awk 'sub(/\r$/, ""){ } /^[[:space:]]*#/ {next} /^[[:space:]]*$/ {next} {print}' "$f" >> "$tmp/$kind" || error; fi
 done
done
cat "$here/Keywords/upstream-review.txt" >> "$tmp/review" || error
blocked=0;review=0;total=0
for f do
 [ -f "$f" ] || error
 size=$(wc -c < "$f" | tr -d '[:space:]') || error
 [ "$size" -le 8388608 ] || error; total=$((total+size)); [ "$total" -le 67108864 ] || error
 iconv -f UTF-8 -t UTF-8 < "$f" > "$tmp/text" 2>/dev/null || error
 clean=$(LC_ALL=C tr -d '\000-\010\013\014\016-\037' < "$tmp/text" | wc -c | tr -d '[:space:]') || error
 length=$(wc -c < "$tmp/text" | tr -d '[:space:]') || error
 [ "$clean" -eq "$length" ] || error
 if [ -s "$tmp/block" ]; then grep -Fiq -f "$tmp/block" "$tmp/text"; rc=$?; case "$rc" in 0) blocked=1;; 1) :;; *) error;; esac; fi
 grep -Fiq -f "$tmp/review" "$tmp/text"; rc=$?; case "$rc" in 0) review=1;; 1) :;; *) error;; esac
done
[ "$blocked" -eq 0 ] || { echo 'BLOCK (native lexical match)'; exit 20; }
[ "$review" -eq 0 ] || { echo 'REVIEW (native contextual match)'; exit 10; }
echo 'CLEAR (native lexical check only; semantic review required)';exit 0
