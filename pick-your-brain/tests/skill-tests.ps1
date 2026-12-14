# pick-your-brain 스크립트 테스트(resolve-paths.sh, dedup.sh, write-raw.ps1). 공백이 든 임시 raw 폴더와 합성 규칙만 쓴다.
#   pwsh -NoProfile -File pick-your-brain\tests\skill-tests.ps1
# Git Bash 가 필요하다(SKILL 이 Claude Code 의 Bash 도구, 곧 Git Bash 로 스크립트를 돌린다). PATH 의 bash 는 WSL 일 수 있어 git 위치에서 찾는다.
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$scripts = Join-Path $PSScriptRoot '..\.claude\skills\pick-your-brain\scripts'
$git = (Get-Command git -ErrorAction Stop).Source
$bash = @((Join-Path (Split-Path (Split-Path $git)) 'bin\bash.exe'), 'C:\Program Files\Git\bin\bash.exe') | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $bash) { throw 'Git Bash 를 찾지 못했다' }

$script:fail = 0; $script:pass = 0
function Assert-Equal($Name, $Expected, $Actual) {
    if ($Expected -ceq $Actual) { $script:pass++ } else {
        $script:fail++; Write-Host "FAIL $Name`n  expected: [$Expected]`n  actual:   [$Actual]"
    }
}
function ConvertTo-BashPath([string]$p) { (& $bash -c 'cygpath -u "$1"' _ $p).Trim() }

