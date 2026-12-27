#!/bin/sh
set -eu
purge=0
case "${1:-}" in --purge-history) purge=1;; '') :;; *) echo 'Unknown option.' >&2;exit 1;;esac
target=${CODEX_HOME:-"$HOME/.codex"}/prompt-modules/deepseek
[ -f "$target/manage.sh" ] || { echo 'No installed routing manager found.'; exit 0; }
sh "$target/manage.sh" uninstall
sh "$target/schedule-keywords.sh" --remove || echo 'Unable to remove schedule; inspect the system scheduler.' >&2
if [ "$purge" -eq 1 ];then
 [ ! -f "$target/invoke-deepseek.sh" ] || sh "$target/invoke-deepseek.sh" purge
else echo 'History retained; no automatic cleanup after successful task removal.';fi

