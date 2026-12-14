# Mask.psm1 단위 테스트. 합성 규칙(fixtures/schema)과 합성 문장만 쓴다.
#   pwsh -NoProfile -File pick-your-brain\tests\mask-tests.ps1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot '..\.claude\skills\pick-your-brain\scripts\Mask.psm1') -Force

$script:fail = 0; $script:pass = 0
function Assert-Equal($Name, $Expected, $Actual) {
    if ($Expected -ceq $Actual) { $script:pass++ } else {
        $script:fail++; Write-Host "FAIL $Name`n  expected: [$Expected]`n  actual:   [$Actual]"
    }
}
function Mask([string]$t, [string[]]$people = @()) { (Invoke-Mask -Text $t -Rules $rules -People $people).Text }

$rules = Import-MaskRules -SchemaDir (Join-Path $PSScriptRoot 'fixtures\schema')
Assert-Equal 'rule count' 11 $rules.Rules.Count
Assert-Equal 'exception count' 14 $rules.IssueKeyExceptions.Count
Assert-Equal 'term count' 6 $rules.Terms.Count
$order = @($rules.Terms.Term)
Assert-Equal 'terms longest first' $true ($order.IndexOf('싸이오블레이드M') -lt $order.IndexOf('싸이오블레이드'))
Assert-Equal 'ascii boundary rewrite' '(?:(?<=[A-Za-z0-9_])(?![A-Za-z0-9_])|(?<![A-Za-z0-9_])(?=[A-Za-z0-9_]))x\\b' (ConvertTo-AsciiWordBoundary '\bx\\b')

# ---- 치환해야 하는 것 ----
Assert-Equal 'internal url' '문서 <INTERNAL_URL> 참고' (Mask '문서 https://wiki.example.corp/display/X?pageId=1 참고')
Assert-Equal 'tenant url' '<INTERNAL_URL>' (Mask 'https://contoso.sharepoint.com/:fl:/r/x')
Assert-Equal 'email' '메일 <EMAIL>' (Mask '메일 someone@example.corp')
Assert-Equal 'internal host' '접속 <HOST> 확인' (Mask '접속 db01.dev.example.corp 확인')
Assert-Equal 'ip with port' 'zk <IP> 연결' (Mask 'zk 10.1.2.3:2181 연결')
Assert-Equal 'windows user' 'C:\Users\<ACCOUNT>\work' (Mask 'C:\Users\someone\work')
Assert-Equal 'issue key' '<ISSUE>에서 논의' (Mask 'ABC-1234에서 논의')
Assert-Equal 'ip followed by particle' '<IP>에서 실패' (Mask '10.1.2.3에서 실패')
Assert-Equal 'host followed by particle' '<HOST>로 이동' (Mask 'db01.example.corp로 이동')
Assert-Equal 'url followed by particle' '<INTERNAL_URL> 참고' (Mask 'https://wiki.example.corp/x 참고')
Assert-Equal 'amount korean' '예산 <AMOUNT> 확정' (Mask '예산 1.2억 확정')
Assert-Equal 'amount currency' '비용 <AMOUNT>' (Mask '비용 $30,000')
Assert-Equal 'term with particle' '<GAME_A>는 내일' (Mask '싸이오블레이드는 내일')
Assert-Equal 'term longest first' '<GAME_B> 출시' (Mask '싸이오블레이드M 출시')
Assert-Equal 'term with space' '<GAME_A> 서버' (Mask '싸이오  블레이드 서버')
Assert-Equal 'term case-insensitive' '<GAME_A> 팀' (Mask 'psb 팀')
Assert-Equal 'term empty replacement' '<PROJECT> 시즌' (Mask '블루스톰 시즌')
Assert-Equal 'term account' '계정 <ACCOUNT>' (Mask '계정 psb_admin')

