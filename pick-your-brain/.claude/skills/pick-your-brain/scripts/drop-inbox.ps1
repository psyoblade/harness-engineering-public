# 남길 것이 없는 _inbox 파일 하나를 지우고 _state/ingest.log 에 drop 줄을 남긴다(요약형 소스용, 예: 메일).
#   pwsh -NoProfile -File drop-inbox.ps1 -InboxFile <raw/_inbox/<source>/<파일>.md> -Reason <no-content|excluded|duplicate> [-RawRoot <raw>]
# - no-content: 결정·합의·원인 분석 등 남길 내용이 없다. excluded: 제외 규칙(자격증명, 보안, 매출 등)에 걸려 뺄 것만 남았다.
#   duplicate: 같은 source_ref 가 이미 raw 에 있다.
# - 원본은 수집기가 이미 _original/<source>/ 에 두었으므로 지워도 다시 처리할 수 있다. 수집기의 seen 기록 때문에 다시 수집되지는 않는다.
# - 출력: DROPPED=<raw 상대 경로>. 종료 코드 3 = 인수 오류(파일이 없거나 _inbox 밖, frontmatter 없음).
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory)][string]$InboxFile,
    [Parameter(Mandatory)][ValidateSet('no-content', 'excluded', 'duplicate')][string]$Reason,
    [string]$RawRoot
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Mask.psm1') -Force
if (-not $RawRoot) { $RawRoot = Get-SecondBrainRawRoot }

if (-not (Test-Path -LiteralPath $InboxFile -PathType Leaf)) { Write-Host 'InboxFile 이 없다'; exit 3 }
$InboxFile = (Resolve-Path -LiteralPath $InboxFile).Path
$rel = [System.IO.Path]::GetRelativePath((Resolve-Path -LiteralPath $RawRoot).Path, $InboxFile) -replace '\\', '/'
$m = [regex]::Match($rel, '^_inbox/([a-z0-9-]+)/[^/]+\.md$')
if (-not $m.Success) { Write-Host '거부: raw _inbox/<source>/ 안의 .md 파일만 된다'; exit 3 }
$source = $m.Groups[1].Value

$text = [System.IO.File]::ReadAllText($InboxFile) -replace "`r`n?", "`n"
$fm = [regex]::Match($text, '\A---\n(.*?)\n---\n', 'Singleline')
if (-not $fm.Success) { Write-Host '거부: frontmatter 가 없다'; exit 3 }
$ref = [regex]::Match($fm.Groups[1].Value, '(?m)^source_ref: (\S+)$')
$sourceRef = if ($ref.Success) { $ref.Groups[1].Value } else { "${source}:unknown" }

$kst = [System.TimeZoneInfo]::FindSystemTimeZoneById('Korea Standard Time')
$now = [System.TimeZoneInfo]::ConvertTime([DateTimeOffset]::Now, $kst).ToString('yyyy-MM-ddTHH:mm:sszzz')
$log = Join-Path $RawRoot '_state/ingest.log'
New-Item -ItemType Directory -Force -Path (Split-Path $log) | Out-Null
[System.IO.File]::AppendAllText($log, ("{0}`t{1}`t{2}`tdrop`t{3}`t{4}`n" -f $now, $source, $sourceRef, $rel, $Reason), [System.Text.UTF8Encoding]::new($false))
Remove-Item -LiteralPath $InboxFile
Write-Host "DROPPED=$rel"
