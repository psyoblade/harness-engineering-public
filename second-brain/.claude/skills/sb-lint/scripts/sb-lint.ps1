# second-brain wiki 를 결정적 규칙으로 검사한다(LLM 없음). pre-commit 과 sb-compile 의 check 단계가 쓴다.
#   pwsh -NoProfile -File sb-lint.ps1 [-WikiRoot <wiki>] [-Path <페이지.md> ...]
# - 기본은 wiki 전체(topics systems projects decisions lessons questions)와 index.md 를 본다. -Path 를 주면 그 페이지만 본다(index 검사 제외).
# - 출력: "ERROR <규칙> <wiki 상대 경로>[:<줄>] <설명>" / "WARN ..." 한 줄에 한 건, 마지막에 "errors=<n> warnings=<n>".
#   값(이름·URL 등)은 출력하지 않는다. ERROR 가 있으면 종료 코드 1.
# - 민감 패턴은 pick-your-brain 의 Mask.psm1(Test-Sensitive -ForWiki)로 본다. SB_MASK_MODULE 로 바꿀 수 있다.
# pwsh -File 은 배열을 넘기지 못하므로 남는 위치 인수를 Path 로 받는다.
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(ValueFromRemainingArguments)][string[]]$Path = @(),
    [string]$WikiRoot,
    [string]$RawSchemaDir
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$maskModule = if ($env:SB_MASK_MODULE) { $env:SB_MASK_MODULE } else { Join-Path $HOME '.claude/skills/pick-your-brain/scripts/Mask.psm1' }
if (-not (Test-Path -LiteralPath $maskModule)) { Write-Host "마스킹 모듈이 없다: install-claude-skill.bat pick-your-brain"; exit 2 }
Import-Module $maskModule -Force

if (-not $WikiRoot) { $WikiRoot = $env:SECOND_BRAIN_WIKI }
if (-not $WikiRoot) {
    $cfg = Join-Path $HOME '.claude/second-brain.json'
    if (Test-Path -LiteralPath $cfg) { $WikiRoot = [string](Get-Content -LiteralPath $cfg -Raw | ConvertFrom-Json).PSObject.Properties['wiki']?.Value }
}
if (-not $WikiRoot -or -not (Test-Path -LiteralPath (Join-Path $WikiRoot 'schema/types.md'))) { Write-Host 'wiki 를 찾지 못했다(SECOND_BRAIN_WIKI 또는 second-brain.json 의 wiki)'; exit 2 }
$WikiRoot = (Resolve-Path -LiteralPath $WikiRoot).Path

$typeOf = [ordered]@{ topics = 'topic'; systems = 'system'; projects = 'project'; decisions = 'decision'; lessons = 'lesson'; questions = 'question' }
$domains = @(foreach ($l in [System.IO.File]::ReadAllLines((Join-Path $WikiRoot 'schema/domains.md'))) { $m = [regex]::Match($l, '^\|\s*`([a-z0-9-]+)`\s*\|'); if ($m.Success) { $m.Groups[1].Value } })
$tags = @(foreach ($l in [System.IO.File]::ReadAllLines((Join-Path $WikiRoot 'schema/tags.md'))) {
        $m = [regex]::Match($l, '^\|[^|]*\|([^|]*)\|\s*$')
        if ($m.Success) { foreach ($t in [regex]::Matches($m.Groups[1].Value, '`([a-z0-9-]+)`')) { $t.Groups[1].Value } } })
$rules = if ($RawSchemaDir) { Import-MaskRules -SchemaDir $RawSchemaDir } else { Import-MaskRules }

