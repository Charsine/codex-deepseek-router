param([string]$CodexHome=$(if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}))
$ErrorActionPreference='Stop'
& "$PSScriptRoot\Manage-DeepSeekRules.ps1" -Action Uninstall -CodexHome $CodexHome
& "$PSScriptRoot\Schedule-Keywords.ps1" -CodexHome $CodexHome -Remove
