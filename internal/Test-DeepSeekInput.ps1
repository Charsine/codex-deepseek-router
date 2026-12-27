[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string[]]$InputFile,
    [string]$KeywordDir,
    [long]$MaxBytes = 8388608
)
$ErrorActionPreference = 'Stop'
try {
    # Resolve only after parameter binding (Windows PowerShell 5.1 -File).
    if (-not $PSBoundParameters.ContainsKey('KeywordDir')) {
        $scriptDir = $PSScriptRoot
        if ([string]::IsNullOrWhiteSpace($scriptDir) -and $MyInvocation.MyCommand.Path) {
            $scriptDir = [IO.Path]::GetDirectoryName($MyInvocation.MyCommand.Path)
        }
        if ([string]::IsNullOrWhiteSpace($scriptDir)) { throw 'Script directory unavailable.' }
        $KeywordDir = Join-Path $scriptDir 'Keywords'
    }
    if ([string]::IsNullOrWhiteSpace($KeywordDir)) { throw 'Keyword directory unavailable.' }
    $keywordItem = Get-Item -LiteralPath $KeywordDir -ErrorAction Stop
    if (-not $keywordItem.PSIsContainer -or $keywordItem.PSProvider.Name -ne 'FileSystem') { throw 'Invalid keyword directory.' }
    $KeywordDir = $keywordItem.FullName
    if (-not (Test-Path -LiteralPath (Join-Path $KeywordDir 'upstream-review.txt') -PathType Leaf)) { throw 'Required keyword list missing.' }
    function Read-TextStrict([string]$Path, [long]$Limit) {
        $f = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ($f.PSIsContainer -or $f.Length -gt $Limit) { throw 'Not a supported text input or size limit exceeded.' }
        $bytes = [IO.File]::ReadAllBytes($f.FullName)
        $offset = 0
        $enc = [Text.UTF8Encoding]::new($false, $true)
        if ($bytes.Length -ge 3 -and $bytes[0] -eq 239 -and $bytes[1] -eq 187 -and $bytes[2] -eq 191) { $offset=3 }
        elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 255 -and $bytes[1] -eq 254) { $offset=2; $enc=[Text.UnicodeEncoding]::new($false,$false,$true) }
        elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 254 -and $bytes[1] -eq 255) { $offset=2; $enc=[Text.UnicodeEncoding]::new($true,$false,$true) }
        $s=$enc.GetString($bytes,$offset,$bytes.Length-$offset)
        if ($s -match '[\x00-\x08\x0B\x0C\x0E-\x1F]') { throw 'Binary or unsupported control data.' }
        return $s.Normalize([Text.NormalizationForm]::FormKC)
    }
    function Read-Terms([string]$Path) {
        @( (Read-TextStrict $Path $MaxBytes) -split '\r?\n' | ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') } | Sort-Object -Unique )
    }
    $block = @(); $upstream=@(Read-Terms (Join-Path $KeywordDir 'upstream-review.txt'))
    if ($upstream.Count -lt 100) { throw 'Upstream review list missing or invalid.' }
    $review=@($upstream)
    foreach($name in @('block-terms.txt','local-block-terms.txt')){$p=Join-Path $KeywordDir $name;if(Test-Path -LiteralPath $p){$block+=@(Read-Terms $p)}}
    foreach($name in @('review-terms.txt','local-review-terms.txt')){$p=Join-Path $KeywordDir $name;if(Test-Path -LiteralPath $p){$review+=@(Read-Terms $p)}}
    $blockHits=0; $reviewHits=0
    foreach ($file in $InputFile) {
        $text=Read-TextStrict $file $MaxBytes
        foreach($term in $block){ if($text.IndexOf($term,[StringComparison]::OrdinalIgnoreCase) -ge 0){$blockHits++} }
        foreach($term in $review){ if($text.IndexOf($term,[StringComparison]::OrdinalIgnoreCase) -ge 0){$reviewHits++} }
    }
    if($blockHits -gt 0){Write-Output "BLOCK ($blockHits high-confidence matches)"; exit 20}
    if($reviewHits -gt 0){Write-Output "REVIEW ($reviewHits context-sensitive matches)"; exit 10}
    Write-Output 'CLEAR (lexical check only)'; exit 0
} catch { Write-Output 'ERROR (input or keyword check failed; do not delegate)'; exit 30 }
