#!/bin/sh
set -eu
umask 077
root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
state=$root/State
action=${1:-run};[ "$#" -eq 0 ] || shift
workspace= taskkey= taskid= prompt= mode=text semantic=0 review=0 consent=0 authorized=0 started=0
lock= record= data= scratch= ephemeral=0 inputs=
while [ "$#" -gt 0 ];do
 case "$1" in
 --workspace) workspace=$2;shift;; --task-key) taskkey=$2;shift;; --task-id) taskid=$2;shift;; --prompt-file) prompt=$2;shift;; --mode) mode=$2;shift;;
 --input-file) case "$2" in *'
'*) exit 2;; esac;inputs="$inputs
$2";shift;;
 --semantic-checked) semantic=1;; --review-approved) review=1;; --allow-log-upload-once) consent=1;; --workspace-authorized) authorized=1;; *) echo '{"status":"BAD_ARGUMENT"}';exit 2;;
 esac;shift
done
valid_id(){ printf '%s\n' "$1"|LC_ALL=C grep -Eq '^task-[0-9a-f]{32}$'; }
result(){ printf '{"status":"%s","taskId":"%s","ephemeral":%s}\n' "$1" "$taskid" "$ephemeral"; }
fail(){ code=$1;if [ "$started" -eq 1 ] && [ -n "$record" ] && [ -n "$lock" ] && [ "$(field "$record" status)" = running ];then put "$record/status" retired || :;fi;result "$code";exit 1; }
safe_dir(){ [ ! -L "$1" ] && { [ -d "$1" ] || mkdir -p "$1"; }; }
init_state(){ safe_dir "$state" && safe_dir "$state/Records" && safe_dir "$state/Sessions" && safe_dir "$state/Locks" && safe_dir "$state/Logs" || return 1; if [ "$action" = run ];then probe=$(mktemp "$state/Locks/.probe.XXXXXXXX") || return 1;rm -f "$probe";fi; }
now(){ date +%s; }
put(){ [ ! -L "$1" ]||return 1;stage=$(mktemp "$1.tmp.XXXXXXXX")||return 1;printf '%s' "$2">"$stage"&&mv -f "$stage" "$1"; }
field(){ f=$1/$2;if [ -f "$f" ]&&[ ! -L "$f" ];then cat "$f";fi; }
acquire(){ valid_id "$1" && mkdir "$state/Locks/$1" 2>/dev/null; }
release(){ [ -z "$1" ] || rmdir "$1" 2>/dev/null || :; }
finish(){ release "$lock";if [ -n "$scratch" ];then rm -f "$scratch/"*;rmdir "$scratch" 2>/dev/null||:;fi; }
trap finish EXIT
trap 'exit 1' HUP INT TERM
delete_managed(){ [ "$1" = "$2/$3" ]&&valid_id "$3"&&[ ! -L "$1" ]||return 1;[ -e "$1" ]||return 0;[ -d "$1" ]||return 1;links=$(find "$1" -type l -print)||return 1;[ -z "$links" ]||return 1;rm -rf -- "$1"; }
clean(){
 removed=0 skipped=0
 for r in "$state"/Records/task-*;do
  [ -d "$r" ]&&[ ! -L "$r" ]||continue
  id=${r##*/};valid_id "$id"||continue
  if ! acquire "$id";then skipped=$((skipped+1));continue;fi
  if [ "$(field "$r" marker)" = codex-router-v1.6 ];then
   last=$(field "$r" last)
   case "$last" in ''|*[!0-9]*) :;; *) if [ "$action" = purge ]||[ "$(( $(now)-last ))" -ge 2592000 ];then
     if delete_managed "$state/Sessions/$id" "$state/Sessions" "$id"&&delete_managed "$r" "$state/Records" "$id";then removed=$((removed+1));else skipped=$((skipped+1));fi
   fi;;esac
  fi;release "$state/Locks/$id"
 done
 printf '{"removed":%s,"skipped":%s}\n' "$removed" "$skipped"
}
scan(){
 [ "$semantic" -eq 1 ]||fail SEMANTIC_CHECK_REQUIRED
 if sh "$root/scan.sh" -- "$1" >/dev/null 2>&1;then return;else rc=$?;fi
 case "$rc" in 10) [ "$review" -eq 1 ]||fail REVIEW_REQUIRED;;*) fail PRIVACY_BLOCK;;esac
}
quote(){ LC_ALL=C awk -f "$root/json-quote.awk" "$1"; }
if ! init_state 2>/dev/null;then
 [ "$action" = run ]&&[ -z "$taskid" ]||fail STATE_UNAVAILABLE
 state=$(mktemp -d "${TMPDIR:-/tmp}/codex-router-state.XXXXXXXX");init_state||fail STATE_UNAVAILABLE;ephemeral=1
