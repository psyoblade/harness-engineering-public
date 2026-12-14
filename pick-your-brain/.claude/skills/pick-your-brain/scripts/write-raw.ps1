# 초안 파일 하나를 마스킹·재검사한 뒤 raw 에 쓰고 _state/ingest.log 에 한 줄을 덧붙인다.
#   pwsh -NoProfile -File write-raw.ps1 -Draft <초안.md> -RelPath claude-session/2026/2026-12-08_x.md -Source claude-session -SourceRef session:<id> [-People '이름1','이름2'] [-RawRoot <raw>] [-Original <원본>]
# - 마스킹: raw _schema/masking.md 정규식 → mask-terms.txt 용어 → -People 이름을 고정 가명(_state/people.tsv)으로.
# - 재검사에 걸리면 쓰지 않고 종료 코드 2. 출력은 규칙 이름·줄 번호·개수뿐이다(원래 값은 출력하지 않는다).
# - 같은 이름이 있으면 고치지 않고 -2, -3 을 붙인다. UTF-8(BOM 없음), LF 로 쓴다.
# - 성공하면 WROTE=<raw 상대 경로> 를 출력한다. 초안 파일은 지우지 않는다(호출자가 지운다).
# - -Original <파일>: 원본을 지우지 않고 _original/<source>/<yyyy>/<쓴 파일 이름(.md 뺌)><원본 확장자> 로 보관한다
#   (마스킹하지 않은 그대로. .jsonl 은 .jsonl.gz 로 압축). yyyy 는 쓴 파일 이름의 날짜다.
#   원본이 raw 안에 있으면 옮기고, 밖(임시 파일 등)이면 복사한다. 쓰기가 성공한 뒤에만 하고 ORIGINAL=<상대 경로> 를 출력한다.
#   _original/ 은 원본 보관용이라 LLM 과 sb-compile 이 읽지 않는다(raw _schema/raw-common.md 의 _original 계약).
# - -Consume <_inbox 파일>: 쓰기가 성공한 뒤 그 _inbox 파일을 지운다(내용은 방금 쓴 파일로 옮겨졌다). ingest.log 에 consume 줄을 남긴다.
# - -Update: 문서 단위 소스(confluence)용. RelPath 에 같은 source_ref 를 가진 파일이 있으면 -2 를 붙이지 않고 그 파일을 덮어쓴다(ingest.log 에 update).
#   있는 파일의 source_ref 가 다르면 덮어쓰지 않고 종료 코드 3.
# pwsh -File 은 배열을 넘기지 못하므로 남는 위치 인수를 People 로 받는다.
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory)][string]$Draft,
    [Parameter(Mandatory)][string]$RelPath,
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$SourceRef,
    [Parameter(ValueFromRemainingArguments)][string[]]$People = @(),
    [string]$RawRoot,
    [string]$WikiRoot,
    [string]$Original,
    [string]$Consume,
    [switch]$Update
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Mask.psm1') -Force

if (-not $RawRoot) { $RawRoot = Get-SecondBrainRawRoot }
$RelPath = $RelPath -replace '\\', '/'
if ($RelPath -match '(^|/)\.\.(/|$)' -or [System.IO.Path]::IsPathRooted($RelPath) -or $RelPath -match '^(_state|_schema|_inbox|_original)/' -or $RelPath -notmatch '\.md$') {
    Write-Host "RelPath 거부: raw 안의 상대 경로(.md)여야 하고 _state, _schema, _inbox, _original 에는 쓰지 않는다"
    exit 3
}
if ($Original) {
    if (-not (Test-Path -LiteralPath $Original -PathType Leaf)) { Write-Host "Original 파일이 없다"; exit 3 }
    $Original = (Resolve-Path -LiteralPath $Original).Path
    $origRel = [System.IO.Path]::GetRelativePath((Resolve-Path -LiteralPath $RawRoot).Path, $Original) -replace '\\', '/'
    if ($origRel -match '^(_state|_schema|_original)/') { Write-Host "Original 거부: _state, _schema, _original 안의 파일은 보관 대상이 아니다"; exit 3 }
}
if ($Consume) {
    if (-not (Test-Path -LiteralPath $Consume -PathType Leaf)) { Write-Host "Consume 파일이 없다"; exit 3 }
    $Consume = (Resolve-Path -LiteralPath $Consume).Path
    $consumeRel = [System.IO.Path]::GetRelativePath((Resolve-Path -LiteralPath $RawRoot).Path, $Consume) -replace '\\', '/'
    if ($consumeRel -notmatch '^_inbox/[^/]+/[^/]+\.md$') { Write-Host "Consume 거부: raw _inbox/<source>/ 안의 .md 파일만 된다"; exit 3 }
}
$People = @($People | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })

