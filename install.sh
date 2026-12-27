#!/bin/sh
set -eu
here=$(CDPATH= cd "$(dirname "$0")" && pwd)
umask 077
manager=
for p in "$here/internal/manage.sh" "$here/manage.sh"; do
 if [ -f "$p" ]; then manager=$p; break; fi
done
if [ -z "$manager" ]; then
 tmp=$(mktemp -d "${TMPDIR:-/tmp}/codex-ds.XXXXXXXX")
 curl -fsSL 'https://github.com/Charsine/codex-deepseek-router/archive/refs/heads/main.tar.gz' -o "$tmp/source.tar.gz"
 mkdir "$tmp/source"
 tar -xzf "$tmp/source.tar.gz" -C "$tmp/source"
 repo=
 for candidate in "$tmp"/source/*; do
  [ -d "$candidate" ] || continue
  [ -z "$repo" ] || { echo 'Unexpected archive structure.' >&2; exit 1; }
  repo=$candidate
 done
 [ -n "$repo" ] || exit 1
 sh "$repo/install.sh" "$@"
 exit $?
fi
skip_api=0; no_schedule=0
for arg in "$@"; do
 case "$arg" in --skip-api) skip_api=1;; --no-schedule) no_schedule=1;; --upgrade) :;; *) echo "Unknown option: $arg" >&2; exit 1;; esac
done
command -v dsh >/dev/null 2>&1 || echo 'DSH not found; install DeepSeek Harness and enable CLI manually. GPT will handle tasks meanwhile.' >&2
sh "$manager" install --upgrade
target=${CODEX_HOME:-"$HOME/.codex"}/prompt-modules/deepseek
if [ "$no_schedule" -eq 0 ]; then sh "$target/schedule-keywords.sh" || echo 'Weekly scheduling unavailable; run the scheduling script manually.' >&2; fi
if [ "$skip_api" -eq 0 ]; then
 sh "$target/setup-api.sh" || echo 'API setup incomplete; GPT will take over.' >&2
fi
echo 'Installation complete. Restart Codex and open a new conversation.'
