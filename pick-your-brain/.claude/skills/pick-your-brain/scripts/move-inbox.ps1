# 수집기가 쓴 _inbox 파일(이미 마스킹됨) 하나를 소스 폴더로 옮긴다. 원문 소스(깊이 A)용이다.
#   pwsh -NoProfile -File move-inbox.ps1 -InboxFile <raw/_inbox/<source>/<yyyy-MM-dd>_<run>.md> [-DomainHint <domain>] [-TagsHint 'a,b'] [-RawRoot <raw>]
# - 대상: <source>/<yyyy>/<yyyy-MM-dd>.md. 이미 있으면 -2, -3 을 붙이고 source_ref 도 같은 접미사를 단다.
# - frontmatter 만 바꾼다: captured_at(지금), source_ref, domain_hint·tags_hint(주면). 본문은 그대로다.
# - 쓰기는 write-raw.ps1 에 맡긴다(마스킹 재적용·재검사·힌트 검증·ingest.log). 성공하면 -Consume 으로 _inbox 파일을 지운다.
#   종료 코드와 출력은 write-raw.ps1 의 것을 그대로 돌려준다(2 = 재검사 실패, 3 = 인수·힌트 오류). 실패하면 _inbox 파일은 남는다.
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory)][string]$InboxFile,
    [string]$DomainHint,
    [string]$TagsHint,
    [string]$RawRoot
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Mask.psm1') -Force
if (-not $RawRoot) { $RawRoot = Get-SecondBrainRawRoot }

if (-not (Test-Path -LiteralPath $InboxFile -PathType Leaf)) { Write-Host 'InboxFile 이 없다'; exit 3 }
$InboxFile = (Resolve-Path -LiteralPath $InboxFile).Path
$rel = [System.IO.Path]::GetRelativePath((Resolve-Path -LiteralPath $RawRoot).Path, $InboxFile) -replace '\\', '/'
$m = [regex]::Match($rel, '^_inbox/([a-z0-9-]+)/(\d{4})-(\d{2})-(\d{2})_[^/]+\.md$')
if (-not $m.Success) { Write-Host '거부: raw _inbox/<source>/<yyyy-MM-dd>_<run>.md 파일이어야 한다'; exit 3 }
$source = $m.Groups[1].Value
$year = $m.Groups[2].Value
$date = '{0}-{1}-{2}' -f $year, $m.Groups[3].Value, $m.Groups[4].Value

$text = [System.IO.File]::ReadAllText($InboxFile) -replace "`r`n?", "`n"
$fm = [regex]::Match($text, '\A---\n(.*?)\n---\n', 'Singleline')
if (-not $fm.Success) { Write-Host '거부: frontmatter 가 없다'; exit 3 }
if ($fm.Groups[1].Value -notmatch "(?m)^source: $([regex]::Escape($source))$") { Write-Host '거부: frontmatter source 가 폴더와 다르다'; exit 3 }

# 대상 이름과 source_ref 접미사를 함께 정한다
$suffix = ''
for ($i = 2; Test-Path -LiteralPath (Join-Path $RawRoot "$source/$year/$date$suffix.md"); $i++) { $suffix = "-$i" }
$relPath = "$source/$year/$date$suffix.md"
$sourceRef = "${source}:$date$suffix"

$kst = [System.TimeZoneInfo]::FindSystemTimeZoneById('Korea Standard Time')
$now = [System.TimeZoneInfo]::ConvertTime([DateTimeOffset]::Now, $kst).ToString('yyyy-MM-ddTHH:mm:sszzz')
$lines = [System.Collections.Generic.List[string]]::new()
foreach ($l in ($fm.Groups[1].Value -split "`n")) {
    if ($l -match '^(source_ref|captured_at|domain_hint|tags_hint):') { continue }
    if ($l -match '^source: ') { $lines.Add($l); $lines.Add("source_ref: $sourceRef"); $lines.Add("captured_at: $now"); continue }
    if ($l -match '^masked: ' -or $l -match '^status: ') {
        if ($DomainHint) { $lines.Add("domain_hint: $DomainHint"); $DomainHint = '' }
        if ($TagsHint) { $lines.Add('tags_hint: [' + (($TagsHint -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) -join ', ') + ']'); $TagsHint = '' }
    }
    $lines.Add($l)
}
$draftDir = Join-Path ([System.IO.Path]::GetTempPath()) ('pyb-inbox-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $draftDir | Out-Null
try {
    $draft = Join-Path $draftDir 'draft.md'
    [System.IO.File]::WriteAllText($draft, "---`n" + ($lines -join "`n") + "`n---`n" + $text.Substring($fm.Length), [System.Text.UTF8Encoding]::new($false))
    & pwsh -NoProfile -File (Join-Path $PSScriptRoot 'write-raw.ps1') -Draft $draft -RelPath $relPath -Source $source -SourceRef $sourceRef -RawRoot $RawRoot -Consume $InboxFile
    $code = $LASTEXITCODE
} finally {
    Remove-Item -Recurse -Force -LiteralPath $draftDir -ErrorAction SilentlyContinue
}
exit $code
