[CmdletBinding()]
param([switch]$Status)
$ErrorActionPreference='Stop'
$path=Join-Path $HOME '.config\deepseek-routing\api-key'
if($Status){Write-Output ('Process API variable: '+[bool]$env:DEEPSEEK_API_KEY);Write-Output ('Private credential exists: '+(Test-Path -LiteralPath $path));return}
function Test-Key([string]$Value){
    if($Value -notmatch '^sk-[A-Za-z0-9_-]{8,512}$'){return 'INVALID'}
    try{
        $r=Invoke-WebRequest -UseBasicParsing -Uri 'https://api.deepseek.com/models' -Headers @{Authorization="Bearer $Value"} -TimeoutSec 15 -MaximumRedirection 0
        if([int]$r.StatusCode -eq 200){return 'OK'}
    }catch{
        if($_.Exception.Response -and [int]$_.Exception.Response.StatusCode -in @(401,403)){return 'INVALID'}
    }
    return 'UNAVAILABLE'
}
$dir=Split-Path -Parent $path
if((Test-Path -LiteralPath $dir) -and ((Get-Item -LiteralPath $dir).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Credential directory is a reparse point.'}
if((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Credential path is a reparse point.'}
$candidates=@($env:DEEPSEEK_API_KEY,[Environment]::GetEnvironmentVariable('DEEPSEEK_API_KEY','User'))
if(Test-Path -LiteralPath $path){$candidates+=([IO.File]::ReadAllText($path).Trim())}
$key=$null; $uncertain=$false
foreach($candidate in ($candidates|Where-Object {$_}|Select-Object -Unique)){
    $result=Test-Key $candidate
    if($result -eq 'OK'){$key=$candidate;break}
    if($result -eq 'UNAVAILABLE'){$uncertain=$true}
}
if(!$key -and $uncertain){Write-Warning 'DeepSeek API unavailable; existing credentials retained. No replacement requested.';return}
if(!$key){
    $secure=Read-Host 'DeepSeek API Key (hidden)' -AsSecureString
    $key=[System.Net.NetworkCredential]::new('', $secure).Password.Trim()
    $result=Test-Key $key
    if($result -eq 'INVALID'){throw 'API key invalid or not authorized; existing credentials unchanged.'}
    if($result -eq 'UNAVAILABLE'){throw 'API could not be verified; existing credentials unchanged. Rerun when online.'}
}
try{
    New-Item -ItemType Directory -Path $dir -Force|Out-Null
    $tmp=Join-Path $dir ('api-key.tmp-'+[Guid]::NewGuid().ToString('N'))
    [IO.File]::WriteAllText($tmp,$key+"`n",[Text.UTF8Encoding]::new($false))
    if(Test-Path -LiteralPath $path){[IO.File]::Replace($tmp,$path,($tmp+'.bak'));Remove-Item -LiteralPath ($tmp+'.bak') -Force}else{[IO.File]::Move($tmp,$path)}
    try{[Environment]::SetEnvironmentVariable('DEEPSEEK_API_KEY',$key,'User');Write-Output 'Verified API key; user environment variable configured.'}catch{Write-Warning 'User environment write failed; per-call loading remains available.'}
    $env:DEEPSEEK_API_KEY=$key
}finally{Remove-Variable key,candidate,candidates,secure -ErrorAction SilentlyContinue}
 
