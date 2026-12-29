#!/bin/sh
set -eu
[ "${DEEPSEEK_BASE_URL:-}" = https://api.deepseek.com/anthropic ] || { echo "Wrong Harness endpoint" >&2; exit 2; }
for a in "$@";do
 if [ "$a" = --dump-config ];then
  printf '%s\n' '- id: session-log-deepseek' '  config:'
  if [ -n "${MOCK_DSH_LOG_ENABLED:-}" ];then echo '    enabled: true';else echo '    enabled: false';fi
  printf '%s\n' '- id: agent-instructions' '  disabled: true' '- id: foo' '  disabled: false';exit 0
 fi
done
cat >/dev/null
mkdir -p "$DSH_HOME/sessions"
printf '%s\n' '{"type":"fixture","content":"ordinary test data"}' > "$DSH_HOME/sessions/session.jsonl"
printf '%s\n' '{"type":"session","sessionId":"session-12345678-1234-1234-1234-123456789012"}'
if [ -n "${MOCK_DSH_REFUSE:-}" ];then printf '%s\n' '{"type":"final","sessionId":"session-12345678-1234-1234-1234-123456789012","reason":{"kind":"content_filter"},"answer":""}';exit 1;fi
printf '%s\n' '{"type":"thinking","text":"not displayed"}' '{"type":"final","sessionId":"session-12345678-1234-1234-1234-123456789012","reason":{"kind":"completed"},"answer":"Mock result"}'

