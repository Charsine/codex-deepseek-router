[CmdletBinding()]
param([string]$CodexHome=$(if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}),[switch]$Upgrade,[switch]$NoSchedule,[string]$InputCsv)
$ErrorActionPreference='Stop'
& "$PSScriptRoot\Manage-DeepSeekRules.ps1" -Action Install -CodexHome $CodexHome -Upgrade:$Upgrade -InputCsv $InputCsv
if(!$NoSchedule){try{& "$PSScriptRoot\Schedule-Keywords.ps1" -CodexHome $CodexHome}catch{Write-Warning 'Weekly task could not be configured. Run the updater manually.'}}
Write-Output 'Restart Codex; configure API separately with Setup-Api.ps1 if needed.'
