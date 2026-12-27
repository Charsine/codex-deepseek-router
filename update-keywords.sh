#!/bin/sh
set -eu
umask 077
here=$(CDPATH= cd "$(dirname "$0")" && pwd)
default=${CODEX_HOME:-"$HOME/.codex"}/prompt-modules/deepseek/Keywords
[ ! -f "$here/manage.sh" ] || default=$here/Keywords
dir=${KEYWORD_DIR:-$default}
source='https://raw.githubusercontent.com/jasonqng/chinese-keywords/master/csv/no-dummy-vars-for-categories-and-themes_only-sensitive-words.csv'
mkdir -p "$dir"
tmp=$(mktemp "$dir/.download.XXXXXXXX"); stage=$(mktemp "$dir/.review.XXXXXXXX")
trap 'rm -f "$tmp" "$stage"' EXIT HUP INT TERM
if [ "${1:-}" = --input ] && [ "$#" -eq 2 ]; then cp "$2" "$tmp"; else curl --fail --silent --show-error --location --connect-timeout 20 --max-time 90 --max-filesize 20971520 "$source" -o "$tmp"; fi
[ "$(wc -c < "$tmp" | tr -d '[:space:]')" -le 20971520 ] || exit 1
iconv -f UTF-8 -t UTF-8 "$tmp" >/dev/null
# Parse the first RFC4180 CSV field, supporting doubled quotes; reject malformed records.
awk '
 NR==1 {if(index($0,"keyword,_sensitivewords,")==0)exit 2;next}
 {s=$0;sub(/\r$/, "",s);out="";i=1;n=length(s);
 if(substr(s,1,1)=="\""){i=2;closed=0;while(i<=n){c=substr(s,i,1);if(c=="\""){if(substr(s,i+1,1)=="\""){out=out "\"";i+=2;continue}closed=1;i++;break}out=out c;i++};if(!closed||substr(s,i,1)!=",")next}
 else{i=index(s,",");if(!i)next;out=substr(s,1,i-1)};
 rest=substr(s,i+1);if(rest!~/^1,/)next;gsub(/^[[:space:]\"]+|[[:space:]\"]+$/, "",out);
 if(length(out)<3||length(out)>600||out~/^[0-9]+$/||out~/^#/||out~/[[:cntrl:]]/)next;print out}
 ' "$tmp" > "$stage"
LC_ALL=C sort -u -o "$stage" "$stage"
count=$(wc -l < "$stage" | tr -d '[:space:]')
[ "$count" -ge 100 ] && [ "$count" -le 50000 ] || { echo 'Invalid upstream list; previous valid list retained.' >&2; exit 1; }
mv "$stage" "$dir/upstream-review.txt"
echo "Keyword update succeeded: $count review candidates."
