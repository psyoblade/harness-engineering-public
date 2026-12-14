# sb-compile 의 plan 단계: raw(와 기존 KB 클론)에서 새로 생기거나 바뀐 파일을 찾는다. LLM 없음.
#   pwsh -NoProfile -File sb-plan.ps1 [-Legacy <분류,분류|all|none>] [-NoRaw] [-Limit <n>] [-Out <plan.tsv>] [-RawRoot <raw>] [-LegacyRoot <kb>]
# - raw: '_' 로 시작하는 폴더(_inbox, _original, _state, _schema)와 note/inbox, README.md 를 뺀 모든 .md.
# - 기존 KB: -LegacyRoot(없으면 SECOND_BRAIN_LEGACY_KB, second-brain.json 의 legacy_kb) 의 <분류>/*.md. -Legacy 로 분류를 고른다(기본 none).
# - raw _state/compile-state.json 의 해시와 비교한다. 상태가 없으면 NEW, 해시가 다르면 CHANGED. 같은 해시면 건너뛴다(pending 포함).
# - 출력(-Out 과 화면): "<NEW|CHANGED>\t<키>\t<sha256>\t<source_ref>\t<파일 전체 경로>" 한 줄에 한 건, 끝에 요약 한 줄.
#   키는 raw:<raw 상대 경로> 또는 legacy:<KB 상대 경로>. source_ref 는 raw 는 frontmatter 값, 기존 KB 는 legacy-kb:<상대 경로(.md 뺌)>.
[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Legacy = 'none',
    [switch]$NoRaw,
    [int]$Limit = 0,
    [string]$Out,
    [string]$RawRoot,
    [string]$LegacyRoot
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$cfg = Join-Path $HOME '.claude/second-brain.json'
$conf = if (Test-Path -LiteralPath $cfg) { Get-Content -LiteralPath $cfg -Raw | ConvertFrom-Json } else { $null }
function Get-Conf([string]$Name) { if ($conf -and $conf.PSObject.Properties[$Name]) { [string]$conf.$Name } else { '' } }
if (-not $RawRoot) { $RawRoot = if ($env:SECOND_BRAIN_RAW) { $env:SECOND_BRAIN_RAW } else { Get-Conf 'raw' } }
if (-not $RawRoot -or -not (Test-Path -LiteralPath $RawRoot)) { Write-Host 'raw 폴더를 찾지 못했다'; exit 2 }
$RawRoot = (Resolve-Path -LiteralPath $RawRoot).Path
$categories = @()
if ($Legacy -ne 'none') {
    if (-not $LegacyRoot) { $LegacyRoot = if ($env:SECOND_BRAIN_LEGACY_KB) { $env:SECOND_BRAIN_LEGACY_KB } else { Get-Conf 'legacy_kb' } }
    if (-not $LegacyRoot -or -not (Test-Path -LiteralPath $LegacyRoot)) { Write-Host '기존 KB 폴더를 찾지 못했다(SECOND_BRAIN_LEGACY_KB 또는 second-brain.json 의 legacy_kb)'; exit 2 }
    $LegacyRoot = (Resolve-Path -LiteralPath $LegacyRoot).Path
    $categories = if ($Legacy -eq 'all') { @(Get-ChildItem -LiteralPath $LegacyRoot -Directory | Where-Object { $_.Name -notmatch '^[._]' } | ForEach-Object Name) } else { @($Legacy -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
}

$statePath = Join-Path $RawRoot '_state/compile-state.json'
$files = @{}
if (Test-Path -LiteralPath $statePath) {
    $st = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
    if ($st.PSObject.Properties['files']) { foreach ($p in $st.files.PSObject.Properties) { $files[$p.Name] = $p.Value } }
}

function Get-Sha([string]$p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() }
function Get-Rel([string]$root, [string]$full) { [System.IO.Path]::GetRelativePath($root, $full) -replace '\\', '/' }

$items = [System.Collections.Generic.List[object]]::new()
if (-not $NoRaw) {
    foreach ($f in Get-ChildItem -LiteralPath $RawRoot -Recurse -File -Filter *.md) {
        $rel = Get-Rel $RawRoot $f.FullName
        if ($rel -match '^_' -or $rel -match '^note/inbox/' -or $rel -eq 'README.md' -or $rel -notmatch '/') { continue }
        $m = [regex]::Match([System.IO.File]::ReadAllText($f.FullName), '(?m)^source_ref:\s*(\S+)\s*$')
        $ref = if ($m.Success) { $m.Groups[1].Value } else { '' }
        $items.Add([pscustomobject]@{ Key = "raw:$rel"; Path = $f.FullName; Ref = $ref; Sort = $rel })
    }
}
foreach ($c in $categories) {
    $dir = Join-Path $LegacyRoot $c
    if (-not (Test-Path -LiteralPath $dir)) { Write-Host "기존 KB 에 없는 분류: $c"; exit 2 }
    foreach ($f in Get-ChildItem -LiteralPath $dir -File -Filter *.md) {
        $rel = Get-Rel $LegacyRoot $f.FullName
        $items.Add([pscustomobject]@{ Key = "legacy:$rel"; Path = $f.FullName; Ref = 'legacy-kb:' + ($rel -replace '\.md$', ''); Sort = $rel })
    }
}

$planLines = [System.Collections.Generic.List[string]]::new()
$new = 0; $changed = 0; $same = 0; $noRef = 0
foreach ($it in ($items | Sort-Object Key)) {
    $hash = Get-Sha $it.Path
    $kind = if (-not $files.ContainsKey($it.Key)) { 'NEW' } elseif ([string]$files[$it.Key].hash -ne $hash) { 'CHANGED' } else { '' }
    if (-not $kind) { $same++; continue }
    if (-not $it.Ref) { $noRef++; continue }   # source_ref 가 없는 raw 파일은 wiki 출처로 쓸 수 없다
    if ($Limit -gt 0 -and $planLines.Count -ge $Limit) { continue }
    if ($kind -eq 'NEW') { $new++ } else { $changed++ }
    $planLines.Add(("{0}`t{1}`t{2}`t{3}`t{4}" -f $kind, $it.Key, $hash, $it.Ref, $it.Path))
}
if ($Out) { [System.IO.File]::WriteAllText($Out, (($planLines -join "`n") + $(if ($planLines.Count) { "`n" } else { '' })), [System.Text.UTF8Encoding]::new($false)) }
$planLines | ForEach-Object { Write-Output $_ }
$total = $new + $changed
Write-Output ("PLAN candidates={0} new={1} changed={2} unchanged={3} no-source-ref={4} limited={5}" -f $total, $new, $changed, $same, $noRef, $(if ($Limit -gt 0) { $Limit } else { 'none' }))