$raw = Join-Path ([System.IO.Path]::GetTempPath()) ("sb raw test " + [guid]::NewGuid().ToString('n').Substring(0, 8))
New-Item -ItemType Directory -Force -Path (Join-Path $raw '_schema'), (Join-Path $raw '_state') | Out-Null
Copy-Item (Join-Path $PSScriptRoot 'fixtures\schema\*') (Join-Path $raw '_schema')
Set-Content -LiteralPath (Join-Path $raw '_schema\raw-common.md') -Value '# raw 공통 규칙(테스트)' -Encoding utf8
$rawBash = ConvertTo-BashPath $raw
try {
    # ---- resolve-paths.sh ----
    $wiki = Join-Path $PSScriptRoot 'fixtures\wiki'
    $env:SECOND_BRAIN_WIKI = $wiki
    $env:SECOND_BRAIN_RAW = $raw
    $out = @(& $bash (Join-Path $scripts 'resolve-paths.sh'))
    Assert-Equal 'resolve: env path with spaces' "RAW=$rawBash" $out[0]
    $rawWin = ($out | Where-Object { $_ -like 'RAW_WIN=*' } | Select-Object -First 1) -replace '^RAW_WIN=', ''
    Assert-Equal 'resolve: windows raw path' (Get-Item -LiteralPath $raw).FullName (Get-Item -LiteralPath $rawWin).FullName
    Assert-Equal 'resolve: wiki path' ("WIKI=" + (ConvertTo-BashPath $wiki)) ($out | Where-Object { $_ -like 'WIKI=*' } | Select-Object -First 1)
    Assert-Equal 'resolve: windows wiki path' 1 @($out | Where-Object { $_ -like 'WIKI_WIN=*' }).Count
    $env:SECOND_BRAIN_RAW = (Join-Path $raw 'missing')
    & $bash (Join-Path $scripts 'resolve-paths.sh') 2>$null | Out-Null
    Assert-Equal 'resolve: missing folder fails' 1 $LASTEXITCODE
    Remove-Item Env:SECOND_BRAIN_RAW

    # ---- write-raw.ps1 ----
    $draft = Join-Path $raw 'draft.md'
    $body = @(
        '---', 'source: note', 'source_ref: note:2026-12-08_abcd1234', 'captured_at: 2026-12-08T10:00:00+09:00', 'title: 배포 순서 메모', 'status: raw', '---', '',
        '홍길동(Hong Gildong)(gildong)이 정리함. 싸이오블레이드 배포는 rc 먼저. 문서 https://wiki.example.corp/x 와 ABC-12 참고.'
    ) -join "`r`n"
    [System.IO.File]::WriteAllText($draft, $body, [System.Text.UTF8Encoding]::new($false))
    $w = Join-Path $scripts 'write-raw.ps1'
    $o1 = & pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-08_deploy-order.md' -Source note -SourceRef 'note:2026-12-08_abcd1234' -RawRoot $raw -People '홍길동(Hong Gildong)(gildong)'
    Assert-Equal 'write: exit 0' 0 $LASTEXITCODE
    Assert-Equal 'write: reports path' 'WROTE=note/processed/2026-12-08_deploy-order.md' (@($o1)[-1])
    $written = [System.IO.File]::ReadAllText((Join-Path $raw 'note/processed/2026-12-08_deploy-order.md'))
    Assert-Equal 'write: LF only' $false ($written.Contains("`r"))
    Assert-Equal 'write: masked flag added' $true ($written -match '(?m)^masked: true$')
    Assert-Equal 'write: masked body' $true ($written -cmatch '(?m)^gildong\([0-9a-f]{4}\)이 정리함\. <GAME_A> 배포는 rc 먼저\. 문서 <INTERNAL_URL> 와 <ISSUE> 참고\.$')
    Assert-Equal 'write: no original values' $false ($written -match '홍길동|Hong|싸이오블레이드|example\.corp|ABC-12')
    Assert-Equal 'write: people table saved' $true (Test-Path -LiteralPath (Join-Path $raw '_state/people.tsv'))
    $log = @([System.IO.File]::ReadAllLines((Join-Path $raw '_state/ingest.log')))
    Assert-Equal 'write: ingest.log line' "note`tnote:2026-12-08_abcd1234`twrite`tnote/processed/2026-12-08_deploy-order.md" (($log[-1] -split "`t", 2)[1])

    $o2 = & pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-08_deploy-order.md' -Source note -SourceRef 'note:2026-12-08_abcd1234' -RawRoot $raw
    Assert-Equal 'write: existing name gets -2' 'WROTE=note/processed/2026-12-08_deploy-order-2.md' (@($o2)[-1])

    [System.IO.File]::WriteAllText($draft, "---`nsource: note`nsource_ref: note:x`nstatus: raw`n---`nkey Ab3xK9mQ2pL7vN4rT8wZ1yC6dF5gH0jS2`n", [System.Text.UTF8Encoding]::new($false))
    $o3 = & pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-08_secret.md' -Source note -SourceRef 'note:x' -RawRoot $raw
    Assert-Equal 'write: recheck fail exits 2' 2 $LASTEXITCODE
    Assert-Equal 'write: recheck fail writes nothing' $false (Test-Path -LiteralPath (Join-Path $raw 'note/processed/2026-12-08_secret.md'))
    Assert-Equal 'write: fail output has no value' $false (($o3 -join "`n") -match 'Ab3xK9')

    & pwsh -NoProfile -File $w -Draft $draft -RelPath '../outside.md' -Source note -SourceRef 'note:x' -RawRoot $raw | Out-Null
    Assert-Equal 'write: rejects path outside raw' 3 $LASTEXITCODE
    & pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/a.md' -Source web -SourceRef 'note:x' -RawRoot $raw | Out-Null
    Assert-Equal 'write: rejects source mismatch' 3 $LASTEXITCODE

    # -Original: 원본은 지우지 않고 _original/<source>/<yyyy>/ 에 보관한다(raw 안이면 옮기고, 밖이면 복사)
    $inbox = Join-Path $raw 'note/inbox'
    New-Item -ItemType Directory -Force -Path $inbox | Out-Null
    $orig = Join-Path $inbox 'memo one.md'
    [System.IO.File]::WriteAllText($orig, "원본 메모 ABC-12`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText($draft, "---`nsource: note`nsource_ref: note:o1`nstatus: raw`n---`n원본 메모 ABC-12`n", [System.Text.UTF8Encoding]::new($false))
    $o6 = @(& pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-09_memo.md' -Source note -SourceRef 'note:o1' -RawRoot $raw -Original $orig)
    Assert-Equal 'original: exit 0' 0 $LASTEXITCODE
    Assert-Equal 'original: reports path' 'ORIGINAL=_original/note/2026/2026-12-09_memo.md' $o6[-1]
    Assert-Equal 'original: inbox file moved' $false (Test-Path -LiteralPath $orig)
    Assert-Equal 'original: kept unmasked' "원본 메모 ABC-12`n" ([System.IO.File]::ReadAllText((Join-Path $raw '_original/note/2026/2026-12-09_memo.md')))
    $log = @([System.IO.File]::ReadAllLines((Join-Path $raw '_state/ingest.log')))
    Assert-Equal 'original: ingest.log line' "note`tnote:o1`toriginal`t_original/note/2026/2026-12-09_memo.md" (($log[-1] -split "`t", 2)[1])
    $outside = Join-Path ([System.IO.Path]::GetTempPath()) ("pyb-orig-" + [guid]::NewGuid().ToString('N') + '.md')
    [System.IO.File]::WriteAllText($outside, "인수 메모`n", [System.Text.UTF8Encoding]::new($false))
    $o7 = @(& pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-09_memo.md' -Source note -SourceRef 'note:o1' -RawRoot $raw -Original $outside)
    Assert-Equal 'original: outside raw is copied with -2' 'ORIGINAL=_original/note/2026/2026-12-09_memo-2.md' $o7[-1]
    Assert-Equal 'original: outside file left in place' $true (Test-Path -LiteralPath $outside)
    Remove-Item -LiteralPath $outside
    & pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-09_again.md' -Source note -SourceRef 'note:o1' -RawRoot $raw -Original (Join-Path $raw '_original/note/2026/2026-12-09_memo.md') | Out-Null
    Assert-Equal 'original: rejects file already in _original/' 3 $LASTEXITCODE
    Assert-Equal 'original: rejected run writes nothing' $false (Test-Path -LiteralPath (Join-Path $raw 'note/processed/2026-12-09_again.md'))
    # 세션 기록(.jsonl)은 gzip 으로 압축해 보관한다. 다른 프로그램이 쓰는 중이어도 읽는다
    $jsonl = Join-Path ([System.IO.Path]::GetTempPath()) ("pyb-sess-" + [guid]::NewGuid().ToString('N') + '.jsonl')
    [System.IO.File]::WriteAllText($jsonl, "{`"a`":1}`n{`"b`":2}`n", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText($draft, "---`nsource: claude-session`nsource_ref: session:t1`nstatus: raw`n---`n본문`n", [System.Text.UTF8Encoding]::new($false))
    $holder = [System.IO.File]::Open($jsonl, [System.IO.FileMode]::Open, [System.IO.FileAccess]::ReadWrite, [System.IO.FileShare]::ReadWrite)
    try { $o8 = @(& pwsh -NoProfile -File $w -Draft $draft -RelPath 'claude-session/2026/2026-12-09_s.md' -Source claude-session -SourceRef 'session:t1' -RawRoot $raw -Original $jsonl) } finally { $holder.Dispose() }
    Assert-Equal 'original: jsonl gzipped' 'ORIGINAL=_original/claude-session/2026/2026-12-09_s.jsonl.gz' $o8[-1]
    $gzIn = [System.IO.Compression.GZipStream]::new([System.IO.File]::OpenRead((Join-Path $raw '_original/claude-session/2026/2026-12-09_s.jsonl.gz')), [System.IO.Compression.CompressionMode]::Decompress)
    $gzText = [System.IO.StreamReader]::new($gzIn).ReadToEnd(); $gzIn.Dispose()
    Assert-Equal 'original: gzip round-trips' "{`"a`":1}`n{`"b`":2}`n" $gzText
    Assert-Equal 'original: outside jsonl left in place' $true (Test-Path -LiteralPath $jsonl)
    Remove-Item -LiteralPath $jsonl
    [System.IO.File]::WriteAllText($draft, "---`nsource: note`nsource_ref: note:x`nstatus: raw`n---`n본문`n", [System.Text.UTF8Encoding]::new($false))
    & pwsh -NoProfile -File $w -Draft $draft -RelPath '_original/note/x.md' -Source note -SourceRef 'note:x' -RawRoot $raw | Out-Null
    Assert-Equal 'write: rejects _original RelPath' 3 $LASTEXITCODE

    # domain_hint, tags_hint 는 wiki schema 목록의 값만(SECOND_BRAIN_WIKI = fixtures/wiki)
    $hint = { param($d, $t) [System.IO.File]::WriteAllText($draft, "---`nsource: note`nsource_ref: note:h`ndomain_hint: $d`ntags_hint: [$t]`nstatus: raw`n---`n본문`n", [System.Text.UTF8Encoding]::new($false)) }
    & $hint 'ai-workflow' 'testing, schema'
    $o4 = & pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-08_hint-ok.md' -Source note -SourceRef 'note:h' -RawRoot $raw
    Assert-Equal 'hints: listed values pass' 'WROTE=note/processed/2026-12-08_hint-ok.md' (@($o4)[-1])
    & $hint 'ai-workflow' 'testing, nope'
    $o5 = & pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-08_hint-bad.md' -Source note -SourceRef 'note:h' -RawRoot $raw
    Assert-Equal 'hints: unknown tag exits 3' 3 $LASTEXITCODE
    Assert-Equal 'hints: names the bad tag' $true (($o5 -join ' ') -match 'tags_hint=nope')
    Assert-Equal 'hints: bad tag writes nothing' $false (Test-Path -LiteralPath (Join-Path $raw 'note/processed/2026-12-08_hint-bad.md'))
    & $hint 'nope-domain' 'testing'
    & pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-08_hint-bad.md' -Source note -SourceRef 'note:h' -RawRoot $raw | Out-Null
    Assert-Equal 'hints: unknown domain exits 3' 3 $LASTEXITCODE
    & $hint 'ai-workflow' 'claude-md'
    & pwsh -NoProfile -File $w -Draft $draft -RelPath 'note/processed/2026-12-08_hint-bad.md' -Source note -SourceRef 'note:h' -RawRoot $raw | Out-Null
    Assert-Equal 'hints: example outside table not allowed' 3 $LASTEXITCODE

    # ---- move-inbox.ps1: _inbox 파일을 <source>/<yyyy>/<날짜>.md 로 옮기고 inbox 를 지운다 ----
    $mv = Join-Path $scripts 'move-inbox.ps1'
    $tin = Join-Path $raw '_inbox/teams-digest'
    New-Item -ItemType Directory -Force -Path $tin | Out-Null
    $inboxBody = "---`nsource: teams-digest`nsource_ref: teams-digest:2026-12-08`ncaptured_at: 2026-12-08T10:26:23+09:00`nfetched_at: 2026-12-08T10:26:23+09:00`ntitle: Teams 다이제스트 2026-12-08`nmessages: 2`nmasked: true`nstatus: raw`n---`n`n## 14:10 gildong(3f9a)`n배포는 rc 먼저 <ISSUE>`n"
    $in1 = Join-Path $tin '2026-12-08_102623.md'
    [System.IO.File]::WriteAllText($in1, $inboxBody, [System.Text.UTF8Encoding]::new($false))
    $m1 = @(& pwsh -NoProfile -File $mv -InboxFile $in1 -RawRoot $raw -DomainHint ai-workflow -TagsHint 'testing, schema')
    Assert-Equal 'inbox: exit 0' 0 $LASTEXITCODE
    Assert-Equal 'inbox: written to source folder' $true ($m1 -contains 'WROTE=teams-digest/2026/2026-12-08.md')
    Assert-Equal 'inbox: consumed' 'CONSUMED=_inbox/teams-digest/2026-12-08_102623.md' $m1[-1]
    Assert-Equal 'inbox: inbox file removed' $false (Test-Path -LiteralPath $in1)
    $moved = [System.IO.File]::ReadAllText((Join-Path $raw 'teams-digest/2026/2026-12-08.md'))
    Assert-Equal 'inbox: hints added' $true ($moved -match '(?m)^domain_hint: ai-workflow\ntags_hint: \[testing, schema\]\nmasked: true\nstatus: raw$')
    Assert-Equal 'inbox: body unchanged' $true ($moved.EndsWith("## 14:10 gildong(3f9a)`n배포는 rc 먼저 <ISSUE>`n"))
    Assert-Equal 'inbox: one source_ref line' 1 ([regex]::Matches($moved, '(?m)^source_ref: teams-digest:2026-12-08$').Count)
    $in2 = Join-Path $tin '2026-12-08_132426.md'
    [System.IO.File]::WriteAllText($in2, $inboxBody, [System.Text.UTF8Encoding]::new($false))
    $m2 = @(& pwsh -NoProfile -File $mv -InboxFile $in2 -RawRoot $raw)
    Assert-Equal 'inbox: same date gets -2' $true ($m2 -contains 'WROTE=teams-digest/2026/2026-12-08-2.md')
    Assert-Equal 'inbox: -2 source_ref' $true ([System.IO.File]::ReadAllText((Join-Path $raw 'teams-digest/2026/2026-12-08-2.md')) -match '(?m)^source_ref: teams-digest:2026-12-08-2$')
    $in3 = Join-Path $tin '2026-12-09_070000.md'
    [System.IO.File]::WriteAllText($in3, $inboxBody, [System.Text.UTF8Encoding]::new($false))
    & pwsh -NoProfile -File $mv -InboxFile $in3 -RawRoot $raw -TagsHint 'nope' | Out-Null
    Assert-Equal 'inbox: bad hint exits 3' 3 $LASTEXITCODE
    Assert-Equal 'inbox: failed run keeps inbox file' $true (Test-Path -LiteralPath $in3)
    & pwsh -NoProfile -File $mv -InboxFile $draft -RawRoot $raw | Out-Null
    Assert-Equal 'inbox: rejects file outside _inbox' 3 $LASTEXITCODE
    $consumeLog = @([System.IO.File]::ReadAllLines((Join-Path $raw '_state/ingest.log')) | Where-Object { $_ -match "`tconsume`t" })
    Assert-Equal 'inbox: consume logged' 2 $consumeLog.Count

    # ---- write-raw.ps1 -Update: 같은 source_ref 파일을 그 자리에서 갱신한다(문서 단위 소스) ----
    $cdraft = Join-Path ([System.IO.Path]::GetTempPath()) "sb-update-$([guid]::NewGuid().ToString('N')).md"
    $cbody = { param($v) "---`nsource: confluence`nsource_ref: confluence:abc123def456`ncaptured_at: 2026-12-09T10:00:00+09:00`ntitle: 운영 문서`npage_version: $v`nstatus: raw`n---`n`n## 요지`n버전 $v 요약`n" }
    [System.IO.File]::WriteAllText($cdraft, (& $cbody 3), [System.Text.UTF8Encoding]::new($false))
    $u1 = @(& pwsh -NoProfile -File $w -Draft $cdraft -RelPath 'confluence/abc123def456.md' -Source confluence -SourceRef 'confluence:abc123def456' -RawRoot $raw -Update)
    Assert-Equal 'update: first write' $true ($u1 -contains 'WROTE=confluence/abc123def456.md')
    [System.IO.File]::WriteAllText($cdraft, (& $cbody 7), [System.Text.UTF8Encoding]::new($false))
    $u2 = @(& pwsh -NoProfile -File $w -Draft $cdraft -RelPath 'confluence/abc123def456.md' -Source confluence -SourceRef 'confluence:abc123def456' -RawRoot $raw -Update)
    Assert-Equal 'update: same path, no -2' $true ($u2 -contains 'WROTE=confluence/abc123def456.md' -and -not (Test-Path -LiteralPath (Join-Path $raw 'confluence/abc123def456-2.md')))
    Assert-Equal 'update: content replaced' $true ([System.IO.File]::ReadAllText((Join-Path $raw 'confluence/abc123def456.md')) -match '버전 7 요약')
    Assert-Equal 'update: logged' 1 @([System.IO.File]::ReadAllLines((Join-Path $raw '_state/ingest.log')) | Where-Object { $_ -match "`tconfluence:abc123def456`tupdate`t" }).Count
    [System.IO.File]::WriteAllText($cdraft, ((& $cbody 8) -replace 'abc123def456', 'ffffffffffff'), [System.Text.UTF8Encoding]::new($false))
    & pwsh -NoProfile -File $w -Draft $cdraft -RelPath 'confluence/abc123def456.md' -Source confluence -SourceRef 'confluence:ffffffffffff' -RawRoot $raw -Update | Out-Null
    Assert-Equal 'update: other source_ref refused' 3 $LASTEXITCODE
    [System.IO.File]::WriteAllText($cdraft, (& $cbody 9), [System.Text.UTF8Encoding]::new($false))
    $u3 = @(& pwsh -NoProfile -File $w -Draft $cdraft -RelPath 'confluence/abc123def456.md' -Source confluence -SourceRef 'confluence:abc123def456' -RawRoot $raw)
    Assert-Equal 'update: without -Update still adds -2' $true ($u3 -contains 'WROTE=confluence/abc123def456-2.md')
    Remove-Item -LiteralPath $cdraft

    # ---- drop-inbox.ps1: 남길 것 없는 _inbox 파일을 지우고 drop 을 기록한다 ----
    $dp = Join-Path $scripts 'drop-inbox.ps1'
    $min = Join-Path $raw '_inbox/mail'
    New-Item -ItemType Directory -Force -Path $min | Out-Null
    $mf = Join-Path $min '2026-12-06_abcdef123456.md'
    [System.IO.File]::WriteAllText($mf, "---`nsource: mail`nsource_ref: mail:abcdef123456`nstatus: raw`n---`n`n<INTERNAL_URL>`n", [System.Text.UTF8Encoding]::new($false))
    & pwsh -NoProfile -File $dp -InboxFile $mf -Reason 'whatever' -RawRoot $raw *> $null
    Assert-Equal 'drop: unknown reason rejected' $true ($LASTEXITCODE -ne 0 -and (Test-Path -LiteralPath $mf))
    & pwsh -NoProfile -File $dp -InboxFile $draft -Reason no-content -RawRoot $raw | Out-Null
    Assert-Equal 'drop: rejects file outside _inbox' 3 $LASTEXITCODE
    $dr = @(& pwsh -NoProfile -File $dp -InboxFile $mf -Reason no-content -RawRoot $raw)
    Assert-Equal 'drop: exit 0' 0 $LASTEXITCODE
    Assert-Equal 'drop: output' 'DROPPED=_inbox/mail/2026-12-06_abcdef123456.md' $dr[-1]
    Assert-Equal 'drop: file removed' $false (Test-Path -LiteralPath $mf)
    $dropLog = @([System.IO.File]::ReadAllLines((Join-Path $raw '_state/ingest.log')) | Where-Object { $_ -match "`tdrop`t" })
    Assert-Equal 'drop: logged with ref and reason' $true ($dropLog.Count -eq 1 -and $dropLog[0] -match "`tmail`tmail:abcdef123456`tdrop`t_inbox/mail/2026-12-06_abcdef123456\.md`tno-content$")
    Remove-Item Env:SECOND_BRAIN_WIKI

    # ---- dedup.sh ----
    $d = & $bash (Join-Path $scripts 'dedup.sh') $rawBash 'note:2026-12-08_abcd1234'
    Assert-Equal 'dedup: found exit 0' 0 $LASTEXITCODE
    Assert-Equal 'dedup: lists both files' 'DUP=note/processed/2026-12-08_deploy-order-2.md|DUP=note/processed/2026-12-08_deploy-order.md' (($d | Sort-Object) -join '|')
    & $bash (Join-Path $scripts 'dedup.sh') $rawBash 'note:none' | Out-Null
    Assert-Equal 'dedup: not found exit 1' 1 $LASTEXITCODE
} finally {
    Remove-Item -Recurse -Force -LiteralPath $raw
}

Write-Host ("pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail) { exit 1 }
