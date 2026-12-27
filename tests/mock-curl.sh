#!/bin/sh
set -eu
out= data=
while [ "$#" -gt 0 ];do
 case "$1" in --output) out=$2;shift;; --data-binary) data=${2#@};shift;; https://api.deepseek.com/chat/completions) :;; esac
 shift
done
cat >/dev/null
[ -n "$out" ]&&[ -f "$data" ]||exit 2
n=$(awk '{s=$0;while(match(s,/"role":"/)){n++;s=substr(s,RSTART+RLENGTH)}}END{print n+0}' "$data")
printf '{"choices":[{"finish_reason":"stop","message":{"content":"Mock API / messages %s","reasoning_content":"not displayed"}}],"usage":{"prompt_tokens":12,"completion_tokens":8,"total_tokens":20}}' "$n" > "$out"
printf 200

