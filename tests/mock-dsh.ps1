$ErrorActionPreference='Stop'
if($args -contains '--dump-config'){
 '- id: session-log-deepseek'
 '  config:'
 if($env:MOCK_DSH_LOG_ENABLED){'    enabled: true'}else{'    enabled: false'}
 '- id: agent-instructions'
 '  disabled: true'
 '- id: foo'
 '  disabled: false'
 exit 0
}
$sid='session-12345678-1234-1234-1234-123456789012'
if($args -contains '--session-id'){$idx=[Array]::IndexOf($args,'--session-id');if($args[$idx+1] -ne $sid){exit 2}}
$null=@($input)
[void][IO.Directory]::CreateDirectory((Join-Path $env:DSH_HOME 'sessions'))
[IO.File]::WriteAllText((Join-Path $env:DSH_HOME 'sessions\session.jsonl'),'{"type":"fixture","content":"ordinary test data"}')
'{"type":"session","sessionId":"session-12345678-1234-1234-1234-123456789012"}'
if($env:MOCK_DSH_REFUSE){'{"type":"final","sessionId":"session-12345678-1234-1234-1234-123456789012","reason":{"kind":"content_filter"},"answer":""}';exit 1}
'{"type":"thinking","text":"never expose this intermediate event"}'
'{"type":"final","sessionId":"session-12345678-1234-1234-1234-123456789012","reason":{"kind":"completed"},"answer":"Mock result"}'
exit 0