$text = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Draft)) -replace "`r`n?", "`n"
if ($text -notmatch "(?m)^source: $([regex]::Escape($Source))$" -or $text -notmatch "(?m)^source_ref: $([regex]::Escape($SourceRef))$") {
    Write-Host "초안 frontmatter 의 source, source_ref 가 인수와 다르다"
    exit 3
}

# domain_hint, tags_hint 는 wiki schema/domains.md, tags.md 의 값만 쓴다. wiki 를 찾지 못하면 알리고 검증을 건너뛴다
if (-not $WikiRoot) { $WikiRoot = $env:SECOND_BRAIN_WIKI }
if (-not $WikiRoot) {
    $cfg = Join-Path $HOME '.claude/second-brain.json'
    if (Test-Path -LiteralPath $cfg) { $WikiRoot = [string](Get-Content -LiteralPath $cfg -Raw | ConvertFrom-Json).PSObject.Properties['wiki']?.Value }
}
$domainsFile = if ($WikiRoot) { Join-Path $WikiRoot 'schema/domains.md' } else { '' }
$tagsFile = if ($WikiRoot) { Join-Path $WikiRoot 'schema/tags.md' } else { '' }
if ($domainsFile -and (Test-Path -LiteralPath $domainsFile) -and (Test-Path -LiteralPath $tagsFile)) {
    $domains = @(foreach ($l in [System.IO.File]::ReadAllLines($domainsFile)) { $m = [regex]::Match($l, '^\|\s*`([a-z0-9-]+)`\s*\|'); if ($m.Success) { $m.Groups[1].Value } })
    # 태그는 표의 마지막 칸에 든 `값`만 센다(표 밖 설명 문장의 예시는 빼려고)
    $tags = @(foreach ($l in [System.IO.File]::ReadAllLines($tagsFile)) {
            $m = [regex]::Match($l, '^\|[^|]*\|([^|]*)\|\s*$')
            if ($m.Success) { foreach ($t in [regex]::Matches($m.Groups[1].Value, '`([a-z0-9-]+)`')) { $t.Groups[1].Value } } })
    $bad = [System.Collections.Generic.List[string]]::new()
    $dm = [regex]::Match($text, '(?m)^domain_hint:\s*(\S.*?)\s*$')
    if ($dm.Success -and $domains -notcontains $dm.Groups[1].Value) { $bad.Add("domain_hint=$($dm.Groups[1].Value)") }
    $tm = [regex]::Match($text, '(?m)^tags_hint:\s*\[(.*)\]\s*$')
    if ($tm.Success) {
        foreach ($t in ($tm.Groups[1].Value -split ',')) { $t = $t.Trim().Trim('"', "'"); if ($t -and $tags -notcontains $t) { $bad.Add("tags_hint=$t") } }
    } elseif ($text -match '(?m)^tags_hint:\s*\S') { $bad.Add('tags_hint 형식([a, b])') }
    if ($bad.Count) {
        Write-Host ("wiki schema 에 없는 값: " + ($bad -join ' ') + " (쓰지 않음. 목록의 값으로 바꾸거나 빼고 다시 실행)")
        exit 3
    }
} else {
    Write-Host 'wiki schema 를 찾지 못했다: domain_hint, tags_hint 를 검증하지 않는다'
}

$rules = Import-MaskRules -SchemaDir (Join-Path $RawRoot '_schema')
$dir = New-PersonDirectory -Path (Join-Path $RawRoot '_state/people.tsv')
$r = Invoke-Mask -Text $text -Rules $rules -People $People -PersonDirectory $dir
$out = $r.Text
if ($out -notmatch '(?m)^masked: true$') { $out = $out -replace '(?m)^status: ', "masked: true`nstatus: " }
$findings = @(Test-Sensitive -Text $out -Rules $rules -People $People)

