$ErrorActionPreference='Stop'
if($env:DEEPSEEK_BASE_URL -ne 'https://api.deepseek.com/anthropic'){throw 'Wrong Harness endpoint'}
if($env:MOCK_DSH_MARKER){[IO.File]::AppendAllText($env:MOCK_DSH_MARKER,"called`n")}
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
$answer=if($env:MOCK_DSH_OUTPUT_ERROR){'invalid'+[char]1}else{if($env:MOCK_DSH_ANSWER){$env:MOCK_DSH_ANSWER}else{'Mock result'}}
@{type='final';sessionId=$sid;reason=@{kind='completed'};answer=$answer}|ConvertTo-Json -Compress -Depth 5
exit 0

