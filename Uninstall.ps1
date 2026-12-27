param([string]$CodexHome=$(if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}))
$ErrorActionPreference='Stop'
$target=Join-Path $CodexHome 'prompt-modules\deepseek'
$manager=Join-Path $target 'Manage-DeepSeekRules.ps1'
if(!(Test-Path -LiteralPath $manager)){Write-Output 'No installed routing manager found.';return}
& $manager -Action Uninstall -CodexHome $CodexHome
& (Join-Path $target 'Schedule-Keywords.ps1') -CodexHome $CodexHome -Remove