$script:errors = 0; $script:warnings = 0
function Out-Finding([string]$Level, [string]$Rule, [string]$Rel, [int]$Line, [string]$Msg) {
    if ($Level -eq 'ERROR') { $script:errors++ } else { $script:warnings++ }
    $loc = if ($Line -gt 0) { "${Rel}:$Line" } else { $Rel }
    Write-Host "$Level $Rule $loc $Msg"
}
function Get-RelPath([string]$Full) { [System.IO.Path]::GetRelativePath($WikiRoot, $Full) -replace '\\', '/' }
function Read-List([string]$Value) {
    $v = $Value.Trim()
    if ($v -eq '' -or $v -eq '[]' -or $v -eq 'null') { return @() }
    if ($v -match '^\[(.*)\]$') { return @($Matches[1] -split ',' | ForEach-Object { $_.Trim().Trim('"', "'") } | Where-Object { $_ }) }
    return @($v.Trim('"', "'"))
}

$all = @(foreach ($d in $typeOf.Keys) { $dir = Join-Path $WikiRoot $d; if (Test-Path -LiteralPath $dir) { Get-ChildItem -LiteralPath $dir -Filter *.md -File | ForEach-Object { $_.FullName } } })
$targets = if ($Path.Count) { @($Path | ForEach-Object { (Resolve-Path -LiteralPath $_).Path }) } else { $all }

foreach ($full in $targets) {
    $rel = Get-RelPath $full
    $folder = ($rel -split '/')[0]
    if (-not $typeOf.Contains($folder) -or ($rel -split '/').Count -ne 2) { Out-Finding ERROR location $rel 0 'wiki 페이지 폴더(topics, systems, projects, decisions, lessons, questions) 바로 아래여야 한다'; continue }
    $name = [System.IO.Path]::GetFileNameWithoutExtension($full)
    $namePattern = if ($folder -eq 'decisions') { '^\d{4}-\d{2}-\d{2}_[a-z0-9]+(-[a-z0-9]+)*$' } else { '^[a-z0-9]+(-[a-z0-9]+)*$' }
    if ($name -notmatch $namePattern) { Out-Finding ERROR file-name $rel 0 $(if ($folder -eq 'decisions') { '<yyyy-MM-dd>_<english-kebab>.md 여야 한다' } else { '<english-kebab>.md 여야 한다' }) }

    $text = [System.IO.File]::ReadAllText($full) -replace "`r`n?", "`n"
    $fm = [regex]::Match($text, '\A---\n(.*?)\n---\n', 'Singleline')
    if (-not $fm.Success) { Out-Finding ERROR frontmatter $rel 1 'frontmatter(--- ... ---)가 없다'; continue }
    $fields = @{}
    foreach ($l in ($fm.Groups[1].Value -split "`n")) { $m = [regex]::Match($l, '^([a-z_]+):\s*(.*?)(\s+#.*)?\s*$'); if ($m.Success) { $fields[$m.Groups[1].Value] = $m.Groups[2].Value } }
    foreach ($req in 'type', 'title', 'domain', 'tags', 'status', 'updated', 'source_refs') {
        if (-not $fields.ContainsKey($req) -or -not $fields[$req]) { Out-Finding ERROR required-field $rel 0 "필수 필드 없음: $req" }
    }
    if ($fields['type'] -and $fields['type'] -ne $typeOf[$folder]) { Out-Finding ERROR type $rel 0 "type 은 폴더와 같은 $($typeOf[$folder]) 여야 한다" }
    if ($fields['domain'] -and $domains -notcontains $fields['domain']) { Out-Finding ERROR domain $rel 0 "schema/domains.md 에 없는 domain: $($fields['domain'])" }
    if ($fields['tags']) {
        $t = @(Read-List $fields['tags'])
        if ($t.Count -lt 1 -or $t.Count -gt 6) { Out-Finding ERROR tags $rel 0 "tags 는 1~6개(지금 $($t.Count))" }
        foreach ($x in $t) { if ($tags -notcontains $x) { Out-Finding ERROR tags $rel 0 "schema/tags.md 에 없는 tag: $x" } }
    }
    if ($fields['status'] -and $fields['status'] -notin 'draft', 'reviewed', 'superseded') { Out-Finding ERROR status $rel 0 'status 는 draft, reviewed, superseded 중 하나' }
    if ($fields['updated'] -and $fields['updated'] -notmatch '^\d{4}-\d{2}-\d{2}$') { Out-Finding ERROR updated $rel 0 'updated 는 yyyy-MM-dd' }
    elseif ($fields['updated'] -and $fields['status'] -eq 'reviewed' -and ([datetime]$fields['updated']) -lt (Get-Date).AddDays(-180)) { Out-Finding WARN stale $rel 0 '180일 넘게 갱신되지 않은 reviewed 페이지' }
    if ($fields['source_refs']) {
        $refs = @(Read-List $fields['source_refs'])
        if ($refs.Count -eq 0) { Out-Finding ERROR source-refs $rel 0 'source_refs 가 비었다' }
        foreach ($r in $refs) { if ($r -notmatch '^[a-z][a-z0-9-]*:\S+$') { Out-Finding ERROR source-refs $rel 0 'source_refs 는 <source>:<id> 형식' } }
    }

    # 관계 필드와 본문 상대 링크가 실제 페이지를 가리키는지
    foreach ($rf in 'related', 'part_of', 'depends_on', 'decided_in', 'supersedes') {
        if (-not $fields.ContainsKey($rf)) { continue }
        foreach ($target in @(Read-List $fields[$rf])) {
            if ($target -match '^[a-z]+://') { Out-Finding ERROR relation $rel 0 "$rf 에는 wiki 상대 경로만 쓴다"; continue }
            if (-not (Test-Path -LiteralPath (Join-Path $WikiRoot $target))) { Out-Finding ERROR broken-link $rel 0 "$rf 의 대상이 없다: $target" }
        }
    }
    $lines = $text -split "`n"
    for ($i = 0; $i -lt $lines.Count; $i++) {
        foreach ($lm in [regex]::Matches($lines[$i], '\]\(([^)#\s]+)(#[^)]*)?\)')) {
            $href = $lm.Groups[1].Value
            if ($href -match '^[a-z]+:') { continue }
            $resolved = [System.IO.Path]::GetFullPath((Join-Path (Split-Path $full) $href))
            if (-not (Test-Path -LiteralPath $resolved)) { Out-Finding ERROR broken-link $rel ($i + 1) "본문 링크 대상이 없다: $href" }
        }
    }
    $bodyLines = $lines.Count - ($fm.Groups[0].Value -split "`n").Count
    if ($bodyLines -gt 80) { Out-Finding WARN length $rel 0 "본문이 깁니다($bodyLines줄, 권장 60줄 이내)" }

    foreach ($f in @(Test-Sensitive -Text $text -Rules $rules -ForWiki)) { Out-Finding ERROR "sensitive:$($f.Rule)" $rel $f.Line '금지 패턴(값은 출력하지 않음)' }
}