fi
if [ "$action" = run ] && [ "$ephemeral" -eq 0 ];then
 last_cleanup=$(field "$state" last-cleanup);case "$last_cleanup" in ''|*[!0-9]*) last_cleanup=0;;esac
 if [ "$(( $(now)-last_cleanup ))" -ge 86400 ] && mkdir "$state/Locks/maintenance" 2>/dev/null;then
  clean >/dev/null || :;put "$state/last-cleanup" "$(now)" || :;release "$state/Locks/maintenance"
 fi
fi
case "$action" in cleanup|purge) clean;[ "$action" != purge ] || [ "$skipped" -eq 0 ];exit $?;;run|list|accept|retire) :;;*) fail BAD_ACTION;;esac
[ -n "$workspace" ]&&[ -d "$workspace" ]||fail WORKSPACE_REQUIRED
scope=$(CDPATH= cd -P -- "$workspace"&&pwd -P)||fail WORKSPACE_REQUIRED
case "$scope" in *'
'*) fail UNSAFE_WORKSPACE;;esac
if [ "$action" = list ];then
 for r in "$state"/Records/task-*;do
  [ -d "$r" ]&&[ ! -L "$r" ]||continue;id=${r##*/};valid_id "$id"||continue
  [ "$(field "$r" marker)" = codex-router-v1.6 ]&&[ "$(field "$r" scope)" = "$scope" ]||continue
  last=$(field "$r" last);case "$last" in ''|*[!0-9]*) continue;;esac
  [ "$(( $(now)-last ))" -lt 2592000 ]||continue
  printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$(field "$r" key)" "$(field "$r" status)" "$(field "$r" backend)" "$last"
 done;exit 0
fi
printf '%s\n' "$taskkey"|LC_ALL=C grep -Eq '^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$'||fail BAD_TASK_KEY
resumed=0
if [ -n "$taskid" ];then
 resumed=1;valid_id "$taskid"||{ taskid=;fail BAD_TASK_ID; }
else
 [ "$action" = run ]||fail TASK_ID_REQUIRED
 taskid=task-$(od -An -N16 -tx1 /dev/urandom|tr -d ' \n');valid_id "$taskid"||fail LOCAL_ERROR
fi
acquire "$taskid"||fail BUSY;lock=$state/Locks/$taskid
record=$state/Records/$taskid;data=$state/Sessions/$taskid
if [ "$resumed" -eq 1 ];then
 [ -d "$record" ]&&[ -d "$data" ]&&[ ! -L "$record" ]&&[ ! -L "$data" ]||fail UNKNOWN_TASK
 [ "$(field "$record" marker)" = codex-router-v1.6 ]&&[ "$(field "$record" scope)" = "$scope" ]&&[ "$(field "$record" key)" = "$taskkey" ]||fail SCOPE_MISMATCH
 last=$(field "$record" last);case "$last" in ''|*[!0-9]*) fail INVALID_STATE;;esac
 [ "$(( $(now)-last ))" -lt 2592000 ]||fail EXPIRED
