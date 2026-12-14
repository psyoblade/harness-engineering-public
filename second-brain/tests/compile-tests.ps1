# sb-lint, sb-plan, sb-state 스크립트 테스트. 공백이 든 임시 폴더와 합성 규칙(pick-your-brain 테스트 픽스처)만 쓴다.
#   pwsh -NoProfile -File second-brain\tests\compile-tests.ps1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$lint = Join-Path $repo 'second-brain\.claude\skills\sb-lint\scripts\sb-lint.ps1'
$plan = Join-Path $repo 'second-brain\.claude\skills\sb-compile\scripts\sb-plan.ps1'
$state = Join-Path $repo 'second-brain\.claude\skills\sb-compile\scripts\sb-state.ps1'
$fixtures = Join-Path $repo 'pick-your-brain\tests\fixtures'
$env:SB_MASK_MODULE = Join-Path $repo 'pick-your-brain\.claude\skills\pick-your-brain\scripts\Mask.psm1'

$script:fail = 0; $script:pass = 0
function Assert-Equal($Name, $Expected, $Actual) {
    if ($Expected -ceq $Actual) { $script:pass++ } else {
        $script:fail++; Write-Host "FAIL $Name`n  expected: [$Expected]`n  actual:   [$Actual]"
    }
}
$utf8 = [System.Text.UTF8Encoding]::new($false)
function Set-Text([string]$Path, [string]$Text) { New-Item -ItemType Directory -Force -Path (Split-Path $Path) | Out-Null; [System.IO.File]::WriteAllText($Path, $Text, $utf8) }

