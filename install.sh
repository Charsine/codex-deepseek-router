#!/bin/sh
set -eu
here=$(CDPATH= cd "$(dirname "$0")" && pwd)
for arg in "$@"; do [ "$arg" != --home ] || { echo "Set CODEX_HOME instead of --home." >&2; exit 1; }; done
sh "$here/manage.sh" install "$@"
sh "$here/schedule-keywords.sh" || echo 'Weekly scheduling unavailable; run the updater manually.' >&2
echo 'Restart Codex; run setup-api.sh if API configuration is needed.'