else
 safe_dir "$record"&&safe_dir "$data"||fail UNSAFE_STATE
 put "$record/marker" codex-router-v1.6;put "$record/scope" "$scope";put "$record/key" "$taskkey";put "$record/created" "$(now)";put "$record/last" "$(now)";put "$record/status" new
fi
if [ "$action" = retire ];then put "$record/status" retired;result RETIRED;exit 0;fi
if [ "$action" = accept ];then
 [ "$(field "$record" status)" = pending ]&&[ "$semantic" -eq 1 ]||fail ACCEPT_DENIED
 [ "$(field "$record" outputCheck)" != 10 ]||[ "$review" -eq 1 ]||fail REVIEW_REQUIRED
 if [ "$(field "$record" backend)" = api ] && [ "$(field "$record" reusable)" = yes ];then
  h=$data/history;safe_dir "$h"||fail UNSAFE_STATE;n=$(field "$record" turns);n=${n:-0};case "$n" in *[!0-9]*) fail INVALID_STATE;;esac
  n=$((n+1));[ "$n" -le 20 ]||fail NEW_SESSION_REQUIRED
  cp "$data/pending-prompt.txt" "$h/$n-user.txt";cp "$data/answer.txt" "$h/$n-assistant.txt";rm -f "$data/pending-prompt.txt";put "$record/turns" "$n"
 fi
 if [ "$(field "$record" reusable)" = yes ];then put "$record/status" ready;else put "$record/status" retired;fi
 result ACCEPTED;exit 0
