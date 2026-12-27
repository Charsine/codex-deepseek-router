#!/bin/sh
set -eu
target=${CODEX_HOME:-"$HOME/.codex"}/prompt-modules/deepseek
[ -f "$target/manage.sh" ] || { echo 'No installed routing manager found.'; exit 0; }
sh "$target/manage.sh" uninstall
sh "$target/schedule-keywords.sh" --remove
