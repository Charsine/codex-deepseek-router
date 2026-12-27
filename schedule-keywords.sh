#!/bin/sh
set -eu
umask 077
home=${CODEX_HOME:-"$HOME/.codex"}
updater=$home/prompt-modules/deepseek/update-keywords.sh
remove=0
case "${1:-}" in --remove) remove=1;; '') ;; *) exit 1;; esac
[ "$remove" -eq 1 ] || [ -f "$updater" ]
case "$(uname -s)" in
Darwin)
 label=com.charsine.codex-deepseek-router.keywords
 plist=$HOME/Library/LaunchAgents/$label.plist
 domain=gui/$(id -u)
 if [ -f "$plist" ]; then
  grep -Fq '<!-- Codex DeepSeek Router managed -->' "$plist" || exit 1
  launchctl bootout "$domain" "$plist" 2>/dev/null || :
 fi
 if [ "$remove" -eq 1 ]; then [ ! -f "$plist" ] || rm -f "$plist"; exit 0; fi
 mkdir -p "$(dirname "$plist")"
 escaped=$(printf '%s' "$updater" | sed 's/\&/\&amp;/g;s/</\&lt;/g;s/>/\&gt;/g')
 cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<!-- Codex DeepSeek Router managed -->
<plist version="1.0"><dict>
<key>Label</key><string>$label</string>
<key>ProgramArguments</key><array><string>/bin/sh</string><string>$escaped</string></array>
<key>StartCalendarInterval</key><dict><key>Weekday</key><integer>0</integer><key>Hour</key><integer>3</integer><key>Minute</key><integer>0</integer></dict>
</dict></plist>
EOF
 plutil -lint "$plist" >/dev/null
 launchctl bootstrap "$domain" "$plist"
 ;;
Linux)
 command -v crontab >/dev/null 2>&1 || { echo 'crontab unavailable.' >&2; exit 1; }
 # Cron treats percent specially; reject unusual paths rather than inject shell syntax.
 case "$updater" in *"'"*|*'%'*|*'
'*) echo 'Unsupported path for cron.' >&2; exit 1;; esac
 tmp=$(mktemp -d)
 trap 'rm -f "$tmp/old" "$tmp/new" "$tmp/err"; rmdir "$tmp"' EXIT HUP INT TERM
 if ! LC_ALL=C crontab -l >"$tmp/old" 2>"$tmp/err"; then
  grep -qi 'no crontab' "$tmp/err" || { cat "$tmp/err" >&2; exit 1; }
 fi
 awk '!/ # codex-deepseek-router-keywords$/' "$tmp/old" >"$tmp/new"
 if [ "$remove" -eq 0 ]; then
  printf "0 3 * * 0 PATH=/usr/local/bin:/usr/bin:/bin /bin/sh '%s' # codex-deepseek-router-keywords\n" "$updater" >>"$tmp/new"
 fi
 crontab "$tmp/new"
 ;;
*) echo 'Unsupported scheduling environment.' >&2; exit 1;;
esac
echo 'Weekly keyword schedule updated (Sunday 03:00 local time).'