# ---- 줄 삭제(자격증명) ----
Assert-Equal 'drop token line' "a`nb" (Mask "a`ntoken = abc123`nb")
Assert-Equal 'drop bearer line' "x" (Mask "x`nAuthorization: Bearer abcdefghijklmnop1234")
Assert-Equal 'drop private key line' "" (Mask "-----BEGIN RSA PRIVATE KEY-----")

# ---- 남겨야 하는 것 ----
$keep = 'acme-flow는 Spark·Kafka·Iceberg를 쓴다. UTF-8, SHA-256, PEP-440, JDK-8296000 확인. 셸 인자 $1, 작업일 2026-12-08, 버전 3.0.10. 새싸이오블레이드. PSBX'
Assert-Equal 'keep platform, oss, exceptions, dates' $keep (Mask $keep)

# ---- 사람 이름: 고정 가명 ----
Assert-Equal 'hint two tokens' 'HG' (Get-PersonHint '홍길동(Hong Gildong)')
Assert-Equal 'hint three tokens' 'PHN' (Get-PersonHint '박하늘(Park Ha Neul)(someone01)')
Assert-Equal 'hint none' '' (Get-PersonHint '이영희')
Assert-Equal 'variants drop account id' '박하늘(Park Ha Neul)(someone01),박하늘,Park Ha Neul' ((Get-PersonVariants '박하늘(Park Ha Neul)(someone01)') -join ',')

Assert-Equal 'account id from last paren' 'someone01' (Get-PersonAccountId '박하늘(Park Ha Neul)(someone01)')
Assert-Equal 'no account id' '' (Get-PersonAccountId '홍길동(Hong Gildong)')

$dir = New-PersonDirectory -Salt 't1'
$people = @('홍길동', '김철수(Kim Cheolsu)', '홍길동(Hong Gildong)(gildong)', '박하늘(Park Ha Neul)(someone01)', '이영희')
$r = Invoke-Mask -Text "@김철수 확인 부탁. Hong Gildong이 정리함. 홍길동의 메모. 박하늘 의견. 이영희 참고. someone01 저장소" -Rules $rules -People $people -PersonDirectory $dir
$hg = $r.PersonMap['홍길동(Hong Gildong)(gildong)']; $kc = $r.PersonMap['김철수(Kim Cheolsu)']; $ly = $r.PersonMap['이영희']; $ps = $r.PersonMap['박하늘(Park Ha Neul)(someone01)']
Assert-Equal 'pseudonym is id(hash4) when id exists' $true ($hg -cmatch '^gildong\([0-9a-f]{4}\)$' -and $ps -cmatch '^someone01\([0-9a-f]{4}\)$')
Assert-Equal 'pseudonym has english hint without id' $true ($kc -cmatch '^<KC_[0-9a-f]{4}>$')
Assert-Equal 'pseudonym without english or id' $true ($ly -cmatch '^<사람_[0-9a-f]{4}>$')
Assert-Equal 'korean-only mention joins id pseudonym' $hg $r.PersonMap['홍길동']
Assert-Equal 'text uses fixed pseudonyms, keeps bare id' "@${kc} 확인 부탁. ${hg}이 정리함. ${hg}의 메모. ${ps} 의견. ${ly} 참고. someone01 저장소" $r.Text
Assert-Equal 'full display name replaced as one' "${ps} 작성" (Invoke-Mask -Text '박하늘(Park Ha Neul)(someone01) 작성' -Rules $rules -People @('박하늘(Park Ha Neul)(someone01)') -PersonDirectory $dir).Text

$again = Invoke-Mask -Text 'Kim Cheolsu' -Rules $rules -People @('Kim Cheolsu') -PersonDirectory (New-PersonDirectory -Salt 't1')
Assert-Equal 'same salt, same pseudonym across files' $kc $again.Text
$other = Invoke-Mask -Text 'Kim Cheolsu' -Rules $rules -People @('Kim Cheolsu') -PersonDirectory (New-PersonDirectory -Salt 't2')
Assert-Equal 'different salt, different hash' $false ($other.Text -eq $kc)
Assert-Equal 'recheck clean with pseudonyms' 0 @(Test-Sensitive -Text $r.Text -Rules $rules -People $people).Count

