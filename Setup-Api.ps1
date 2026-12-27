[CmdletBinding()]
param([switch]$Status)
$ErrorActionPreference='Stop'
$path=Join-Path $HOME '.config\deepseek-routing\api-key'
if($Status){Write-Output ('Process API variable: '+[bool]$env:DEEPSEEK_API_KEY);Write-Output ('Private credential exists: '+(Test-Path -LiteralPath $path));return}
$secure=Read-Host 'DeepSeek API Key (hidden)' -AsSecureString
$credential=[System.Net.NetworkCredential]::new('', $secure)
$key=$credential.Password.Trim()
try{
 if($key -notmatch '^sk-[A-Za-z0-9_-]{8,512}$'){throw 'Invalid key format; existing settings unchanged.'}
 $dir=Split-Path -Parent $path
 New-Item -ItemType Directory -Path $dir -Force|Out-Null
 if((Get-Item -LiteralPath $dir).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Credential directory is a reparse point.'}
 if((Test-Path -LiteralPath $path) -and ((Get-Item -LiteralPath $path).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Credential path is a reparse point.'}
 $tmp=Join-Path $dir ('api-key.tmp-'+[Guid]::NewGuid().ToString('N'))
 [IO.File]::WriteAllText($tmp,$key+"`n",[Text.UTF8Encoding]::new($false))
 if(Test-Path -LiteralPath $path){[IO.File]::Replace($tmp,$path,$null)}else{[IO.File]::Move($tmp,$path)}
 try{[Environment]::SetEnvironmentVariable('DEEPSEEK_API_KEY',$key,'User');Write-Output 'Windows user environment set; reopen apps.'}catch{Write-Output 'User environment write failed; per-call credential loading remains available.'}
 $env:DEEPSEEK_API_KEY=$key
 Write-Output 'Private local credential configured. No key printed.'
}finally{Remove-Variable key,credential,secure -ErrorAction SilentlyContinue}
