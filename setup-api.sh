#!/bin/sh
set -eu
umask 077
dir=$HOME/.config/deepseek-routing; target=$dir/api-key
if [ "${1:-}" = status ]; then
 [ -n "${DEEPSEEK_API_KEY:-}" ] && echo 'Process API variable: present' || echo 'Process API variable: not present'
 [ -f "$target" ] && echo 'Private local credential: present' || echo 'Private local credential: not configured'
 exit 0
fi
[ -t 0 ] || { echo 'Use an interactive terminal; do not send a key as an argument.' >&2; exit 1; }
settings=$(stty -g)
trap 'stty "$settings"; printf "\n"' EXIT HUP INT TERM
printf 'DeepSeek API Key (input hidden): '
stty -echo
IFS= read -r key
stty "$settings"; trap - EXIT HUP INT TERM; printf '\n'
case "$key" in sk-*) ;; *) echo 'Invalid API key format.' >&2; exit 1;; esac
case "$key" in *[!A-Za-z0-9_-]*) echo 'Invalid API key format.' >&2; exit 1;; esac
[ "${#key}" -ge 11 ] && [ "${#key}" -le 515 ] || { echo 'Invalid API key length.' >&2; exit 1; }
[ ! -L "$dir" ] && [ ! -L "$target" ] || { echo 'Credential path is a symbolic link.' >&2; exit 1; }
mkdir -p "$dir"; chmod 700 "$dir"
tmp=$(mktemp "$dir/api-key.tmp.XXXXXXXX"); trap 'rm -f "$tmp"' EXIT HUP INT TERM
printf '%s\n' "$key" > "$tmp"; chmod 600 "$tmp"; mv "$tmp" "$target"; unset key; trap - EXIT HUP INT TERM
echo 'Private API credential configured. Routing rules load DEEPSEEK_API_KEY for each call; no shell profiles changed.'