$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("sb compile " + [guid]::NewGuid().ToString('N'))
$wiki = Join-Path $tmp 'wiki'
$raw = Join-Path $tmp 'raw root'
$kb = Join-Path $tmp 'legacy kb'
try {
    # ---- 픽스처: wiki 골격, raw 규칙 ----
    Copy-Item -Recurse (Join-Path $fixtures 'wiki') $wiki
    Set-Text (Join-Path $wiki 'schema/types.md') "# 페이지 타입(테스트)`n"
    New-Item -ItemType Directory -Force -Path (Join-Path $raw '_schema') | Out-Null
    Copy-Item (Join-Path $fixtures 'schema\*') (Join-Path $raw '_schema')
    $schemaDir = Join-Path $raw '_schema'
    $env:SECOND_BRAIN_WIKI = $wiki
    $env:SECOND_BRAIN_RAW = $raw

    $page = { param($type, $title, $tags, $refs, $extra, $body) "---`ntype: $type`ntitle: $title`ndomain: ai-workflow`ntags: [$tags]`nstatus: draft`nupdated: 2026-12-09`nsource_refs: [$refs]`n$extra---`n`n$body`n" }
    Set-Text (Join-Path $wiki 'lessons/trust-but-verify.md') (& $page lesson '검증 레슨' 'testing' 'session:2026-12-09' "related: [decisions/2026-12-09_keep-originals.md]`n" "## 상황`n본문 [결정](../decisions/2026-12-09_keep-originals.md)")
    Set-Text (Join-Path $wiki 'decisions/2026-12-09_keep-originals.md') (& $page decision '원본 보관' 'testing, schema' 'legacy-kb:ai-workflow/x' '' '## 결론')
    Set-Text (Join-Path $wiki 'index.md') "# 목차`n`n## decisions`n- [원본 보관](decisions/2026-12-09_keep-originals.md) — ai-workflow · 요약`n`n## lessons`n- [검증 레슨](lessons/trust-but-verify.md) — ai-workflow · 요약`n"

    # ---- sb-lint ----
    $o = @(& pwsh -NoProfile -File $lint -RawSchemaDir $schemaDir)
    Assert-Equal 'lint: clean wiki exit 0' 0 $LASTEXITCODE
    Assert-Equal 'lint: clean summary' 'errors=0 warnings=0' $o[-1]
    # 원래 키의 #번호 는 값이고, 앞에 공백이 있는 # 만 주석이다
    Set-Text (Join-Path $wiki 'lessons/pr-ref.md') (& $page lesson 'PR 키' 'testing' 'bitbucket-pr:AB/repo#12, jira:AB-1' '' '본문').Replace('repo#12, jira:AB-1]', 'repo#12, jira:AB-1]  # 주석')
    $o = @(& pwsh -NoProfile -File $lint -RawSchemaDir $schemaDir (Join-Path $wiki 'lessons/pr-ref.md'))
    Assert-Equal 'lint: pr ref with #number' $false (($o -join "`n") -match 'source-refs')
    Remove-Item -LiteralPath (Join-Path $wiki 'lessons/pr-ref.md')

    Set-Text (Join-Path $wiki 'topics/Bad_Name.md') (& $page lesson '틀린 페이지' 'testing, nope' 'bad ref' "related: [topics/missing.md]`n" "## 요약`n서버 10.1.2.3 과 https://wiki.example.corp/x 참고 [링크](./gone.md)")
    $o = @(& pwsh -NoProfile -File $lint -RawSchemaDir $schemaDir)
    Assert-Equal 'lint: errors exit 1' 1 $LASTEXITCODE
    $txt = $o -join "`n"
    foreach ($rule in 'file-name', 'type', 'tags', 'source-refs', 'broken-link', 'index', 'sensitive:ip', 'sensitive:internal_url') {
        Assert-Equal "lint: reports $rule" $true ($txt -match "(?m)^ERROR $([regex]::Escape($rule)) topics/Bad_Name\.md")
    }
    Assert-Equal 'lint: never prints values' $false ($txt -match '10\.1\.2\.3|example\.corp')
    $o = @(& pwsh -NoProfile -File $lint -RawSchemaDir $schemaDir (Join-Path $wiki 'lessons/trust-but-verify.md'))
    Assert-Equal 'lint: single page ok' 0 $LASTEXITCODE
    Remove-Item -LiteralPath (Join-Path $wiki 'topics/Bad_Name.md')
    Set-Text (Join-Path $wiki 'topics/missing-frontmatter.md') "본문만 있다`n"
    $o = @(& pwsh -NoProfile -File $lint -RawSchemaDir $schemaDir (Join-Path $wiki 'topics/missing-frontmatter.md'))
    Assert-Equal 'lint: missing frontmatter' $true (($o -join "`n") -match '(?m)^ERROR frontmatter topics/missing-frontmatter\.md')
    Remove-Item -LiteralPath (Join-Path $wiki 'topics/missing-frontmatter.md')

    # ---- sb-plan ----
    Set-Text (Join-Path $raw 'claude-session/2026/2026-12-09_a.md') "---`nsource: claude-session`nsource_ref: session:abc`n---`n본문`n"
    Set-Text (Join-Path $raw 'web/2026/2026-12-09_b.md') "---`nsource: web`nsource_ref: web:example.org/b`n---`n본문`n"
    Set-Text (Join-Path $raw 'web/2026/2026-12-09_noref.md') "---`nsource: web`n---`n본문`n"
    Set-Text (Join-Path $raw '_inbox/teams-digest/2026-12-09_070000.md') "---`nsource_ref: teams-digest:2026-12-09`n---`n"
    Set-Text (Join-Path $raw '_original/note/2026/x.md') "source_ref: note:x`n"
    Set-Text (Join-Path $raw 'note/inbox/memo.md') "source_ref: note:y`n"
    Set-Text (Join-Path $raw 'README.md') "# raw`n"
    Set-Text (Join-Path $kb 'ai-workflow/2026-12-01_old.md') "---`ntitle: 예전`n---`n본문`n"
    Set-Text (Join-Path $kb 'platform/2026-12-01_other.md') "본문`n"
    $planFile = Join-Path $tmp 'plan.tsv'
    $o = @(& pwsh -NoProfile -File $plan -Legacy ai-workflow -LegacyRoot $kb -Out $planFile)
    Assert-Equal 'plan: exit 0' 0 $LASTEXITCODE
    Assert-Equal 'plan: summary' 'PLAN candidates=3 new=3 changed=0 unchanged=0 no-source-ref=1 limited=none' $o[-1]
    $keys = @($o | Select-Object -SkipLast 1 | ForEach-Object { ($_ -split "`t")[1] })
    Assert-Equal 'plan: keys (skips _inbox, _original, note/inbox, README, other categories)' 'legacy:ai-workflow/2026-12-01_old.md|raw:claude-session/2026/2026-12-09_a.md|raw:web/2026/2026-12-09_b.md' ($keys -join '|')
    Assert-Equal 'plan: legacy source_ref' 'legacy-kb:ai-workflow/2026-12-01_old' (($o[0] -split "`t")[3])
    Assert-Equal 'plan: raw source_ref' 'session:abc' (($o[1] -split "`t")[3])
    Assert-Equal 'plan: out file lines' 3 @([System.IO.File]::ReadAllLines($planFile)).Count
    $o = @(& pwsh -NoProfile -File $plan -Limit 1)
    Assert-Equal 'plan: limit' 'PLAN candidates=1 new=1 changed=0 unchanged=0 no-source-ref=1 limited=1' $o[-1]

    # ---- sb-state: Mark → plan 에서 빠지고, 바뀌면 CHANGED, Reject 면 다시 NEW ----
    $o = @(& pwsh -NoProfile -File $state -Mark -PlanFile $planFile -Branch compile/2026-12-09 -Commit 0000000)
    Assert-Equal 'state: mark' 'marked pending=3 branch=compile/2026-12-09' $o[-1]
    $o = @(& pwsh -NoProfile -File $plan -Legacy ai-workflow -LegacyRoot $kb)
    Assert-Equal 'plan: marked files skipped' 'PLAN candidates=0 new=0 changed=0 unchanged=3 no-source-ref=1 limited=none' $o[-1]
    Set-Text (Join-Path $raw 'web/2026/2026-12-09_b.md') "---`nsource: web`nsource_ref: web:example.org/b`n---`n고친 본문`n"
    $o = @(& pwsh -NoProfile -File $plan -Legacy ai-workflow -LegacyRoot $kb)
    Assert-Equal 'plan: changed file' $true ($o[0] -like "CHANGED`traw:web/2026/2026-12-09_b.md`t*")
    $o = @(& pwsh -NoProfile -File $state -Show)
    Assert-Equal 'state: show' 'files=3 pending=3' $o[0]
    $o = @(& pwsh -NoProfile -File $state -Open)
    Assert-Equal 'state: open branch' 'OPEN=compile/2026-12-09' $o[-1]
    $o = @(& pwsh -NoProfile -File $state -Reject -Branch compile/2026-12-09)
    Assert-Equal 'state: reject' $true ($o[-1] -like 'rejected=3 *')
    $o = @(& pwsh -NoProfile -File $plan -Legacy ai-workflow -LegacyRoot $kb)
    Assert-Equal 'plan: rejected become new again' 'PLAN candidates=3 new=3 changed=0 unchanged=0 no-source-ref=1 limited=none' $o[-1]

    # ---- sb-state -Sync: commit 이 원격 기본 브랜치에 들어가면 merged ----
    $origin = Join-Path $tmp 'origin.git'
    & git init -q --bare -b master $origin
    & git -C $wiki init -q -b master
    & git -C $wiki config core.autocrlf false
    & git -C $wiki -c user.name=t -c user.email=t@t commit -q --allow-empty -m init
    & git -C $wiki remote add origin $origin
    & git -C $wiki push -q -u origin master 2>$null
    & git -C $wiki checkout -q -b compile/2026-12-09
    & git -C $wiki -c user.name=t -c user.email=t@t commit -q --allow-empty -m compile
    & git -C $wiki push -q -u origin compile/2026-12-09 2>$null
    $sha = (& git -C $wiki rev-parse HEAD).Trim()
    & pwsh -NoProfile -File $state -Mark -PlanFile $planFile -Branch compile/2026-12-09 -Commit $sha | Out-Null
    $o = @(& pwsh -NoProfile -File $state -Sync)
    Assert-Equal 'sync: not merged yet' 'sync merged=0 still-pending=3 base=origin/master' $o[-1]
    & git -C $wiki checkout -q master
    & git -C $wiki -c user.name=t -c user.email=t@t merge -q --no-ff -m merge compile/2026-12-09
    & git -C $wiki push -q origin master 2>$null
    & git -C $wiki push -q origin --delete compile/2026-12-09 2>$null
    $o = @(& pwsh -NoProfile -File $state -Sync)
    Assert-Equal 'sync: merged after branch deleted' 'sync merged=3 still-pending=0 base=origin/master' $o[-1]
    $o = @(& pwsh -NoProfile -File $state -Show)
    Assert-Equal 'state: merged count' 'files=3 merged=3' $o[0]
    $o = @(& pwsh -NoProfile -File $state -Open)
    Assert-Equal 'state: no open branch after merge' 'OPEN=' $o[-1]

    # ---- sb-guard 훅(Write|Edit) ----
    $bash = Join-Path (Split-Path (Split-Path (Get-Command git).Source)) 'bin\bash.exe'
    $guard = Join-Path $repo 'second-brain\.claude\hooks\sb-guard.sh'
    function Invoke-Guard($Tool, $File, $Input2) {
        $ti = @{ file_path = $File } + $Input2
        $json = @{ tool_name = $Tool; tool_input = $ti } | ConvertTo-Json -Compress
        $err = $json | & $bash $guard 2>&1
        return [pscustomobject]@{ Code = $LASTEXITCODE; Err = ($err -join "`n") }
    }
    $r = Invoke-Guard Write 'C:\elsewhere\a.md' @{ content = 'https://wiki.example.corp/x' }
    Assert-Equal 'guard: outside path passes' 0 $r.Code
    $r = Invoke-Guard Write (Join-Path $raw 'web\2026\x.md') @{ content = 'hi' }
    Assert-Equal 'guard: raw source folder blocked' 2 $r.Code
    $r = Invoke-Guard Edit ((Join-Path $raw '_schema\masking.md').ToUpper()) @{ old_string = 'a'; new_string = 'b' }
    Assert-Equal 'guard: raw _schema allowed (case-insensitive)' 0 $r.Code
    $r = Invoke-Guard Write (Join-Path $wiki 'docs\notes.md') @{ content = 'https://wiki.example.corp/x' }
    Assert-Equal 'guard: wiki docs not checked' 0 $r.Code
    $r = Invoke-Guard Write (Join-Path $wiki 'topics\ok.md') @{ content = "## 요약`n깨끗한 내용" }
    Assert-Equal 'guard: clean page passes' 0 $r.Code
    $r = Invoke-Guard Write (Join-Path $wiki 'topics\bad.md') @{ content = "## 요약`n서버 10.1.2.3 참고" }
    Assert-Equal 'guard: ip blocked' 2 $r.Code
    Assert-Equal 'guard: names rule' $true ($r.Err -match 'ip\(줄 2\)')
    Assert-Equal 'guard: never prints value' $false ($r.Err -match '10\.1\.2\.3')
    $r = Invoke-Guard Edit (Join-Path $wiki 'index.md') @{ old_string = 'a'; new_string = 'see https://wiki.example.corp/x' }
    Assert-Equal 'guard: edit new_string checked' 2 $r.Code
    $r = Invoke-Guard Write (($wiki -replace '\\', '/') + '/lessons/x.md') @{ content = 'OneDrive 경로' }
    Assert-Equal 'guard: forward-slash path, raw path blocked' 2 $r.Code

    # ---- wiki pre-commit 훅: 스테이지된 내용만 sb-lint 로 검사 ----
    $env:SB_LINT = $lint
    & pwsh -NoProfile -File (Join-Path $repo 'second-brain\install-wiki-hooks.ps1') -WikiRoot $wiki | Out-Null
    Assert-Equal 'hook: installed' $true (Test-Path (Join-Path $wiki '.git\hooks\pre-commit'))
    & git -C $wiki add -A
    & git -C $wiki -c user.name=t -c user.email=t@t commit -q -m pages 2>$null | Out-Null
    Assert-Equal 'hook: clean commit passes' 0 $LASTEXITCODE
    Set-Text (Join-Path $wiki 'topics/leak.md') (& $page topic '누출' 'testing' 'session:2026-12-09' '' "## 요약`n서버 10.1.2.3")
    & git -C $wiki add topics/leak.md
    & git -C $wiki -c user.name=t -c user.email=t@t commit -q -m leak 2>$null | Out-Null
    Assert-Equal 'hook: sensitive page blocked' 1 $LASTEXITCODE
    & git -C $wiki reset -q topics/leak.md
    Add-Content -LiteralPath (Join-Path $wiki 'lessons/trust-but-verify.md') -Value '추가 줄'
    & git -C $wiki add lessons/trust-but-verify.md
    & git -C $wiki -c user.name=t -c user.email=t@t commit -q -m other 2>$null | Out-Null
    Assert-Equal 'hook: unstaged bad page ignored' 0 $LASTEXITCODE
} finally {
    Remove-Item Env:SB_LINT -ErrorAction SilentlyContinue
    Remove-Item Env:SECOND_BRAIN_WIKI, Env:SECOND_BRAIN_RAW, Env:SB_MASK_MODULE -ErrorAction SilentlyContinue
    Remove-Item -Recurse -Force -LiteralPath $tmp -ErrorAction SilentlyContinue
}

Write-Host ("pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail) { exit 1 }
