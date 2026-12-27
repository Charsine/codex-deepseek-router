# Offline regression: run with powershell.exe 5.1 and pwsh 7.
param([string]$TempBase = [IO.Path]::GetTempPath())
$ErrorActionPreference = 'Stop'
$exe = (Get-Process -Id $PID).Path
$source = Join-Path (Split-Path -Parent $PSScriptRoot) 'internal'
$tempBase = (Get-Item -LiteralPath $TempBase -ErrorAction Stop).FullName.TrimEnd('\','/')
$temp = Join-Path $tempBase ('codex privacy test '+[guid]::NewGuid().ToString('N'))
$module = Join-Path $temp 'custom codex home\prompt-modules\deepseek'
$keywords = Join-Path $module 'Keywords'
$work = Join-Path $temp 'separate working directory'
$bin = Join-Path $temp 'mock bin'
$alternate = Join-Path $temp 'alternate keyword directory'
$utf8 = [Text.UTF8Encoding]::new($false)
$count = 0
function Assert($ok,$label){if(!$ok){throw "FAIL: $label"};$script:count++;Write-Host "PASS: $label"}
function Scan($file,$expected,$label,[string[]]$extra=@()){
    $out = & $exe -NoProfile -File $scanner -InputFile $file @extra
    $rc = $LASTEXITCODE
    $prefix = @{0='CLEAR';10='REVIEW';20='BLOCK';30='ERROR'}[$expected]
    Assert ($rc -eq $expected -and ($out -join ' ') -match "^$prefix\b") $label
}
function Route([string[]]$arguments){
    $out = & $exe -NoProfile -File $router @arguments
    $out | ConvertFrom-Json
}
function Run-Read($file,[string[]]$extra=@()){
    Route (@('-Action','Run','-Workspace',$work,'-TaskKey','privacy-regression','-Mode','Read','-PromptFile',$file,'-SemanticChecked','-WorkspaceAuthorized')+$extra)
}
function Accept-Read($id,[string[]]$extra=@()){
    Route (@('-Action','Accept','-Workspace',$work,'-TaskKey','privacy-regression','-TaskId',$id,'-SemanticChecked')+$extra)
}
function Marker-Count { if(Test-Path -LiteralPath $env:MOCK_DSH_MARKER){return @(Get-Content -LiteralPath $env:MOCK_DSH_MARKER).Count};return 0 }

try {
    foreach($dir in @($keywords,$work,$bin,$alternate)){[void][IO.Directory]::CreateDirectory($dir)}
    foreach($name in @('Test-DeepSeekInput.ps1','Invoke-DeepSeek.ps1')){Copy-Item -LiteralPath (Join-Path $source $name) -Destination $module}
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'mock-dsh.ps1') -Destination (Join-Path $bin 'dsh.ps1')
    $scanner=Join-Path $module 'Test-DeepSeekInput.ps1';$router=Join-Path $module 'Invoke-DeepSeek.ps1'
    $env:PATH="$bin;$env:PATH";$env:CODEX_HOME=Join-Path $temp 'custom codex home'
    $env:USERPROFILE=$temp;$env:HOME=$temp
    $env:DEEPSEEK_API_KEY='sk-fixture-not-real'
    $env:MOCK_DSH_MARKER=Join-Path $temp 'mock calls.txt'
    foreach($k in @($keywords,$alternate)){
        [IO.File]::WriteAllLines((Join-Path $k 'upstream-review.txt'),[string[]]@(1..130|ForEach-Object{"fixture-review-$_"}),$utf8)
        [IO.File]::WriteAllText((Join-Path $k 'local-block-terms.txt'),'fixture-block',$utf8)
    }
    [IO.File]::WriteAllText((Join-Path $alternate 'local-block-terms.txt'),'alternate-only-block',$utf8)
    $clear=Join-Path $work 'clear input.txt';$review=Join-Path $work 'review input.txt';$block=Join-Path $work 'block input.txt';$bad=Join-Path $work 'bad input.txt';$only=Join-Path $work 'alternate input.txt'
    [IO.File]::WriteAllText($clear,'ordinary fixture',$utf8)
    [IO.File]::WriteAllText($review,'fixture-review-123',$utf8)
    [IO.File]::WriteAllText($block,'fixture-block',$utf8)
    [IO.File]::WriteAllBytes($bad,[byte[]]@(0,1,2))
    [IO.File]::WriteAllText($only,'alternate-only-block',$utf8)
    Push-Location -LiteralPath $work
    try {
        Write-Host "PowerShell $($PSVersionTable.PSVersion)"
        foreach($case in @(@{file=$clear;code=0},@{file=$review;code=10},@{file=$block;code=20},@{file=$bad;code=30})){
            Scan $case.file $case.code "default path at different cwd, exit $($case.code)"
            Scan $case.file $case.code "explicit path with spaces, exit $($case.code)" @('-KeywordDir',$keywords)
        }
        Scan $only 20 'explicit alternate keyword directory (not default)' @('-KeywordDir',$alternate)
        Scan $clear 30 'nonexistent explicit keyword directory' @('-KeywordDir',(Join-Path $temp 'absent directory'))
        $upstream=Join-Path $keywords 'upstream-review.txt';$saved=Join-Path $keywords 'saved.txt'
        Move-Item -LiteralPath $upstream -Destination $saved
        try {
            Scan $clear 30 'missing mandatory list, default path'
            Scan $clear 30 'missing mandatory list, explicit path' @('-KeywordDir',$keywords)
            $r=Run-Read $clear @('-ReviewApproved')
            Assert ($r.status -eq 'PRIVACY_BLOCK' -and (Marker-Count) -eq 0) 'router input ERROR cannot be overridden; no DSH call'
        } finally {Move-Item -LiteralPath $saved -Destination $upstream}
        $r=Run-Read $review
        Assert ($r.status -eq 'REVIEW_REQUIRED' -and (Marker-Count) -eq 0) 'router input REVIEW requires approval; no DSH call'
        $r=Run-Read $block @('-ReviewApproved')
        Assert ($r.status -eq 'PRIVACY_BLOCK' -and (Marker-Count) -eq 0) 'router input BLOCK cannot be overridden; no DSH call'
        $r=Run-Read $bad @('-ReviewApproved')
        Assert ($r.status -eq 'PRIVACY_BLOCK' -and (Marker-Count) -eq 0) 'router invalid input ERROR cannot be overridden; no DSH call'
        $r=Run-Read $clear
        Assert ($r.status -eq 'PENDING_REVIEW' -and $r.outputCheck -eq 0 -and $r.reusable -and (Marker-Count) -gt 0) 'router CLEAR input and CLEAR output reach mock DSH'
        $r=Run-Read $review @('-ReviewApproved')
        Assert ($r.status -eq 'PENDING_REVIEW' -and $r.outputCheck -eq 0) 'router approved input REVIEW reaches mock DSH'
        $env:MOCK_DSH_ANSWER='fixture-review-123'
        $r=Run-Read $clear
        Assert ($r.status -eq 'PENDING_REVIEW' -and $r.outputCheck -eq 10) 'router output REVIEW is detected'
        $a=Accept-Read $r.taskId
        Assert ($a.status -eq 'REVIEW_REQUIRED') 'output REVIEW requires approval'
        $a=Accept-Read $r.taskId @('-ReviewApproved')
        Assert ($a.status -eq 'ACCEPTED') 'output REVIEW approved'
        $env:MOCK_DSH_ANSWER='fixture-block'
        $r=Run-Read $clear @('-ReviewApproved')
        Assert ($r.status -eq 'PENDING_REVIEW' -and $r.outputCheck -eq 20 -and !$r.reusable) 'router output BLOCK is detected and not reusable'
        $a=Accept-Read $r.taskId @('-ReviewApproved')
        Assert ($a.status -eq 'PRIVACY_BLOCK') 'output BLOCK cannot be overridden'
        $env:MOCK_DSH_OUTPUT_ERROR='1'
        $r=Run-Read $clear @('-ReviewApproved')
        Assert ($r.status -eq 'PENDING_REVIEW' -and $r.outputCheck -eq 30 -and !$r.reusable) 'router output ERROR is detected and not reusable'
        $a=Accept-Read $r.taskId @('-ReviewApproved')
        Assert ($a.status -eq 'PRIVACY_BLOCK') 'output ERROR cannot be overridden'
    } finally {Pop-Location}
    Write-Host "ALL $count PRIVACY REGRESSION CHECKS PASSED"
} finally {
    if((Split-Path -Parent $temp) -eq $tempBase -and (Split-Path -Leaf $temp) -match '^codex privacy test [0-9a-f]{32}$' -and (Test-Path -LiteralPath $temp)){
        Remove-Item -LiteralPath $temp -Recurse -Force
    }
}
