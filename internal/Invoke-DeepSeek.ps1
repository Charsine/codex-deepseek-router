[CmdletBinding()]
param(
 [ValidateSet('Run','List','Accept','Retire','Cleanup','Purge')][string]$Action='Run',
 [string]$Workspace, [string]$TaskKey, [string]$TaskId, [string]$PromptFile,
 [string[]]$InputFile=@(), [ValidateSet('Text','Read','Write')][string]$Mode='Text',
 [switch]$SemanticChecked,[switch]$ReviewApproved,[switch]$AllowLogUploadOnce,[switch]$WorkspaceAuthorized
)
$ErrorActionPreference='Stop'
$utf8=[Text.UTF8Encoding]::new($false)
$root=$PSScriptRoot
$state=Join-Path $root 'State'
$lock=$null; $record=$null; $data=$null; $ephemeral=$false; $snapshot=$null; $runStarted=$false
$epoch={ [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
function Emit($v){Write-Output ($v|ConvertTo-Json -Depth 8 -Compress)}
function Stop-Run([string]$code){throw "ROUTER:$code"}
function Safe-Dir($p){
 if(Test-Path -LiteralPath $p){
  $x=Get-Item -LiteralPath $p -Force
  if(!$x.PSIsContainer -or ($x.Attributes -band [IO.FileAttributes]::ReparsePoint)){Stop-Run 'UNSAFE_STATE'}
 }else{[void][IO.Directory]::CreateDirectory($p)}
}
function Init-State{
 for($ancestor=(Get-Item -LiteralPath $root -Force);$null -ne $ancestor;$ancestor=$ancestor.Parent){if($ancestor.Attributes -band [IO.FileAttributes]::ReparsePoint){Stop-Run 'UNSAFE_STATE'}}
 Safe-Dir $state
 foreach($n in @('Records','Sessions','Locks','Logs')){Safe-Dir (Join-Path $state $n)}
 if($Action -eq 'Run'){$probe=Join-Path (Join-Path $state 'Locks') ('.probe-'+[guid]::NewGuid().ToString('N'));[IO.File]::WriteAllText($probe,'');Remove-Item -LiteralPath $probe -Force}
}
function Put($p,$v){
 if(Test-Path -LiteralPath $p){
  if((Get-Item -LiteralPath $p -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){Stop-Run 'UNSAFE_STATE'}
 }
 $stage=$p+'.tmp-'+[Guid]::NewGuid().ToString('N')
 [IO.File]::WriteAllText($stage,[string]$v,$utf8)
 if(Test-Path -LiteralPath $p){[IO.File]::Replace($stage,$p,($stage+'.bak'));Remove-Item -LiteralPath ($stage+'.bak') -Force}else{[IO.File]::Move($stage,$p)}
}
function Get-Field($p,$name){
 $f=Join-Path $p $name
 if(!(Test-Path -LiteralPath $f)){return ''}
 $x=Get-Item -LiteralPath $f -Force
 if($x.PSIsContainer -or ($x.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $x.Length -gt 65536){Stop-Run 'UNSAFE_STATE'}
 return [IO.File]::ReadAllText($f)
}
function Scope{
 if(!$Workspace){Stop-Run 'WORKSPACE_REQUIRED'}
 $x=Get-Item -LiteralPath $Workspace -Force
 if(!$x.PSIsContainer){Stop-Run 'WORKSPACE_REQUIRED'}
 # Refuse junction/symlink ancestry instead of guessing canonical identity.
 for($p=$x;$null -ne $p;$p=$p.Parent){if($p.Attributes -band [IO.FileAttributes]::ReparsePoint){Stop-Run 'UNSAFE_WORKSPACE'}}
 return $x.FullName
}
function Valid-Id($id){return $id -cmatch '^task-[0-9a-f]{32}$'}
function Acquire($id){
 if(!(Valid-Id $id)){Stop-Run 'BAD_TASK_ID'}
 $p=Join-Path (Join-Path $state 'Locks') $id
 try{New-Item -ItemType Directory -Path $p -ErrorAction Stop|Out-Null}catch{Stop-Run 'BUSY'}
 return $p
}
function Release($p){if($p -and (Test-Path -LiteralPath $p)){Remove-Item -LiteralPath $p -ErrorAction SilentlyContinue}}
function Delete-Managed($p,$parent,$id){
 $expected=Join-Path $parent $id
 if(!(Valid-Id $id) -or [IO.Path]::GetFullPath($p) -cne [IO.Path]::GetFullPath($expected)){Stop-Run 'UNSAFE_DELETE'}
 if(!(Test-Path -LiteralPath $p)){return}
 $item=Get-Item -LiteralPath $p -Force
 if(!$item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)){Stop-Run 'UNSAFE_DELETE'}
 if(@(Get-ChildItem -LiteralPath $p -Recurse -Force -ErrorAction Stop|Where-Object {$_.Attributes -band [IO.FileAttributes]::ReparsePoint}).Count){Stop-Run 'UNSAFE_DELETE'}
 Remove-Item -LiteralPath $p -Recurse -Force
}
function Clean([bool]$all){
 $removed=0;$skipped=0
 foreach($r in @(Get-ChildItem -LiteralPath (Join-Path $state 'Records') -Directory -Force)){
  if(!(Valid-Id $r.Name) -or ($r.Attributes -band [IO.FileAttributes]::ReparsePoint)){continue}
  $l=$null
  try{
   $l=Acquire $r.Name
   if((Get-Field $r.FullName 'marker') -ne 'codex-router-v1.6'){continue}
   $last=0L
   if(![long]::TryParse((Get-Field $r.FullName 'last'),[ref]$last)){continue}
   if(!$all -and ((&$epoch)-$last -lt 2592000)){continue}
   Delete-Managed (Join-Path (Join-Path $state 'Sessions') $r.Name) (Join-Path $state 'Sessions') $r.Name
   Delete-Managed (Join-Path (Join-Path $state 'Records') $r.Name) (Join-Path $state 'Records') $r.Name
   $removed++
  }catch{[Console]::Error.WriteLine("Cleanup skipped a managed record.");$skipped++}finally{Release $l}
 }
 return @{removed=$removed;skipped=$skipped}
}
function Check-Files([string[]]$files,[bool]$approved){
 if(!$SemanticChecked){Stop-Run 'SEMANTIC_CHECK_REQUIRED'}
 $scanner=Join-Path $root 'Test-DeepSeekInput.ps1'
 if(!(Test-Path -LiteralPath $scanner)){Stop-Run 'SCANNER_MISSING'}
 # Scanner calls exit; use separate process and array argument via repeated invocation.
 foreach($f in $files){
  $null=& (Get-Process -Id $PID).Path -NoProfile -File $scanner -InputFile $f -KeywordDir (Join-Path $root 'Keywords')
  $c=$LASTEXITCODE
  if($c -eq 10 -and !$approved){Stop-Run 'REVIEW_REQUIRED'}
  if($c -notin @(0,10)){Stop-Run 'PRIVACY_BLOCK'}
 }
}
function Check-Output($f){
 $null=& (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $root 'Test-DeepSeekInput.ps1') -InputFile $f -KeywordDir (Join-Path $root 'Keywords')
 return $LASTEXITCODE
}
function Patch-Row($dump,$id){
 $matches=[regex]::Matches($dump,'(?m)^([ \t]*)-\s+id:\s*'+[regex]::Escape($id)+'\s*\r?$')
 if($matches.Count -ne 1){return ''}
 $m=$matches[0];$tail=$dump.Substring($m.Index+$m.Length)
 $next=[regex]::Match($tail,'(?m)^'+[regex]::Escape($m.Groups[1].Value)+'-\s+')
 if($next.Success){$tail=$tail.Substring(0,$next.Index)}
 return $tail
}
function Dsh-Call($dsh,$cwd,$dshHome,$file,$resume){
 $patch=Join-Path $dshHome 'router-privacy.yml'
 Put $patch "- id: session-log-deepseek$([Environment]::NewLine)  config:$([Environment]::NewLine)    enabled: false$([Environment]::NewLine)- id: agent-instructions$([Environment]::NewLine)  disabled: true$([Environment]::NewLine)"
 $saved=@{}
 foreach($n in @('DSH_HOME','DSH_AGENTS_HOME','DSH_TELEMETRY_MODE','DSH_TELEMETRY_DISABLED','DEEPSEEK_BASE_URL','DEEPSEEK_API_KEY')){$saved[$n]=[Environment]::GetEnvironmentVariable($n,'Process')}
 $oldEncoding=$OutputEncoding
 try{
  $env:DSH_HOME=$dshHome;$env:DSH_AGENTS_HOME=Join-Path $dshHome 'router-agents'
  $env:DSH_TELEMETRY_MODE='DISABLED';$env:DSH_TELEMETRY_DISABLED='1'
  $env:DEEPSEEK_BASE_URL='https://api.deepseek.com/anthropic';$env:DEEPSEEK_API_KEY=$script:key
  $OutputEncoding=$utf8
  Push-Location -LiteralPath $cwd
  try{
   $dump=((& $dsh --profile headless --patch $patch --dump-config 2>$null)|Out-String)
   if($LASTEXITCODE -ne 0){Stop-Run 'DSH_CONFIG_UNVERIFIED'}
   $instructions=Patch-Row $dump 'agent-instructions'
   if($instructions -notmatch '(?m)^\s+disabled:\s*true\s*$' -or $instructions -match '(?m)^\s+disabled:\s*false\s*$'){Stop-Run 'DSH_CONTEXT_UNVERIFIED'}
   $logs=Patch-Row $dump 'session-log-deepseek'
   $verified=($logs -match '(?m)^\s+enabled:\s*false\s*$' -and $logs -notmatch '(?m)^\s+enabled:\s*true\s*$')
   if(!$verified -and (!$AllowLogUploadOnce -or $resume)){Stop-Run 'LOG_CONSENT_REQUIRED'}
   $argsList=@('--profile','headless','--patch',$patch,'--permission-mode',$(if($Mode -eq 'Write'){'workspace-write'}else{'read-only'}),'--approval-policy','never','--json')
   if($resume){$argsList+=@('--session-id',$resume)}
   $argsList+='-'
   $sid='';$final=$null;$eventsError=$null
   [IO.File]::ReadAllText($file,$utf8)| & $dsh @argsList 2>$null |ForEach-Object {
    try{$e=$_|ConvertFrom-Json -ErrorAction Stop}catch{Stop-Run 'DSH_BAD_EVENT'}
    if($e.type -eq 'session'){$sid=[string]$e.sessionId}
    elseif($e.type -eq 'final'){$final=$e}
    elseif($e.type -eq 'error'){$eventsError=$e}
   }
   $rc=$LASTEXITCODE
   if($rc -ne 0 -or !$final -or $final.reason.kind -ne 'completed'){
    if(($final.reason.kind -in @('content_filter','refused','safety')) -or ($eventsError.code -in @('CONTENT_FILTER','REFUSAL'))){Stop-Run 'REFUSED'}
    if($Mode -ne 'Write' -and $eventsError.code -in @('ECONNRESET','ETIMEDOUT','ENOTFOUND','EAI_AGAIN','ECONNREFUSED')){Stop-Run 'NETWORK'}
    Stop-Run 'DSH_FAILED_CHECK_WORKSPACE'
   }
   if($sid -notmatch '^session-[0-9a-fA-F-]{36}$' -or $final.sessionId -ne $sid -or ($resume -and $sid -ne $resume)){Stop-Run 'DSH_BAD_SESSION'}
   $answer=[string]$final.answer
   if(!$answer -and $final.PSObject.Properties['text']){$answer=[string]$final.text}
   if([string]::IsNullOrWhiteSpace($answer)){Stop-Run 'EMPTY_RESULT'}
   return @{answer=$answer;session=$sid;logsDisabled=$verified;usage=$null}
  }finally{Pop-Location}
 }finally{
  $OutputEncoding=$oldEncoding
  foreach($n in $saved.Keys){[Environment]::SetEnvironmentVariable($n,$saved[$n],'Process')}
 }
}
function Api-Call($file,$dir,$resuming){
 $messages=@()
 $history=Join-Path $dir 'history.json'
 if($resuming){
  if(!(Test-Path -LiteralPath $history)){Stop-Run 'HISTORY_MISSING'}
  $messages=@([IO.File]::ReadAllText($history)|ConvertFrom-Json)
  if($messages.Count -gt 40){Stop-Run 'NEW_SESSION_REQUIRED'}
  foreach($msg in $messages){
   if($msg.role -notin @('user','assistant') -or $msg.content -isnot [string]){Stop-Run 'INVALID_HISTORY'}
   $f=Join-Path $dir 'history-check.txt';try{Put $f $msg.content;Check-Files @($f) $ReviewApproved}finally{if(Test-Path -LiteralPath $f){Remove-Item -LiteralPath $f -Force}}
  }
 }
 $messages+=@(@{role='user';content=[IO.File]::ReadAllText($file,$utf8)})
 $body=@{model='deepseek-flash';messages=$messages;stream=$false;thinking=@{type='disabled'};max_tokens=8192}|ConvertTo-Json -Depth 12 -Compress
 if($utf8.GetByteCount($body) -gt 8388608){Stop-Run 'NEW_SESSION_REQUIRED'}
 try{
  $response=Invoke-RestMethod -Method Post -Uri 'https://api.deepseek.com/chat/completions' -Headers @{Authorization="Bearer $script:key"} -ContentType 'application/json; charset=utf-8' -Body $utf8.GetBytes($body) -TimeoutSec 180 -MaximumRedirection 0
 }catch{
  if($_.Exception.Response){
   $status=[int]$_.Exception.Response.StatusCode
   if($status -in @(401,403)){Stop-Run 'AUTH_FAILED'}
   Stop-Run 'API_HTTP_ERROR'
  }
  if($_.Exception -is [Net.WebException] -and $_.Exception.Status -in @('NameResolutionFailure','ConnectFailure','Timeout','ConnectionClosed','ReceiveFailure','SendFailure')){Stop-Run 'NETWORK'}
  if($_.Exception.InnerException -is [Net.Sockets.SocketException] -or $_.Exception -is [System.Threading.Tasks.TaskCanceledException]){Stop-Run 'NETWORK'}
  Stop-Run 'API_TRANSPORT_ERROR'
 }
 $choice=$response.choices[0]
 if($choice.finish_reason -eq 'content_filter'){Stop-Run 'REFUSED'}
 if($choice.finish_reason -ne 'stop' -or [string]::IsNullOrWhiteSpace([string]$choice.message.content)){Stop-Run 'INCOMPLETE_RESULT'}
 $answer=[string]$choice.message.content
 $messages+=@(@{role='assistant';content=$answer})
 Put (Join-Path $dir 'pending-history.json') (ConvertTo-Json -InputObject @($messages) -Depth 12 -Compress)
 return @{answer=$answer;session='';logsDisabled=$true;usage=$response.usage}
}
try{
 try{Init-State}catch{
  if($Action -ne 'Run' -or $TaskId){throw}
  $state=Join-Path ([IO.Path]::GetTempPath()) ('codex-router-state-'+[Guid]::NewGuid().ToString('N'));Init-State;$ephemeral=$true
 }
 if($Action -in @('Cleanup','Purge')){$c=Clean ($Action -eq 'Purge');Emit $c;if($Action -eq 'Purge' -and $c.skipped -gt 0){exit 1};exit 0}
 if($Action -eq 'Run' -and !$ephemeral){$day=Join-Path $state 'last-cleanup';$dayValue=0L;if((!(Test-Path -LiteralPath $day) -or ![long]::TryParse((Get-Field $state 'last-cleanup'),[ref]$dayValue) -or ((&$epoch)-$dayValue -ge 86400))){$maintenance=Join-Path (Join-Path $state 'Locks') 'maintenance';try{New-Item -ItemType Directory -Path $maintenance -ErrorAction Stop|Out-Null;try{$null=Clean $false;Put $day (&$epoch)}finally{Release $maintenance}}catch{}}}
 $scope=Scope
 if($Action -eq 'List'){
  $list=@(foreach($r in Get-ChildItem -LiteralPath (Join-Path $state 'Records') -Directory -Force){
   if(!(Valid-Id $r.Name) -or ($r.Attributes -band [IO.FileAttributes]::ReparsePoint)){continue}
   if((Get-Field $r.FullName 'marker') -ne 'codex-router-v1.6' -or (Get-Field $r.FullName 'scope') -ne $scope){continue}
   $last=0L;if(![long]::TryParse((Get-Field $r.FullName 'last'),[ref]$last) -or ((&$epoch)-$last -ge 2592000)){continue}
   @{id=$r.Name;taskKey=(Get-Field $r.FullName 'key');status=(Get-Field $r.FullName 'status');backend=(Get-Field $r.FullName 'backend');last=$last}
  });Emit @{status='OK';sessions=$list};exit 0
 }
 if($TaskKey -cnotmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$'){Stop-Run 'BAD_TASK_KEY'}
 $resumeRequested=[bool]$TaskId
 if(!$TaskId){
  if($Action -ne 'Run'){Stop-Run 'TASK_ID_REQUIRED'}
  $TaskId='task-'+[Guid]::NewGuid().ToString('N')
 }
 $lock=Acquire $TaskId
 $record=Join-Path (Join-Path $state 'Records') $TaskId
 $data=Join-Path (Join-Path $state 'Sessions') $TaskId
 if($resumeRequested){
  if(!(Test-Path -LiteralPath $record) -or !(Test-Path -LiteralPath $data)){Stop-Run 'UNKNOWN_TASK'}
  Safe-Dir $record;Safe-Dir $data
  if((Get-Field $record 'marker') -ne 'codex-router-v1.6' -or (Get-Field $record 'scope') -ne $scope -or (Get-Field $record 'key') -cne $TaskKey){Stop-Run 'SCOPE_MISMATCH'}
  $last=0L;if(![long]::TryParse((Get-Field $record 'last'),[ref]$last) -or ((&$epoch)-$last -ge 2592000)){Stop-Run 'EXPIRED'}
 }else{
  Safe-Dir $record;Safe-Dir $data
  Put (Join-Path $record 'marker') 'codex-router-v1.6';Put (Join-Path $record 'scope') $scope;Put (Join-Path $record 'key') $TaskKey
  Put (Join-Path $record 'created') (&$epoch);Put (Join-Path $record 'last') (&$epoch);Put (Join-Path $record 'status') 'new'
 }
 if($Action -eq 'Retire'){Put (Join-Path $record 'status') 'retired';Emit @{status='RETIRED';taskId=$TaskId};exit 0}
 if($Action -eq 'Accept'){
  if((Get-Field $record 'status') -ne 'pending' -or !$SemanticChecked){Stop-Run 'ACCEPT_DENIED'}
  $outputCheck=Get-Field $record 'outputCheck'
  if($outputCheck -notin @('0','10')){Put (Join-Path $record 'status') 'retired';Stop-Run 'PRIVACY_BLOCK'}
  if($outputCheck -eq '10' -and !$ReviewApproved){Stop-Run 'REVIEW_REQUIRED'}
  if((Get-Field $record 'backend') -eq 'api' -and (Get-Field $record 'reusable') -eq 'yes'){
   $pending=Join-Path $data 'pending-history.json'
   Put (Join-Path $data 'history.json') ([IO.File]::ReadAllText($pending));Remove-Item -LiteralPath $pending
  }
  Put (Join-Path $record 'status') $(if((Get-Field $record 'reusable') -eq 'yes'){'ready'}else{'retired'})
  Emit @{status='ACCEPTED';taskId=$TaskId};exit 0
 }
 if($resumeRequested -and ((Get-Field $record 'status') -ne 'ready' -or (Get-Field $record 'mode') -ne $Mode)){Stop-Run 'SESSION_NOT_REUSABLE'}
 if($Mode -ne 'Text' -and !$WorkspaceAuthorized){Stop-Run 'WORKSPACE_AUTHORIZATION_REQUIRED'}
 if($Mode -ne 'Text' -and (Test-Path -LiteralPath (Join-Path $scope '.env'))){Stop-Run 'WORKSPACE_ENV_PRESENT'}
 if(!$PromptFile -or !(Test-Path -LiteralPath $PromptFile -PathType Leaf)){Stop-Run 'PROMPT_REQUIRED'}
 $snapshot=Join-Path $data ('prompt-snapshot-'+[guid]::NewGuid().ToString('N')+'.txt')
 $src=Get-Item -LiteralPath $PromptFile -Force
 if(($src.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $src.Length -gt 8388608){Stop-Run 'INPUT_UNSAFE'}
 Copy-Item -LiteralPath $src.FullName -Destination $snapshot
 $PromptFile=$snapshot
 foreach($inputPath in $InputFile){
  $inputItem=Get-Item -LiteralPath $inputPath -Force
  $prefix=$scope.TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar
  if(!$inputItem.FullName.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase) -or $inputItem.PSIsContainer -or ($inputItem.Attributes -band [IO.FileAttributes]::ReparsePoint)){Stop-Run 'INPUT_OUTSIDE_WORKSPACE'}
  for($parent=$inputItem.Directory;$null -ne $parent;$parent=$parent.Parent){if($parent.Attributes -band [IO.FileAttributes]::ReparsePoint){Stop-Run 'INPUT_UNSAFE'}}
 }
 $files=@($PromptFile)+@($InputFile)
 foreach($f in $files){if(!(Test-Path -LiteralPath $f -PathType Leaf)){Stop-Run 'INPUT_MISSING'}}
 if($Mode -eq 'Text' -and $InputFile.Count){Stop-Run 'TEXT_INPUT_MUST_BE_IN_PROMPT'}
 Check-Files $files $ReviewApproved
 $credential=Join-Path $HOME '.config\deepseek-routing\api-key'
 $script:key=$env:DEEPSEEK_API_KEY
 if(Test-Path -LiteralPath $credential -PathType Leaf){$script:key=[IO.File]::ReadAllText($credential).Trim()}
 if($script:key -notmatch '^sk-[A-Za-z0-9_-]{8,512}$'){Stop-Run 'AUTH_MISSING'}
 $backend=if($Mode -eq 'Text'){'api'}else{'dsh'}
 if($resumeRequested -and (Get-Field $record 'backend') -ne $backend){Stop-Run 'BACKEND_MISMATCH'}
$runStarted=$true
 Put (Join-Path $record 'status') 'running';Put (Join-Path $record 'last') (&$epoch);Put (Join-Path $record 'backend') $backend;Put (Join-Path $record 'mode') $Mode
 $beg=(&$epoch)
 if($backend -eq 'api'){$result=Api-Call $PromptFile $data $resumeRequested}
 else{
  $dsh=Get-Command dsh -ErrorAction SilentlyContinue|Select-Object -First 1
  $dshPath=if($dsh){$dsh.Source}else{Join-Path $env:LOCALAPPDATA 'Programs\DeepSeek Harness\resources\runtime\cli\bin\dsh.cmd'}
  if(!$dshPath -or !(Test-Path -LiteralPath $dshPath)){Stop-Run 'DSH_UNAVAILABLE'}
  $dshHome=Join-Path $data 'dsh';Safe-Dir $dshHome
  if(Test-Path -LiteralPath (Join-Path $dshHome '.env')){Stop-Run 'DSH_ENV_PRESENT'}
  $sid=if($resumeRequested){Get-Field $record 'session'}else{''}
  if($resumeRequested -and !$sid){Stop-Run 'HISTORY_MISSING'}
  if($resumeRequested){
   $logRoot=Join-Path $dshHome 'sessions'
   if(!(Test-Path -LiteralPath $logRoot -PathType Container)){Stop-Run 'HISTORY_MISSING'}
   $logs=@(Get-ChildItem -LiteralPath $logRoot -Filter '*.jsonl' -Recurse -File -Force)
   if(!$logs.Count){Stop-Run 'HISTORY_MISSING'}
   foreach($log in $logs){
    if($log.Attributes -band [IO.FileAttributes]::ReparsePoint){Stop-Run 'INVALID_HISTORY'}
    Check-Files @($log.FullName) $ReviewApproved
   }
  }
  $result=Dsh-Call $dshPath $scope $dshHome $PromptFile $sid
 }
 $out=Join-Path $data 'answer.txt';Put $out $result.answer
 $check=Check-Output $out
 Put (Join-Path $record 'outputCheck') $check
 Put (Join-Path $record 'session') $result.session
 Put (Join-Path $record 'last') (&$epoch)
 $reusable=($check -in @(0,10) -and $result.logsDisabled -and !$ephemeral)
 Put (Join-Path $record 'reusable') $(if($reusable){'yes'}else{'no'})
 Put (Join-Path $record 'status') 'pending'
 Put (Join-Path $record 'last-run') (@{backend=$backend;seconds=((&$epoch)-$beg);usage=$result.usage;outputCheck=$check;status='PENDING_REVIEW'}|ConvertTo-Json -Depth 8 -Compress)
 Emit @{status='PENDING_REVIEW';taskId=$TaskId;backend=$backend;resumed=$resumeRequested;ephemeral=$ephemeral;logsDisabled=$result.logsDisabled;outputCheck=$check;seconds=((&$epoch)-$beg);usage=$result.usage;answerFile=$out;reusable=$reusable}
 exit 0
}catch{
 $code=if($_.Exception.Message -match '^ROUTER:([A-Z_]+)$'){$Matches[1]}else{'LOCAL_ERROR'}
 if($runStarted -and $record -and $lock -and (Test-Path -LiteralPath $record) -and (Get-Field $record 'status') -eq 'running'){Put (Join-Path $record 'status') 'retired'}
 Emit @{status=$code;taskId=$TaskId;ephemeral=$ephemeral}
 exit 1
}finally{if($snapshot -and (Test-Path -LiteralPath $snapshot)){Remove-Item -LiteralPath $snapshot -Force -ErrorAction SilentlyContinue};Release $lock;Remove-Variable key -Scope Script -ErrorAction SilentlyContinue}
