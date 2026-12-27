[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][ValidateSet('Install','Build','Uninstall')][string]$Action,
    [string]$CodexHome = $(if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $env:USERPROFILE '.codex'}),
    [switch]$Upgrade, [string]$InputCsv
)
$ErrorActionPreference='Stop'
$utf8=[Text.UTF8Encoding]::new($false)
$start='<!-- BEGIN DEEPSEEK ROUTING -->'
$end='<!-- END DEEPSEEK ROUTING -->'
$homePath=[IO.Path]::GetFullPath($CodexHome)
$agents=Join-Path $homePath 'AGENTS.md'
$override=Join-Path $homePath 'AGENTS.override.md'
$target=Join-Path $homePath 'prompt-modules\deepseek'
$pattern='(?s)'+[regex]::Escape($start)+'.*?'+[regex]::Escape($end)
function Get-Base([string]$Content) {
    $a=[regex]::Matches($Content,[regex]::Escape($start)).Count
    $b=[regex]::Matches($Content,[regex]::Escape($end)).Count
    if($a -ne $b -or $a -gt 1 -or ($a -eq 1 -and [regex]::Matches($Content,$pattern).Count -ne 1)){throw 'Malformed/duplicate managed markers; fix manually before proceeding.'}
    return [regex]::Replace($Content,$pattern,'').TrimEnd("`r","`n")
}
if($Action -ne 'Uninstall' -and (Test-Path -LiteralPath $override) -and (Get-Item -LiteralPath $override).Length -gt 0){throw 'Nonempty AGENTS.override.md takes precedence. Resolve it manually first.'}
$old=if(Test-Path -LiteralPath $agents){[IO.File]::ReadAllText($agents)}else{''}
$base=Get-Base $old
if($Action -eq 'Install'){
    $sourceFiles=@('Modules\00-routing.md','Modules\10-privacy.md','Modules\20-execution.md','Modules\30-session-management.md','Invoke-DeepSeek.ps1','invoke-deepseek.sh','router-json.awk','json-quote.awk','Maintenance.ps1','maintenance.sh','Test-DeepSeekInput.ps1','Manage-DeepSeekRules.ps1','Setup-Api.ps1','manage.sh','scan.sh','setup-api.sh','Update-Keywords.ps1','update-keywords.sh','Schedule-Keywords.ps1','schedule-keywords.sh','Install.ps1','install.sh','Uninstall.ps1','uninstall.sh')
    $sourceRoot=if((Split-Path -Leaf $PSScriptRoot) -eq 'internal'){Split-Path -Parent $PSScriptRoot}else{$PSScriptRoot}
    $backupRoot=Join-Path $target ('backups\'+[Guid]::NewGuid().ToString('N'))
    foreach($rel in $sourceFiles){
        $src=Join-Path $sourceRoot $rel; if(!(Test-Path -LiteralPath $src)){$src=Join-Path (Join-Path $sourceRoot 'internal') $rel}; $dest=Join-Path $target $rel
        if(-not(Test-Path -LiteralPath $src)){throw "Missing package file: $rel"}
        if((Test-Path -LiteralPath $dest) -and ((Get-FileHash -LiteralPath $src).Hash -ne (Get-FileHash -LiteralPath $dest).Hash) -and -not $Upgrade){throw "Existing file differs: $rel. Use -Upgrade to back up old modules and retain existing keywords."}
    }
    foreach($rel in $sourceFiles){
        $src=Join-Path $sourceRoot $rel; if(!(Test-Path -LiteralPath $src)){$src=Join-Path (Join-Path $sourceRoot 'internal') $rel}; $dest=Join-Path $target $rel
        if(-not(Test-Path -LiteralPath $dest)){New-Item -ItemType Directory -Path (Split-Path -Parent $dest) -Force|Out-Null; Copy-Item -LiteralPath $src -Destination $dest}
        elseif($Upgrade -and $rel -notlike 'Keywords\*' -and ((Get-FileHash -LiteralPath $src).Hash -ne (Get-FileHash -LiteralPath $dest).Hash)){$bak=Join-Path $backupRoot $rel;New-Item -ItemType Directory -Path (Split-Path -Parent $bak) -Force|Out-Null;Copy-Item -LiteralPath $dest -Destination $bak;Copy-Item -LiteralPath $src -Destination $dest -Force}
    }
}
if($Action -eq 'Install'){
    $updateArgs=@('-NoProfile','-File',(Join-Path $target 'Update-Keywords.ps1'),'-KeywordDir',(Join-Path $target 'Keywords'))
    if($InputCsv){$updateArgs+=@('-InputCsv',$InputCsv)}
    & (Get-Process -Id $PID).Path @updateArgs
    if($LASTEXITCODE -ne 0 -and -not(Test-Path -LiteralPath (Join-Path $target 'Keywords\upstream-review.txt'))){throw 'First keyword download failed; installation stopped before activating routing.'}
}
if($Action -eq 'Uninstall'){
    if(-not $old.Contains($start)){Write-Output 'No managed block found. Nothing changed.'; return}
    $new=$base; if($new){$new+="`r`n"}
} else {
    foreach($required in @('Modules\00-routing.md','Modules\10-privacy.md','Modules\20-execution.md','Modules\30-session-management.md','Invoke-DeepSeek.ps1','invoke-deepseek.sh','router-json.awk','json-quote.awk','Maintenance.ps1','maintenance.sh','Test-DeepSeekInput.ps1','Keywords\upstream-review.txt')){if(-not(Test-Path -LiteralPath (Join-Path $target $required))){throw "Missing installed file: $required"}}
    $modules=@(Get-ChildItem -LiteralPath (Join-Path $target 'Modules') -File -Filter '*.md' | Sort-Object Name)
    $parts=@(foreach($m in $modules){[IO.File]::ReadAllText($m.FullName).Trim()})
    $block=$start+"`r`n`r`n"+($parts -join "`r`n`r`n")+"`r`n`r`n"+$end+"`r`n"
    $new=if($base){$base+"`r`n`r`n"+$block}else{$block}
    if($utf8.GetByteCount($new) -gt 24576){throw 'Generated AGENTS.md exceeds conservative 24 KiB budget. Shorten modules or review the instruction size limit.'}
}
if($new -ceq $old){Write-Output 'No changes needed.'; return}
New-Item -ItemType Directory -Path $homePath -Force | Out-Null
if(Test-Path -LiteralPath $agents){$backup=$agents+'.bak-'+[DateTime]::Now.ToString('yyyyMMdd-HHmmss-fff')+'-'+[Guid]::NewGuid().ToString('N').Substring(0,6); Copy-Item -LiteralPath $agents -Destination $backup; Write-Output "Backup: $backup"}
[IO.File]::WriteAllText($agents,$new,$utf8)
Write-Output "Completed $Action : $agents"
if($Action -eq 'Uninstall'){Write-Output 'Modules retained for future use. No API or Harness settings changed.'}