# 표 저장과 다시 읽기
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("sb-people-" + [guid]::NewGuid().ToString('n'))
$tsv = Join-Path $tmp 'people.tsv'
$d1 = New-PersonDirectory -Path $tsv
$p1 = Resolve-PersonPseudonym -Directory $d1 -Name '홍길동(Hong Gildong)'
Save-PersonDirectory $d1
Assert-Equal 'salt file created' $true (Test-Path (Join-Path $tmp 'people.salt'))
$d2 = New-PersonDirectory -Path $tsv
Assert-Equal 'reload keeps pseudonym' $p1 (Resolve-PersonPseudonym -Directory $d2 -Name '홍길동')
Assert-Equal 'reload not dirty for known name' $false $d2.Dirty
Remove-Item -Recurse -Force $tmp

# ---- 개수 보고 ----
$c = (Invoke-Mask -Text 'ABC-1 DEF-2 UTF-8 10.0.0.1' -Rules $rules).Counts
Assert-Equal 'counts issue_key' 2 $c['issue_key']
Assert-Equal 'counts ip' 1 $c['ip']

# ---- 재검사 ----
$masked = Mask "문서 https://wiki.example.corp/x ABC-12 C:\Users\someone 1.2억 싸이오블레이드 홍길동" @('홍길동')
Assert-Equal 'recheck clean after mask (idempotent placeholders)' 0 @(Test-Sensitive -Text $masked -Rules $rules -People @('홍길동')).Count
$dirty = "ok`nABC-12 남음`n홍길동 남음`nkey Ab3xK9mQ2pL7vN4rT8wZ1yC6dF5gH0jS2"
$f = @(Test-Sensitive -Text $dirty -Rules $rules -People @('홍길동'))
Assert-Equal 'recheck finds issue' 'issue_key@2' (($f | Where-Object Rule -eq 'issue_key' | ForEach-Object { "$($_.Rule)@$($_.Line)" }) -join ',')
Assert-Equal 'recheck finds person' 'person@3' (($f | Where-Object Rule -eq 'person' | ForEach-Object { "$($_.Rule)@$($_.Line)" }) -join ',')
Assert-Equal 'recheck finds high entropy' 'high_entropy@4' (($f | Where-Object Rule -eq 'high_entropy' | ForEach-Object { "$($_.Rule)@$($_.Line)" }) -join ',')
$pathLine = 'branch feature/ABC-1234-AddDeltaSinkWriter2Retry and docs/XYZ-77/Design2Review_Final' # 이슈 키가 든 경로
Assert-Equal 'recheck ignores issue-key paths' 0 @(Test-Sensitive -Text $pathLine -Rules $rules -People @() | Where-Object Rule -eq 'high_entropy').Count
Assert-Equal 'recheck still finds token next to issue key' 1 @(Test-Sensitive -Text 'ABC-12 aZ3kP9qL2mX7vB4nC8wR1tY6uE5iO0sD' -Rules $rules -People @() | Where-Object Rule -eq 'high_entropy').Count
Assert-Equal 'recheck ignores issue exceptions' 0 @(Test-Sensitive -Text 'UTF-8 SHA-256' -Rules $rules).Count
Assert-Equal 'recheck ignores git sha' 0 @(Test-Sensitive -Text 'commit 86b3640a1f2e3d4c5b6a7980f1e2d3c4b5a69788' -Rules $rules).Count
Assert-Equal 'recheck for wiki flags raw path' 'raw_path' (@(Test-Sensitive -Text 'see OneDrive folder' -Rules $rules -ForWiki).Rule -join ',')
Assert-Equal 'recheck findings carry no values' 'Count,Line,Rule' ((@($f)[0].PSObject.Properties.Name | Sort-Object) -join ',')

Write-Host ("pass={0} fail={1}" -f $script:pass, $script:fail)
if ($script:fail) { exit 1 }
