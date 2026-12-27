[CmdletBinding()]
param([string]$CodexHome=$(if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}),[switch]$Remove)
$ErrorActionPreference='Stop'
$name='CodexDeepSeekRouter-KeywordUpdate'
$updater=Join-Path ([IO.Path]::GetFullPath($CodexHome)) 'prompt-modules\deepseek\Update-Keywords.ps1'
$existing=Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue
if($existing -and $existing.Description -ne 'Codex DeepSeek Router managed keyword update'){throw 'Task name conflict; refusing to modify it.'}
if($Remove){if($existing){Unregister-ScheduledTask -TaskName $name -Confirm:$false};return}
if(!(Test-Path -LiteralPath $updater)){throw 'Installed updater not found.'}
$action=New-ScheduledTaskAction -Execute (Get-Process -Id $PID).Path -Argument ('-NoProfile -NonInteractive -File "'+$updater+'"')
$trigger=New-ScheduledTaskTrigger -Weekly -DaysOfWeek Sunday -At 3am
$principal=New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
$settings=New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Description 'Codex DeepSeek Router managed keyword update' -Force | Out-Null
Write-Output 'Weekly updater registered (Sunday 03:00 local time).'
