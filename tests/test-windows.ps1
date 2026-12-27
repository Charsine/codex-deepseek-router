# Offline test. Run in a separate pwsh process.
$ErrorActionPreference='Stop'
$repo=Split-Path -Parent $PSScriptRoot
$temp=Join-Path ([IO.Path]::GetTempPath()) ('codex-router-test-'+[guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temp)
Set-Variable HOME -Value $temp -Force -Scope Global
$env:DEEPSEEK_API_KEY='sk-fixture-not-real'
$codex=Join-Path $temp 'codex';$work=Join-Path $temp 'workspace';$other=Join-Path $temp 'other';$bin=Join-Path $temp 'bin'
foreach($p in @($codex,$work,$other,$bin)){[void][IO.Directory]::CreateDirectory($p)}
[IO.File]::WriteAllText((Join-Path $codex 'AGENTS.md'),'Unrelated user instructions')
$csv=Join-Path $temp 'fixture.csv'
[IO.File]::WriteAllLines($csv,(@('keyword,_sensitivewords,other')+@(1..130|ForEach-Object{"candidate$_,1,0"})))
& (Join-Path $repo 'Install.ps1') -CodexHome $codex -SkipApi -NoSchedule -InputCsv $csv
$root=Join-Path $codex 'prompt-modules\deepseek';$router=Join-Path $root 'Invoke-DeepSeek.ps1'
Copy-Item (Join-Path $PSScriptRoot 'mock-dsh.ps1') (Join-Path $bin 'dsh.ps1')
$env:PATH="$bin;$env:PATH"
$prompt=Join-Path $work 'prompt.txt';[IO.File]::WriteAllText($prompt,'ordinary test task')
function Assert($condition,$name){if(!$condition){throw "FAIL: $name"};Write-Host "PASS: $name"}
function Router([string[]]$arguments){$output=& (Get-Process -Id $PID).Path -NoProfile -File $router @arguments;return ($output|ConvertFrom-Json)}
$baseArgs=@('-Workspace',$work,'-TaskKey','fixture','-Mode','Read','-PromptFile',$prompt,'-SemanticChecked','-WorkspaceAuthorized')
$a=Router (@('-Action','Run')+$baseArgs)
Assert ($a.status -eq 'PENDING_REVIEW' -and $a.logsDisabled -and !$a.resumed) 'DSH new task, extra logs disabled'
Assert ([IO.File]::ReadAllText($a.answerFile) -eq 'Mock result') 'Final answer only'
$id=$a.taskId
$early=Router (@('-Action','Run','-TaskId',$id)+$baseArgs)
Assert ($early.status -eq 'SESSION_NOT_REUSABLE') 'Unreviewed session cannot resume'
$b=Router @('-Action','Accept','-Workspace',$work,'-TaskKey','fixture','-TaskId',$id,'-SemanticChecked')
Assert ($b.status -eq 'ACCEPTED') 'Accept reviewed task'
$cross=Router @('-Action','Run','-Workspace',$other,'-TaskKey','fixture','-TaskId',$id,'-Mode','Read','-PromptFile',$prompt,'-SemanticChecked','-WorkspaceAuthorized')
Assert ($cross.status -eq 'SCOPE_MISMATCH') 'Cross-workspace isolation'
$lock=Join-Path $root "State\Locks\$id";New-Item -ItemType Directory -Path $lock|Out-Null
$busy=Router (@('-Action','Run','-TaskId',$id)+$baseArgs)
Assert ($busy.status -eq 'BUSY') 'Concurrent lock'
Remove-Item -LiteralPath $lock
$c=Router (@('-Action','Run','-TaskId',$id)+$baseArgs)
Assert ($c.status -eq 'PENDING_REVIEW' -and $c.resumed -and $c.taskId -eq $id) 'Resume exact session'
[IO.File]::WriteAllText((Join-Path $root 'Keywords\local-block-terms.txt'),'blocked-fixture')
$bad=Join-Path $work 'bad.txt';[IO.File]::WriteAllText($bad,'blocked-fixture')
$blocked=Router @('-Action','Run','-Workspace',$work,'-TaskKey','blocked','-Mode','Text','-PromptFile',$bad,'-SemanticChecked')
Assert ($blocked.status -eq 'PRIVACY_BLOCK') 'Lexical privacy block'
$unauthorized=Router @('-Action','Run','-Workspace',$work,'-TaskKey','unauthorized','-Mode','Write','-PromptFile',$prompt,'-SemanticChecked')
Assert ($unauthorized.status -eq 'WORKSPACE_AUTHORIZATION_REQUIRED') 'Explicit workspace authorization'
$env:MOCK_DSH_LOG_ENABLED='1'
$needsConsent=Router (@('-Action','Run')+$baseArgs)
Assert ($needsConsent.status -eq 'LOG_CONSENT_REQUIRED') 'Log consent gate'
$consented=Router (@('-Action','Run','-AllowLogUploadOnce')+$baseArgs)
Assert ($consented.status -eq 'PENDING_REVIEW' -and !$consented.logsDisabled -and !$consented.reusable) 'Single-call consent cannot create reusable history'
Remove-Item Env:MOCK_DSH_LOG_ENABLED
$env:MOCK_DSH_REFUSE='1'
$refusal=Router (@('-Action','Run')+$baseArgs)
Assert ($refusal.status -eq 'REFUSED') 'Refusal immediately stops'
Remove-Item Env:MOCK_DSH_REFUSE
# Mock REST function in child process; never makes a network request.
$mock=Join-Path $PSScriptRoot 'mock-api.ps1'
$api=(& (Get-Process -Id $PID).Path -NoProfile -File $mock -Router $router -Workspace $work -PromptFile $prompt -TestHome $temp)|ConvertFrom-Json
Assert ($api.status -eq 'PENDING_REVIEW' -and $api.usage.total_tokens -eq 20 -and ([IO.File]::ReadAllText($api.answerFile) -match 'history count 1')) 'API first turn'
$null=Router @('-Action','Accept','-Workspace',$work,'-TaskKey','api-test','-TaskId',$api.taskId,'-SemanticChecked')
$api2=(& (Get-Process -Id $PID).Path -NoProfile -File $mock -Router $router -Workspace $work -PromptFile $prompt -TestHome $temp -TaskId $api.taskId)|ConvertFrom-Json
Assert ($api2.resumed -and ([IO.File]::ReadAllText($api2.answerFile) -match 'history count 3')) 'API accepted history only'
$last=Join-Path $root "State\Records\$id\last";[IO.File]::WriteAllText($last,([DateTimeOffset]::UtcNow.ToUnixTimeSeconds()-2592001).ToString())
$expired=Router (@('-Action','Run','-TaskId',$id)+$baseArgs)
Assert ($expired.status -eq 'EXPIRED') 'Expired session not restored'
$cleanup=Router @('-Action','Cleanup')
Assert ($cleanup.removed -ge 1 -and !(Test-Path (Join-Path $root "State\Sessions\$id"))) 'Cleanup removes expired owned state'
& (Join-Path $root 'Manage-DeepSeekRules.ps1') -Action Uninstall -CodexHome $codex
Assert (([IO.File]::ReadAllText((Join-Path $codex 'AGENTS.md'))).Trim() -eq 'Unrelated user instructions') 'Uninstall retains unrelated rules'
Assert (Test-Path (Join-Path $root "State\Sessions\$($api.taskId)")) 'Default rule uninstall preserves history'
$purge=Router @('-Action','Purge')
Assert ($purge.skipped -eq 0 -and !(Test-Path (Join-Path $root "State\Sessions\$($api.taskId)"))) 'Explicit purge removes router-owned state'
# Only delete the verified test directory we created.
if((Split-Path -Parent $temp) -eq [IO.Path]::GetTempPath().TrimEnd('\','/') -and (Split-Path -Leaf $temp) -match '^codex-router-test-[0-9a-f]{32}$'){Remove-Item -LiteralPath $temp -Recurse -Force}
Write-Host 'ALL WINDOWS MOCK TESTS PASSED'

