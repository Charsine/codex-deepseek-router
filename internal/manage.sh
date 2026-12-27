#!/bin/sh
set -eu
umask 077
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
[ "$(basename "$here")" != internal ] || here=$(dirname "$here")
source_path(){ if [ -f "$here/$1" ]; then printf "%s\n" "$here/$1"; else printf "%s\n" "$here/internal/$1"; fi; }
action=${1:-}; [ "$#" -gt 0 ] && shift
case "$action" in install|build|uninstall) ;; *) echo 'Usage: sh manage.sh install|build|uninstall [--home PATH] [--upgrade]' >&2; exit 1;; esac
home=${CODEX_HOME:-"$HOME/.codex"}; upgrade=0; input_csv=
while [ "$#" -gt 0 ]; do case "$1" in --home) shift; [ "$#" -gt 0 ] || exit 1; home=$1;; --upgrade) [ "$action" = install ] || exit 1; upgrade=1;; --input-csv) shift; [ "$#" -gt 0 ] || exit 1; input_csv=$1;; *) exit 1;; esac; shift; done
target=$home/prompt-modules/deepseek; agents=$home/AGENTS.md; override=$home/AGENTS.override.md
begin='<!-- BEGIN DEEPSEEK ROUTING -->'; end='<!-- END DEEPSEEK ROUTING -->'
if [ "$action" != uninstall ] && [ -f "$override" ] && grep -q '[^[:space:]]' "$override"; then echo 'Nonempty AGENTS.override.md takes precedence.' >&2; exit 1; fi
tmp=$(mktemp -d "${TMPDIR:-/tmp}/deepseek-rules.XXXXXXXX")
trap 'rm -f "$tmp/base" "$tmp/next"; rmdir "$tmp" 2>/dev/null || :' EXIT HUP INT TERM
if [ -f "$agents" ]; then
 awk -v b="$begin" -v e="$end" '
 BEGIN{inside=0; starts=0; ends=0; blanks=0}
 {line=$0; sub(/\r$/, "", line); if(line==b){starts++;if(inside||starts>1)exit 2;inside=1;next};if(line==e){ends++;if(!inside||ends>1)exit 2;inside=0;next};if(!inside){if(line==""){blanks++;next};while(blanks>0){print "";blanks--};print line}}
 END{if(inside||starts!=ends||starts>1)exit 2}' "$agents" > "$tmp/base" || { echo 'Malformed managed markers; repair manually.' >&2; exit 1; }
else : > "$tmp/base"; fi
files='Modules/00-routing.md Modules/10-privacy.md Modules/20-execution.md Modules/30-session-management.md Invoke-DeepSeek.ps1 invoke-deepseek.sh router-json.awk json-quote.awk Maintenance.ps1 maintenance.sh Manage-DeepSeekRules.ps1 Test-DeepSeekInput.ps1 Setup-Api.ps1 manage.sh scan.sh setup-api.sh Update-Keywords.ps1 update-keywords.sh Schedule-Keywords.ps1 schedule-keywords.sh Install.ps1 install.sh Uninstall.ps1 uninstall.sh'
if [ "$action" = install ]; then
 for rel in $files; do [ -f "$(source_path "$rel")" ] || { echo "Missing: $rel" >&2; exit 1; }; if [ -f "$target/$rel" ] && ! cmp -s "$(source_path "$rel")" "$target/$rel" && [ "$upgrade" -eq 0 ]; then echo "Existing file differs: $rel; use --upgrade." >&2; exit 1; fi; done
 backup=$target/backups/$(date -u +%Y%m%dT%H%M%SZ)-$$
 for rel in $files; do
  src=$(source_path "$rel"); dest=$target/$rel
  if [ -f "$dest" ]; then
   cmp -s "$src" "$dest" && continue
   case "$rel" in Keywords/*) continue;; esac
   mkdir -p "$(dirname "$backup/$rel")"; cp "$dest" "$backup/$rel"
  fi
  mkdir -p "$(dirname "$dest")"; cp "$src" "$dest"
 done
fi
if [ "$action" = install ]; then
 rc=0
 if [ -n "$input_csv" ];then KEYWORD_DIR="$target/Keywords" sh "$target/update-keywords.sh" --input "$input_csv" || rc=$?;else KEYWORD_DIR="$target/Keywords" sh "$target/update-keywords.sh" || rc=$?;fi
 if [ "$rc" -ne 0 ];then
  [ -s "$target/Keywords/upstream-review.txt" ] || { echo 'Initial keyword download failed; routing not activated.' >&2; exit 1; }
  echo 'Previous keyword cache retained.' >&2
 fi
fi
cp "$tmp/base" "$tmp/next"
if [ "$action" = uninstall ]; then
 if [ ! -f "$agents" ] || ! grep -Fxq "$begin" "$agents"; then echo 'No managed block found.'; exit 0; fi
else
 for rel in Modules/00-routing.md Modules/10-privacy.md Modules/20-execution.md Modules/30-session-management.md invoke-deepseek.sh scan.sh Keywords/upstream-review.txt; do [ -f "$target/$rel" ] || { echo "Missing installed file: $rel" >&2; exit 1; }; done
 [ ! -s "$tmp/next" ] || printf '\n' >> "$tmp/next"
 printf '%s\n\n' "$begin" >> "$tmp/next"
 for f in "$target"/Modules/*.md; do [ -f "$f" ] || exit 1; cat "$f" >> "$tmp/next"; printf '\n\n' >> "$tmp/next"; done
 printf '%s\n' "$end" >> "$tmp/next"
 [ "$(wc -c < "$tmp/next" | tr -d '[:space:]')" -le 24576 ] || { echo 'AGENTS.md exceeds 24 KiB.' >&2; exit 1; }
fi
if [ -f "$agents" ] && cmp -s "$agents" "$tmp/next"; then echo 'No changes needed.'; exit 0; fi
mkdir -p "$home"
if [ -f "$agents" ]; then backup=$agents.bak-$(date -u +%Y%m%dT%H%M%SZ)-$$; cp "$agents" "$backup"; echo "Backup: $backup"; fi
stage=$(mktemp "$home/AGENTS.md.tmp.XXXXXXXX"); cp "$tmp/next" "$stage"; mv "$stage" "$agents"
echo "Completed $action: $agents"
