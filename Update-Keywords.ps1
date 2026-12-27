[CmdletBinding()]
param([string]$KeywordDir,[string]$InputCsv)
if(!$KeywordDir){$KeywordDir=if($PSScriptRoot -and (Test-Path -LiteralPath (Join-Path $PSScriptRoot 'Manage-DeepSeekRules.ps1'))){Join-Path $PSScriptRoot 'Keywords'}else{Join-Path $(if($env:CODEX_HOME){$env:CODEX_HOME}else{Join-Path $HOME '.codex'}) 'prompt-modules\deepseek\Keywords'}}
$ErrorActionPreference='Stop'
$source='https://raw.githubusercontent.com/jasonqng/chinese-keywords/master/csv/no-dummy-vars-for-categories-and-themes_only-sensitive-words.csv'
$utf8=[Text.UTF8Encoding]::new($false)
New-Item -ItemType Directory -Path $KeywordDir -Force|Out-Null
$temp=Join-Path $KeywordDir ('.download-'+[Guid]::NewGuid().ToString('N'))
$stage=Join-Path $KeywordDir ('.review-'+[Guid]::NewGuid().ToString('N'))
try{
 if($InputCsv){Copy-Item -LiteralPath $InputCsv -Destination $temp}else{Invoke-WebRequest -UseBasicParsing -Uri $source -OutFile $temp -TimeoutSec 90 -ErrorAction Stop}
 if((Get-Item -LiteralPath $temp).Length -gt 20971520){throw 'Upstream file exceeds size limit.'}
 $rows=@(Import-Csv -LiteralPath $temp -Encoding UTF8)
 if($rows.Count -lt 100 -or -not ($rows[0].PSObject.Properties.Name -contains 'keyword') -or -not ($rows[0].PSObject.Properties.Name -contains '_sensitivewords')){throw 'Invalid upstream CSV schema or too few rows.'}
 $set=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
 foreach($r in $rows){if($r._sensitivewords -ne '1'){continue};$t=([string]$r.keyword).Trim().Trim('"').Trim().Normalize([Text.NormalizationForm]::FormKC);if($t.Length -lt 2 -or $t.Length -gt 200 -or $t -match '^\d+$|^#|[\x00-\x1F]'){continue}; if($t -match '^[A-Za-z]{1,2}$'){continue};[void]$set.Add($t)}
 if($set.Count -lt 100 -or $set.Count -gt 50000){throw 'Invalid generated keyword count.'}
 [IO.File]::WriteAllLines($stage,[string[]]($set|Sort-Object),$utf8)
 $dest=Join-Path $KeywordDir 'upstream-review.txt'
 if(Test-Path -LiteralPath $dest){[IO.File]::Replace($stage,$dest,$temp)}else{[IO.File]::Move($stage,$dest)}
 Write-Output ("Keyword update succeeded: "+$set.Count+" terms (historical research candidates, review only).")
}catch{Write-Warning 'Keyword update failed; the previous valid list, if any, was retained. Do not delegate without a valid local list.';exit 1}
finally{foreach($p in @($temp,$stage)){if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -ErrorAction SilentlyContinue}}}
