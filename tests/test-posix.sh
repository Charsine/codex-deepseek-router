#!/bin/sh
set -eu
repo=$(CDPATH= cd -- "$(dirname -- "$0")/.."&&pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/codex-router-test.XXXXXXXX")
# Clean only the specific temporary test directory we created.
trap 'case "$tmp" in */codex-router-test.*) rm -rf -- "$tmp";; esac' EXIT HUP INT TERM
export HOME="$tmp/home" CODEX_HOME="$tmp/codex" DEEPSEEK_API_KEY=sk-fixture-not-real
mkdir -p "$HOME" "$CODEX_HOME" "$tmp/bin" "$tmp/work" "$tmp/other"
printf 'Unrelated user instructions\n' > "$CODEX_HOME/AGENTS.md"
{ echo 'keyword,_sensitivewords,other';i=1;while [ "$i" -le 130 ];do echo "candidate$i,1,0";i=$((i+1));done; } > "$tmp/fixture.csv"
sh "$repo/install.sh" --skip-api --no-schedule --input-csv "$tmp/fixture.csv"
root=$CODEX_HOME/prompt-modules/deepseek; router=$root/invoke-deepseek.sh
cp "$repo/tests/mock-dsh.sh" "$tmp/bin/dsh";cp "$repo/tests/mock-curl.sh" "$tmp/bin/curl";chmod +x "$tmp/bin/dsh" "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH"
prompt=$tmp/work/prompt.txt;printf 'ordinary test task\n' > "$prompt"
status(){ printf '%s\n' "$1"|grep -Fq "\"status\":\"$2\""; }
assert(){ status "$1" "$2" || { echo "FAIL: $3" >&2;exit 1; };echo "PASS: $3"; }
task_id(){ printf '%s\n' "$1"|sed -n 's/.*"taskId":"\(task-[0-9a-f]*\)".*/\1/p'; }
run_dsh(){ sh "$router" run --workspace "$tmp/work" --task-key fixture --mode read --prompt-file "$prompt" --semantic-checked --workspace-authorized "$@"; }
a=$(run_dsh);assert "$a" PENDING_REVIEW 'DSH new task';id=$(task_id "$a")
[ "$(cat "$root/State/Sessions/$id/answer.txt")" = 'Mock result' ]
b=$(run_dsh --task-id "$id"||:);assert "$b" SESSION_NOT_REUSABLE 'Unreviewed session does not resume'
b=$(sh "$router" accept --workspace "$tmp/work" --task-key fixture --task-id "$id" --semantic-checked);assert "$b" ACCEPTED 'Accept'
b=$(sh "$router" run --workspace "$tmp/other" --task-key fixture --mode read --task-id "$id" --prompt-file "$prompt" --semantic-checked --workspace-authorized||:);assert "$b" SCOPE_MISMATCH 'Workspace isolation'
mkdir "$root/State/Locks/$id";b=$(run_dsh --task-id "$id"||:);assert "$b" BUSY 'Lock';rmdir "$root/State/Locks/$id"
b=$(run_dsh --task-id "$id");assert "$b" PENDING_REVIEW 'DSH resume';printf '%s\n' "$b"|grep -Fq '"resumed":1'
printf 'blocked-fixture\n' > "$root/Keywords/local-block-terms.txt";printf 'blocked-fixture\n' > "$tmp/bad"
b=$(sh "$router" run --workspace "$tmp/work" --task-key blocked --mode text --prompt-file "$tmp/bad" --semantic-checked||:);assert "$b" PRIVACY_BLOCK 'Privacy block'
b=$(sh "$router" run --workspace "$tmp/work" --task-key unauthorized --mode write --prompt-file "$prompt" --semantic-checked||:);assert "$b" WORKSPACE_AUTHORIZATION_REQUIRED 'Authorization'
export MOCK_DSH_LOG_ENABLED=1
b=$(run_dsh||:);assert "$b" LOG_CONSENT_REQUIRED 'Log consent gate'
b=$(run_dsh --allow-log-upload-once);assert "$b" PENDING_REVIEW 'Single consent';printf '%s\n' "$b"|grep -Fq '"reusable":"no"'
unset MOCK_DSH_LOG_ENABLED
export MOCK_DSH_REFUSE=1;b=$(run_dsh||:);assert "$b" REFUSED 'Explicit refusal';unset MOCK_DSH_REFUSE
a=$(sh "$router" run --workspace "$tmp/work" --task-key api-test --mode text --prompt-file "$prompt" --semantic-checked);assert "$a" PENDING_REVIEW 'API first turn';aid=$(task_id "$a")
[ "$(cat "$root/State/Sessions/$aid/answer.txt")" = 'Mock API / messages 1' ]
b=$(sh "$router" accept --workspace "$tmp/work" --task-key api-test --task-id "$aid" --semantic-checked);assert "$b" ACCEPTED 'API accept'
b=$(sh "$router" run --workspace "$tmp/work" --task-key api-test --mode text --task-id "$aid" --prompt-file "$prompt" --semantic-checked);assert "$b" PENDING_REVIEW 'API continue';[ "$(cat "$root/State/Sessions/$aid/answer.txt")" = 'Mock API / messages 3' ]
printf '%s' "$(( $(date +%s)-2592001 ))" > "$root/State/Records/$id/last"
b=$(run_dsh --task-id "$id"||:);assert "$b" EXPIRED 'Expired session'
sh "$router" cleanup;[ ! -e "$root/State/Sessions/$id" ]
sh "$root/manage.sh" uninstall;[ "$(cat "$CODEX_HOME/AGENTS.md")" = 'Unrelated user instructions' ];[ -d "$root/State/Sessions/$aid" ]
sh "$router" purge;[ ! -e "$root/State/Sessions/$aid" ]
echo 'ALL POSIX MOCK TESTS PASSED'

