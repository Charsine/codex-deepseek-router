#!/bin/sh
set -eu
umask 077
dir=$HOME/.config/deepseek-routing; target=$dir/api-key
if [ "${1:-}" = status ]; then
 [ -n "${DEEPSEEK_API_KEY:-}" ] && echo 'Process API variable: present' || echo 'Process API variable: not present'
 [ -f "$target" ] && echo 'Private local credential: present' || echo 'Private local credential: not configured'
 exit 0
fi
[ ! -L "$dir" ] && [ ! -L "$target" ] || { echo 'Credential path is a symbolic link.' >&2; exit 1; }
command -v curl >/dev/null 2>&1 || { echo 'curl unavailable; cannot verify API.' >&2; exit 1; }
check_key(){
 case "$1" in sk-*) ;; *) return 1;; esac
 case "$1" in *[!A-Za-z0-9_-]*) return 1;; esac
 [ "${#1}" -ge 11 ] && [ "${#1}" -le 515 ] || return 1
 code=$(printf 'header = "Authorization: Bearer %s"\n' "$1" | curl -q --config - --proto =https --max-redirs 0 --silent --max-time 15 --output /dev/null --write-out '%{http_code}' https://api.deepseek.com/models) || return 2
 case "$code" in 200) return 0;; 401|403) return 1;; *) return 2;; esac
}
key=; uncertain=0
stored=
[ ! -f "$target" ] || stored=$(cat "$target")
for candidate in "${DEEPSEEK_API_KEY:-}" "$stored"; do
 [ -n "$candidate" ] || continue
 if check_key "$candidate"; then key=$candidate; break; else rc=$?; [ "$rc" -ne 2 ] || uncertain=1; fi
done
if [ -z "$key" ] && [ "$uncertain" -eq 1 ]; then echo 'API temporarily unavailable; existing credentials retained.' >&2; exit 1; fi
if [ -z "$key" ]; then
 [ -t 0 ] || { echo 'Interactive terminal required for API key entry.' >&2; exit 1; }
 settings=$(stty -g)
 trap 'stty "$settings"; printf "\n"' EXIT HUP INT TERM
 printf 'DeepSeek API Key (input hidden): '
 stty -echo
 IFS= read -r key
 stty "$settings"; trap - EXIT HUP INT TERM; printf '\n'
 if ! check_key "$key"; then echo 'API key invalid or verification unavailable; existing credentials unchanged.' >&2; exit 1; fi
fi
mkdir -p "$dir"; chmod 700 "$dir"
tmp=$(mktemp "$dir/api-key.tmp.XXXXXXXX"); trap 'rm -f "$tmp"' EXIT HUP INT TERM
printf '%s\n' "$key" > "$tmp"; chmod 600 "$tmp"; mv "$tmp" "$target"
export DEEPSEEK_API_KEY="$key"
unset key candidate stored
echo 'Verified API credential configured; routing rules export DEEPSEEK_API_KEY for each DSH call.'