# index.md: 모든 페이지가 한 번씩 올라 있고, 목록의 링크가 살아 있어야 한다(전체 검사일 때만)
if (-not $Path.Count) {
    $indexPath = Join-Path $WikiRoot 'index.md'
    if (-not (Test-Path -LiteralPath $indexPath)) { Out-Finding ERROR index index.md 0 'index.md 가 없다' }
    else {
        $index = [System.IO.File]::ReadAllText($indexPath)
        $listed = @([regex]::Matches($index, '\]\(([^)\s]+\.md)\)') | ForEach-Object { $_.Groups[1].Value })
        foreach ($full in $all) {
            $rel = Get-RelPath $full
            $n = @($listed | Where-Object { $_ -eq $rel }).Count
            if ($n -eq 0) { Out-Finding ERROR index $rel 0 'index.md 에 없는 페이지' }
            elseif ($n -gt 1) { Out-Finding WARN index $rel 0 'index.md 에 두 번 이상 있다' }
        }
        foreach ($l in $listed) { if (-not (Test-Path -LiteralPath (Join-Path $WikiRoot $l))) { Out-Finding ERROR index index.md 0 "index 의 링크 대상이 없다: $l" } }
    }
}

Write-Host ("errors={0} warnings={1}" -f $script:errors, $script:warnings)
if ($script:errors) { exit 1 }