fi
case "$mode" in text|read|write) :;;*) fail BAD_MODE;;esac
if [ "$resumed" -eq 1 ];then [ "$(field "$record" status)" = ready ]&&[ "$(field "$record" mode)" = "$mode" ]||fail SESSION_NOT_REUSABLE;fi
[ "$mode" = text ] || [ "$authorized" -eq 1 ] || fail WORKSPACE_AUTHORIZATION_REQUIRED
[ "$mode" = text ] || { [ ! -e "$scope/.env" ] && [ ! -L "$scope/.env" ]; } || fail WORKSPACE_ENV_PRESENT
[ -f "$prompt" ] && [ ! -L "$prompt" ] || fail PROMPT_REQUIRED
[ "$(wc -c < "$prompt" | tr -d ' ')" -le 8388608 ] || fail INPUT_UNSAFE
scratch=$(mktemp -d "$data/.run.XXXXXXXX")
cp "$prompt" "$scratch/prompt.txt"
prompt=$scratch/prompt.txt
[ "$mode" != text ]||[ -z "$inputs" ]||fail TEXT_INPUT_MUST_BE_IN_PROMPT
scan "$prompt"
oldifs=$IFS;IFS='
';set -f
for f in $inputs;do [ -n "$f" ]||continue;[ -f "$f" ]&&[ ! -L "$f" ]||fail INPUT_MISSING; physical=$(CDPATH= cd -P -- "$(dirname -- "$f")" && pwd -P)/$(basename -- "$f");case "$physical" in "$scope"/*) :;; *) fail INPUT_OUTSIDE_WORKSPACE;; esac; scan "$f";done
set +f;IFS=$oldifs
key=${DEEPSEEK_API_KEY:-};credential=$HOME/.config/deepseek-routing/api-key
[ ! -f "$credential" ]||key=$(cat "$credential")
case "$key" in sk-*) :;;*) fail AUTH_MISSING;;esac
case "$key" in *[!A-Za-z0-9_-]*) fail AUTH_MISSING;;esac
[ "${#key}" -ge 11 ]&&[ "${#key}" -le 515 ]||fail AUTH_MISSING
backend=dsh;[ "$mode" != text ]||backend=api
[ "$resumed" -eq 0 ]||[ "$(field "$record" backend)" = "$backend" ]||fail BACKEND_MISMATCH
started=1
put "$record/status" running;put "$record/last" "$(now)";put "$record/backend" "$backend";put "$record/mode" "$mode"
beg=$(now);logs_disabled=1;session=
if [ "$backend" = api ];then
 command -v curl >/dev/null 2>&1||fail API_UNAVAILABLE
 n=$(field "$record" turns);n=${n:-0};case "$n" in *[!0-9]*) fail INVALID_HISTORY;;esac
 [ "$n" -lt 20 ]||fail NEW_SESSION_REQUIRED
 i=1;while [ "$i" -le "$n" ];do scan "$data/history/$i-user.txt";scan "$data/history/$i-assistant.txt";i=$((i+1));done
 (
  printf '{"model":"deepseek-flash","stream":false,"thinking":{"type":"disabled"},"max_tokens":8192,"messages":['
  i=1;while [ "$i" -le "$n" ];do
   printf '{"role":"user","content":';quote "$data/history/$i-user.txt"||exit 2
   printf '},{"role":"assistant","content":';quote "$data/history/$i-assistant.txt"||exit 2;printf '},';i=$((i+1))
  done
  printf '{"role":"user","content":';quote "$prompt"||exit 2;printf '}]}'
 ) > "$scratch/request"||fail INVALID_INPUT
 [ "$(wc -c < "$scratch/request"|tr -d ' ')" -le 8388608 ]||fail NEW_SESSION_REQUIRED
 curl_rc=0;if http=$(printf 'header = "Authorization: Bearer %s"\n' "$key"|curl -q --config - --proto =https --max-redirs 0 --silent --show-error --connect-timeout 20 --max-time 180 --max-filesize 16777216 -H 'Content-Type: application/json' --data-binary "@$scratch/request" --output "$scratch/raw" --write-out '%{http_code}' 'https://api.deepseek.com/chat/completions' 2>/dev/null);then :;else curl_rc=$?;case "$curl_rc" in 5|6|7|28|52|55|56) fail NETWORK;; *) fail API_TRANSPORT_ERROR;; esac;fi
 case "$http" in 200) :;;401|403) fail AUTH_FAILED;;*) fail API_HTTP_ERROR;;esac
 LC_ALL=C awk -v kind=api -v out="$scratch" -f "$root/router-json.awk" "$scratch/raw"||fail API_BAD_RESPONSE
 cp "$prompt" "$data/pending-prompt.txt"
else
 command -v dsh >/dev/null 2>&1||fail DSH_UNAVAILABLE
 home=$data/dsh;safe_dir "$home"||fail UNSAFE_STATE
[ ! -e "$home/.env" ] && [ ! -L "$home/.env" ] || fail DSH_ENV_PRESENT
 patch=$home/router-privacy.yml
 put "$patch" '- id: session-log-deepseek
  config:
    enabled: false
- id: agent-instructions
  disabled: true
'
 export DSH_HOME="$home" DSH_AGENTS_HOME="$home/router-agents" DSH_TELEMETRY_MODE=DISABLED DSH_TELEMETRY_DISABLED=1 DEEPSEEK_BASE_URL=https://api.deepseek.com/anthropic DEEPSEEK_API_KEY="$key"
 (cd "$scope"&&dsh --profile headless --patch "$patch" --dump-config > "$scratch/config" 2>/dev/null)||fail DSH_CONFIG_UNVERIFIED
 row(){ awk -v id="$1" '$0 ~ "^[ \t]*-[ \t]+id:[ \t]*" id "[ \t]*$" {seen++;on=1;next} on&&$0~/^[ \t]*-[ \t]+id:/ {on=0} on{print} END{if(seen!=1)exit 2}' "$scratch/config"; }
 row agent-instructions > "$scratch/instructions"||fail DSH_CONTEXT_UNVERIFIED
 grep -Eq '^[[:space:]]+disabled:[[:space:]]*true[[:space:]]*$' "$scratch/instructions" && ! grep -Eq '^[[:space:]]+disabled:[[:space:]]*false[[:space:]]*$' "$scratch/instructions" || fail DSH_CONTEXT_UNVERIFIED
 if row session-log-deepseek > "$scratch/logconfig"&&grep -Eq '^[[:space:]]+enabled:[[:space:]]*false[[:space:]]*$' "$scratch/logconfig"&&! grep -Eq '^[[:space:]]+enabled:[[:space:]]*true[[:space:]]*$' "$scratch/logconfig";then :;else
  [ "$consent" -eq 1 ]&&[ "$resumed" -eq 0 ]||fail LOG_CONSENT_REQUIRED;logs_disabled=0
 fi
 permission=read-only;[ "$mode" != write ]||permission=workspace-write
 set -- --profile headless --patch "$patch" --permission-mode "$permission" --approval-policy never --json
 if [ "$resumed" -eq 1 ];then
  session=$(field "$record" session);[ -n "$session" ]||fail HISTORY_MISSING
  [ -d "$home/sessions" ] && [ ! -L "$home/sessions" ] || fail HISTORY_MISSING
  find "$home/sessions" -type f -name '*.jsonl' > "$scratch/history-files"
  [ -s "$scratch/history-files" ] || fail HISTORY_MISSING
  while IFS= read -r log;do scan "$log";done < "$scratch/history-files"
  set -- "$@" --session-id "$session"
 fi
 rc=0;(cd "$scope"&&dsh "$@" - < "$prompt" > "$scratch/raw" 2>/dev/null)||rc=$?
 [ "$(wc -c < "$scratch/raw"|tr -d ' ')" -le 33554432 ]||fail DSH_BAD_EVENT
 LC_ALL=C awk -v kind=dsh -v out="$scratch" -f "$root/router-json.awk" "$scratch/raw"||fail DSH_BAD_EVENT
 status=$(cat "$scratch/status")
 if [ "$status" = NETWORK ]&&[ "$mode" = write ];then fail DSH_FAILED_CHECK_WORKSPACE;fi
 [ "$status" = OK ]||fail "$status"
 [ "$rc" -eq 0 ]||fail DSH_FAILED_CHECK_WORKSPACE
 sid=$(cat "$scratch/session");printf '%s\n' "$sid"|grep -Eq '^session-[0-9a-fA-F-]{36}$'||fail DSH_BAD_SESSION
 [ -z "$session" ]||[ "$session" = "$sid" ]||fail DSH_BAD_SESSION;session=$sid
fi
status=$(cat "$scratch/status");[ "$status" = OK ]||fail "$status"
cp "$scratch/answer" "$data/answer.txt"
check=0;sh "$root/scan.sh" -- "$data/answer.txt" >/dev/null 2>&1||check=$?
put "$record/outputCheck" "$check";put "$record/session" "$session";put "$record/last" "$(now)"
reusable=no;if { [ "$check" -eq 0 ]||[ "$check" -eq 10 ]; }&&[ "$logs_disabled" -eq 1 ]&&[ "$ephemeral" -eq 0 ];then reusable=yes;fi
put "$record/reusable" "$reusable";put "$record/status" pending
put "$record/last-run" "$backend $(now) $(( $(now)-beg )) $check PENDING_REVIEW"
printf '{"status":"PENDING_REVIEW","taskId":"%s","backend":"%s","resumed":%s,"ephemeral":%s,"logsDisabled":%s,"outputCheck":%s,"seconds":%s,"reusable":"%s","answerFile":' "$taskid" "$backend" "$resumed" "$ephemeral" "$logs_disabled" "$check" "$(( $(now)-beg ))" "$reusable"
printf '%s' "$data/answer.txt" > "$scratch/path";quote "$scratch/path"
printf ',"usage":'
if [ -f "$scratch/total_tokens" ];then printf '{"total_tokens":%s,"prompt_tokens":%s,"completion_tokens":%s}' "$(cat "$scratch/total_tokens")" "$(cat "$scratch/prompt_tokens" 2>/dev/null||printf null)" "$(cat "$scratch/completion_tokens" 2>/dev/null||printf null)";else printf null;fi
printf '}\n'
