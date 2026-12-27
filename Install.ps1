[CmdletBinding()]
param([string]$CodexHome=$(if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}),[switch]$Upgrade,[switch]$NoSchedule,[switch]$SkipApi,[string]$InputCsv)
$ErrorActionPreference='Stop'
$manager=$null
if($PSScriptRoot){
    foreach($rel in @('internal\Manage-DeepSeekRules.ps1','Manage-DeepSeekRules.ps1')){
        $candidate=Join-Path $PSScriptRoot $rel
        if(Test-Path -LiteralPath $candidate){$manager=$candidate;break}
    }
}
if(!$manager){
    $tmp=Join-Path ([IO.Path]::GetTempPath()) ('codex-ds-'+[guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    $zip=Join-Path $tmp 'source.zip'
    Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/Charsine/codex-deepseek-router/archive/refs/heads/main.zip' -OutFile $zip
    Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $tmp 'source')
    $roots=@(Get-ChildItem -LiteralPath (Join-Path $tmp 'source') -Directory)
    if($roots.Count -ne 1){throw 'Unexpected archive structure.'}
    $repo=$roots[0].FullName
    & (Join-Path $repo 'Install.ps1') @PSBoundParameters
    return
}
if(!(Get-Command dsh -ErrorAction SilentlyContinue)){
    $fallback=Join-Path $env:LOCALAPPDATA 'Programs\DeepSeek Harness\resources\runtime\cli\bin\dsh.cmd'
    if(!(Test-Path -LiteralPath $fallback)){Write-Warning 'DSH not found. Install DeepSeek Harness manually and enable its CLI; Text API or GPT can handle tasks until available.'}
}
& $manager -Action Install -CodexHome $CodexHome -Upgrade -InputCsv $InputCsv
$target=Join-Path $CodexHome 'prompt-modules\deepseek'
try{& (Get-Process -Id $PID).Path -NoProfile -File (Join-Path $target 'Invoke-DeepSeek.ps1') -Action Cleanup | Out-Null;if($LASTEXITCODE -ne 0){throw 'State initialization failed.'}}catch{Write-Warning 'Persistent state unavailable; use one-shot calls or GPT.'}
if(!$NoSchedule){try{& (Join-Path $target 'Schedule-Keywords.ps1') -CodexHome $CodexHome}catch{Write-Warning 'Weekly task could not be configured. Run the scheduling script manually.'}}
$credential=Join-Path $HOME '.config\deepseek-routing\api-key'
if(!$SkipApi){
    try{& (Join-Path $target 'Setup-Api.ps1')}catch{Write-Warning 'API setup incomplete. GPT takes over until credentials are configured.'}
}
Write-Output 'Installation complete. Restart Codex and open a new conversation.'
 
