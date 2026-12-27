[CmdletBinding()]
param([string]$CodexHome=$(if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}),[switch]$PurgeHistory)
$ErrorActionPreference='Stop'
$target=Join-Path $CodexHome 'prompt-modules\deepseek'
$manager=Join-Path $target 'Manage-DeepSeekRules.ps1'
if(!(Test-Path -LiteralPath $manager)){Write-Output 'No installed routing manager found.';return}
& $manager -Action Uninstall -CodexHome $CodexHome
try{& (Join-Path $target 'Schedule-Keywords.ps1') -CodexHome $CodexHome -Remove}catch{Write-Warning 'Unable to remove scheduled task; inspect Task Scheduler.'}
if($PurgeHistory){
    $router=Join-Path $target 'Invoke-DeepSeek.ps1'
    if(Test-Path -LiteralPath $router){& (Get-Process -Id $PID).Path -NoProfile -File $router -Action Purge;if($LASTEXITCODE -ne 0){throw 'History purge incomplete.'}}
    else{Write-Warning 'No v1.6 history manager found.'}
}else{Write-Output 'History retained. No further automatic cleanup after successful task removal.'}