$summary = if ($r.Counts.Count) { ($r.Counts.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ' } else { 'none' }
Write-Host "masked: $summary"
if ($findings.Count) {
    Write-Host ("check-sensitive FAIL: " + (($findings | ForEach-Object { "$($_.Rule)@L$($_.Line)" }) -join ' ') + " (쓰지 않음)")
    exit 2
}

$target = Join-Path $RawRoot $RelPath
$action = 'write'
if ($Update -and (Test-Path -LiteralPath $target)) {
    $prev = [System.IO.File]::ReadAllText($target) -replace "`r`n?", "`n"
    if ($prev -notmatch "(?m)^source_ref: $([regex]::Escape($SourceRef))$") { Write-Host "Update 거부: 있는 파일의 source_ref 가 다르다(덮어쓰지 않음)"; exit 3 }
    $action = 'update'
} else {
    for ($i = 2; Test-Path -LiteralPath $target; $i++) { $target = Join-Path $RawRoot ($RelPath -replace '\.md$', "-$i.md") }
}
$written = [System.IO.Path]::GetRelativePath($RawRoot, $target) -replace '\\', '/'
New-Item -ItemType Directory -Force -Path (Split-Path $target) | Out-Null
$utf8 = [System.Text.UTF8Encoding]::new($false)
# 가명 표를 먼저 저장한다. 파일에 쓴 가명은 항상 표에서 찾을 수 있어야 한다
Save-PersonDirectory $dir
[System.IO.File]::WriteAllText($target, $out.TrimEnd("`n") + "`n", $utf8)

$kst = [System.TimeZoneInfo]::FindSystemTimeZoneById('Korea Standard Time')
$now = [System.TimeZoneInfo]::ConvertTime([DateTimeOffset]::Now, $kst).ToString('yyyy-MM-ddTHH:mm:sszzz')
$log = Join-Path $RawRoot '_state/ingest.log'
New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
[System.IO.File]::AppendAllText($log, ("{0}`t{1}`t{2}`t{3}`t{4}`n" -f $now, $Source, $SourceRef, $action, $written), $utf8)
Write-Host "check-sensitive PASS"
Write-Host "WROTE=$written"

if ($Original) {
    $base = (Split-Path $written -Leaf) -replace '\.md$', ''
    $ext = [System.IO.Path]::GetExtension($Original).ToLowerInvariant()
    $gzip = $ext -eq '.jsonl'
    if ($gzip) { $ext = '.jsonl.gz' }
    $year = if ($base -match '^(\d{4})-\d{2}-\d{2}') { $Matches[1] } else { (Get-Date).ToString('yyyy') }
    $origDir = Join-Path $RawRoot "_original/$Source/$year"
    $origTarget = Join-Path $origDir "$base$ext"
    for ($i = 2; Test-Path -LiteralPath $origTarget; $i++) { $origTarget = Join-Path $origDir "$base-$i$ext" }
    New-Item -ItemType Directory -Force -Path $origDir | Out-Null
    $insideRaw = -not ($origRel.StartsWith('..') -or [System.IO.Path]::IsPathRooted($origRel))
    if ($gzip) {
        # 세션 기록은 Claude Code 가 쓰고 있는 중이라 쓰기 공유를 허용해서 연다
        $in = [System.IO.File]::Open($Original, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $outFile = [System.IO.File]::Create($origTarget)
            try { $gz = [System.IO.Compression.GZipStream]::new($outFile, [System.IO.Compression.CompressionLevel]::Optimal); try { $in.CopyTo($gz) } finally { $gz.Dispose() } } finally { $outFile.Dispose() }
        } finally { $in.Dispose() }
        if ($insideRaw) { Remove-Item -LiteralPath $Original }
    } elseif ($insideRaw) { Move-Item -LiteralPath $Original -Destination $origTarget } else { Copy-Item -LiteralPath $Original -Destination $origTarget }
    $origWritten = [System.IO.Path]::GetRelativePath($RawRoot, $origTarget) -replace '\\', '/'
    [System.IO.File]::AppendAllText($log, ("{0}`t{1}`t{2}`toriginal`t{3}`n" -f $now, $Source, $SourceRef, $origWritten), $utf8)
    Write-Host "ORIGINAL=$origWritten"
}

if ($Consume) {
    Remove-Item -LiteralPath $Consume
    [System.IO.File]::AppendAllText($log, ("{0}`t{1}`t{2}`tconsume`t{3}`n" -f $now, $Source, $SourceRef, $consumeRel), $utf8)
    Write-Host "CONSUMED=$consumeRel"
}
