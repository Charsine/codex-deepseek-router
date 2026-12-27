$ErrorActionPreference='Continue'
& (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $PSScriptRoot 'Update-Keywords.ps1')
$update=$LASTEXITCODE
& (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $PSScriptRoot 'Invoke-DeepSeek.ps1') -Action Cleanup
$cleanup=$LASTEXITCODE
if($update -ne 0 -or $cleanup -ne 0){exit 1}
exit 0

