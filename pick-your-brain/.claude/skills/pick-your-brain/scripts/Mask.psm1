# 마스킹과 재검사(design.md §3.4). 규칙은 코드에 두지 않고 raw의 _schema/masking.md 표와 mask-terms.txt에서 읽는다.
# 이 파일에는 사내 도메인이나 용어를 넣지 않는다(나중에 공개 하네스 저장소로 옮긴다).
# 결과 보고에는 원래 값을 넣지 않는다. 규칙 이름과 개수만 돌려준다.
Set-StrictMode -Version Latest

function Get-SecondBrainRawRoot {
    <# 환경 변수 SECOND_BRAIN_RAW → ~/.claude/second-brain.json의 raw 순서로 정한다. #>
    if ($env:SECOND_BRAIN_RAW) { return $env:SECOND_BRAIN_RAW }
    $cfg = Join-Path $HOME '.claude/second-brain.json'
    if (Test-Path -LiteralPath $cfg) {
        $j = Get-Content -LiteralPath $cfg -Raw -Encoding utf8 | ConvertFrom-Json
        if ($j.PSObject.Properties['raw'] -and $j.raw) { return [string]$j.raw }
    }
    throw "raw 경로를 모른다. SECOND_BRAIN_RAW 환경 변수나 $cfg 의 raw 값을 정한다."
}

function Import-MaskRules {
    <#
    masking.md의 규칙 표(§1), issue_key 예외, mask-terms.txt를 읽는다.
    -SchemaDir를 주면 그 폴더의 masking.md·mask-terms.txt를 쓴다(테스트용).
    #>
    param([string]$SchemaDir)
    if (-not $SchemaDir) { $SchemaDir = Join-Path (Get-SecondBrainRawRoot) '_schema' }
    $mdPath = Join-Path $SchemaDir 'masking.md'
    if (-not (Test-Path -LiteralPath $mdPath)) { throw "masking.md 없음: $mdPath" }
    $md = Get-Content -LiteralPath $mdPath -Raw -Encoding utf8

    $rules = [System.Collections.Generic.List[object]]::new()
    foreach ($m in [regex]::Matches($md, '(?m)^\|\s*([a-z_]+)\s*\|\s*(replace|drop-line)\s*\|\s*`?([^`|]*)`?\s*\|\s*`(.+)`\s*\|\s*$')) {
        $pattern = ConvertTo-AsciiWordBoundary ($m.Groups[4].Value.Replace('\|', '|'))
        $rules.Add([pscustomobject]@{
            Name        = $m.Groups[1].Value
            Action      = $m.Groups[2].Value
            Replacement = $m.Groups[3].Value.Trim()
            Regex       = [regex]::new($pattern, [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
        })
    }
    if ($rules.Count -eq 0) { throw "masking.md에서 규칙 표를 읽지 못했다: $mdPath" }

    # issue_key 예외: "### issue_key 예외" 다음 문단의 `...` 항목. \d+ 는 정규식으로 쓴다.
    $exceptions = [System.Collections.Generic.List[regex]]::new()
    $sec = [regex]::Match($md, '(?s)### issue_key 예외\s*\n(.*?)(\n#|\z)')
    if ($sec.Success) {
        foreach ($e in [regex]::Matches($sec.Groups[1].Value, '`([^`]+)`')) {
            $exceptions.Add([regex]::new('^' + $e.Groups[1].Value + '$'))
        }
    }

    # 용어 목록: 용어<TAB>치환. 긴 용어부터 적용한다.
    $terms = [System.Collections.Generic.List[object]]::new()
    $termPath = Join-Path $SchemaDir 'mask-terms.txt'
    if (Test-Path -LiteralPath $termPath) {
        foreach ($line in Get-Content -LiteralPath $termPath -Encoding utf8) {
            if (-not $line.Trim() -or $line.TrimStart().StartsWith('#')) { continue }
            $parts = $line -split "`t", 2
            $term = $parts[0].Trim()
            if (-not $term) { continue }
            $rep = if ($parts.Count -gt 1 -and $parts[1].Trim()) { $parts[1].Trim() } else { '<PROJECT>' }
            $terms.Add([pscustomobject]@{ Term = $term; Replacement = $rep; Regex = (New-TermRegex $term) })
        }
    }
    $sortedTerms = @($terms | Sort-Object { $_.Term.Length } -Descending)

    return [pscustomobject]@{ Rules = $rules.ToArray(); IssueKeyExceptions = $exceptions.ToArray(); Terms = $sortedTerms; SchemaDir = $SchemaDir }
}

function ConvertTo-AsciiWordBoundary {
    <#
    .NET의 \b는 한글도 단어 문자로 봐서 "ABC-1234에서"의 키 뒤에 경계가 없다. PCRE(grep -P) 기본값처럼
    ASCII 영문·숫자·밑줄만 단어 문자로 보는 경계로 바꾼다. 앞에 백슬래시가 짝수 개일 때만 \b다.
    #>
    param([Parameter(Mandatory)][string]$Pattern)
    $ascii = '(?:(?<=[A-Za-z0-9_])(?![A-Za-z0-9_])|(?<![A-Za-z0-9_])(?=[A-Za-z0-9_]))'
    return [regex]::Replace($Pattern, '(?<!\\)((?:\\\\)*)\\b', { param($m) $m.Groups[1].Value + $ascii })
}

function New-TermRegex {
    <# 앞은 단어 경계, 뒤는 영문·숫자만 아니면 된다(한국어 조사 허용). 용어 안의 공백은 공백 1개 이상과 맞춘다. #>
    param([Parameter(Mandatory)][string]$Term)
    $body = ([regex]::Escape($Term)) -replace '(\\ )+', '\s+'
    return [regex]::new("(?i)(?<![\p{L}\p{N}_])$body(?![A-Za-z0-9_])", [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
}

function Get-PersonVariants {
    <#
    "홍길동(Hong Gildong)" → 전체, 괄호 앞, 괄호 안 각각. 괄호가 여러 개여도 된다.
    두 글자 미만과 계정 ID 모양(공백 없는 소문자·숫자, 예: someone01)은 버린다. ID는 사람 이름 치환 대상이 아니다.
    #>
    param([Parameter(Mandatory)][string]$Name)
    $v = [System.Collections.Generic.List[string]]::new()
    $n = $Name.Trim()
    if ($n) { $v.Add($n) }
    $base = [regex]::Match($n, '^[^\(（]+')
    if ($base.Success) { $v.Add($base.Value.Trim()) }
    foreach ($p in [regex]::Matches($n, '[\(（]([^\)）]+)[\)）]')) { $v.Add($p.Groups[1].Value.Trim()) }
    return @($v | Where-Object { $_.Length -ge 2 -and $_ -cnotmatch '^[a-z0-9._-]+$' } | Select-Object -Unique)
}

function Get-PersonHint {
    <# 표시 이름의 영문 부분에서 이니셜을 만든다. "홍길동(Hong Gildong)" → HG. 영문이 없으면 빈 문자열. #>
    param([Parameter(Mandatory)][string]$Name)
    $parts = @([regex]::Matches($Name, '[\(（]([^\)）]+)[\)）]') | ForEach-Object { $_.Groups[1].Value.Trim() })
    $parts += $Name.Trim()
    $english = $parts | Where-Object { $_ -match '^[A-Za-z][A-Za-z .''-]*[A-Za-z]$' -and $_ -match '\s' } | Select-Object -First 1
    if (-not $english) { return '' }
    $tokens = @($english -split '[\s\-]+' | Where-Object { $_ })
    return (($tokens | ForEach-Object { $_.Substring(0, 1).ToUpperInvariant() }) -join '').Substring(0, [Math]::Min(3, $tokens.Count))
}

function Get-PersonAccountId {
    <# 표시 이름의 마지막 괄호가 계정 ID 모양(공백 없는 소문자·숫자)이면 그 값. "박하늘(Park Haneul)(someone01)" → someone01 #>
    param([Parameter(Mandatory)][string]$Name)
    $groups = @([regex]::Matches($Name, '[\(（]([^\)）]+)[\)）]') | ForEach-Object { $_.Groups[1].Value.Trim() })
    if ($groups.Count -and $groups[-1] -cmatch '^[a-z0-9._-]+$') { return $groups[-1] }
    return ''
}

function New-PersonDirectory {
    <#
    파일·소스를 건너 같은 사람에게 같은 가명을 주는 표. 본인도 같은 규칙을 따른다.
    - 계정 ID가 있으면 id(해시4)(예: someone01(3f9a)). ID는 여러 원천(Jira, wiki 등)을 잇는 키라 그대로 둔다.
    - ID가 없으면 <영문이니셜_해시4>(예: <HG_3f9a>), 영문도 없으면 <사람_3f9a>.
    해시는 이름에 로컬 salt를 섞은 SHA-256 앞 4자리다. 이름 자체는 텍스트에 남기지 않는다.
    -Path를 주면 그 TSV(가명<TAB>표기1<TAB>표기2...)와 같은 폴더의 people.salt를 쓴다. 이 두 파일은 사람만 본다(LLM에 넘기지 않는다).
    -Path가 없으면 메모리에만 둔다(테스트용, -Salt 필수).
    #>
    param([string]$Path, [string]$Salt)
    $entries = [System.Collections.Generic.List[object]]::new()
    if ($Path) {
        $saltPath = Join-Path (Split-Path -Parent $Path) 'people.salt'
        if (-not $Salt) {
            if (Test-Path -LiteralPath $saltPath) { $Salt = ([System.IO.File]::ReadAllText($saltPath)).Trim() }
            else {
                $Salt = [System.Convert]::ToHexString([System.Security.Cryptography.RandomNumberGenerator]::GetBytes(16)).ToLower()
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $saltPath) | Out-Null
                [System.IO.File]::WriteAllText($saltPath, $Salt + "`n", [System.Text.UTF8Encoding]::new($false))
            }
        }
        if (Test-Path -LiteralPath $Path) {
            foreach ($line in [System.IO.File]::ReadAllLines($Path)) {
                if (-not $line -or $line.StartsWith('#')) { continue }
                $cols = $line -split "`t"
                $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                foreach ($c in $cols[1..($cols.Count - 1)]) { if ($c) { [void]$names.Add($c) } }
                $entries.Add([pscustomobject]@{ Pseudonym = $cols[0]; Names = $names })
            }
        }
    }
    if (-not $Salt) { throw 'salt가 필요하다(-Path 또는 -Salt)' }
    return [pscustomobject]@{ Path = $Path; Salt = $Salt; Entries = $entries; Dirty = $false }
}

function Resolve-PersonPseudonym {
    <# 이름의 가명을 찾고, 없으면 만든다. 같은 사람의 다른 표기(괄호 앞·안)는 같은 가명에 묶는다. #>
    param([Parameter(Mandatory)]$Directory, [Parameter(Mandatory)][string]$Name)
    $variants = @(Get-PersonVariants $Name)
    if (-not $variants.Count) { return $null }
    $id = Get-PersonAccountId $Name
    foreach ($e in $Directory.Entries) {
        foreach ($v in $variants) {
            if ($e.Names.Contains($v)) {
                foreach ($w in $variants) { if ($e.Names.Add($w)) { $Directory.Dirty = $true } }
                return $e.Pseudonym
            }
        }
    }
    $hint = Get-PersonHint $Name
    $prefix = if ($hint) { $hint } else { '사람' }
    # 해시 키: 영문 표기가 있으면 그것(소문자), 없으면 전체 표기
    $english = $variants | Where-Object { $_ -match '^[A-Za-z][A-Za-z .''-]*[A-Za-z]$' } | Select-Object -First 1
    $key = if ($english) { $english.ToLowerInvariant() } else { $variants[0] }
    $hex = Get-ShortHash16 ($Directory.Salt + '|' + $key)
    $taken = @(foreach ($e in $Directory.Entries) { $e.Pseudonym })   # 빈 목록의 멤버 열거는 StrictMode에서 실패한다
    $len = 4
    do {
        $p = if ($id) { "$id($($hex.Substring(0, $len)))" } else { "<${prefix}_$($hex.Substring(0, $len))>" }
        $len++
    } while ($taken -contains $p -and $len -le 16)
    $names = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($v in $variants) { [void]$names.Add($v) }
    $Directory.Entries.Add([pscustomobject]@{ Pseudonym = $p; Names = $names })
    $Directory.Dirty = $true
    return $p
}

function Save-PersonDirectory {
    param([Parameter(Mandatory)]$Directory)
    if (-not $Directory.Path -or -not $Directory.Dirty) { return }
    $lines = @('# 가명<TAB>표기... 사람만 본다. LLM·wiki·하네스에 넘기지 않는다.')
    $lines += foreach ($e in $Directory.Entries) { (@($e.Pseudonym) + @($e.Names | Sort-Object)) -join "`t" }
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Directory.Path) | Out-Null
    [System.IO.File]::WriteAllText($Directory.Path, (($lines -join "`n") + "`n"), [System.Text.UTF8Encoding]::new($false))
    $Directory.Dirty = $false
}

function Get-ShortHash16 {
    param([Parameter(Mandatory)][string]$Text)
    $hash = [System.Security.Cryptography.SHA256]::HashData([System.Text.Encoding]::UTF8.GetBytes($Text))
    return [System.Convert]::ToHexString($hash).ToLower().Substring(0, 16)
}

function Invoke-Mask {
    <#
    텍스트를 마스킹한다. 순서: drop-line 규칙 → replace 규칙(표 순서) → 용어 목록 → 사람 이름.
    -People: 구조화된 필드에서 온 이름. -PersonDirectory(New-PersonDirectory)의 고정 가명으로 바꾼다.
    디렉터리를 주지 않으면 이 호출에만 쓰는 메모리 디렉터리를 만든다(가명은 같은 규칙, salt는 고정값).
    반환: [pscustomobject]@{ Text; Counts(규칙 이름 → 개수); PersonMap(이름 → 가명, 호출자가 작성자 필드에 쓴다) }
    PersonMap은 원래 이름을 담고 있으므로 저장하거나 출력하지 않는다.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)]$Rules,
        [string[]]$People = @(),
        $PersonDirectory,
        [System.Collections.IDictionary]$PersonMap
    )
    if (-not $PersonDirectory) { $PersonDirectory = New-PersonDirectory -Salt 'in-memory' }
    $counts = [ordered]@{}
    $bump = { param($k, $n) if ($n) { $counts[$k] = [int]$counts[$k] + $n } }
    $s = $Text -replace "`r`n?", "`n"

    # 1. 줄 삭제(자격증명)
    foreach ($r in @($Rules.Rules | Where-Object Action -eq 'drop-line')) {
        $lines = $s -split "`n"
        $kept = @($lines | Where-Object { -not $r.Regex.IsMatch($_) })
        & $bump $r.Name ($lines.Count - $kept.Count)
        $s = $kept -join "`n"
    }

    # 2. 정규식 치환
    foreach ($r in @($Rules.Rules | Where-Object Action -eq 'replace')) {
        $n = @{ v = 0 }
        if ($r.Name -eq 'issue_key') {
            $exc = $Rules.IssueKeyExceptions
            $s = $r.Regex.Replace($s, {
                    param($m)
                    foreach ($e in $exc) { if ($e.IsMatch($m.Value)) { return $m.Value } }
                    $n.v++; return $r.Replacement })
        } else {
            $rep = $r.Replacement
            $s = $r.Regex.Replace($s, { param($m) $n.v++; $rep })
        }
        & $bump $r.Name $n.v
    }

    # 3. 용어 목록(긴 것부터)
    foreach ($t in $Rules.Terms) {
        $n = @{ v = 0 }
        $rep = $t.Replacement
        $s = $t.Regex.Replace($s, { param($m) $n.v++; $rep })
        & $bump 'term' $n.v
    }

    # 4. 사람 이름 → 고정 가명. ID·영문 표기가 있는 이름(작성자 필드)을 먼저 등록해야 한글만 있는 멘션도 같은 가명에 묶인다
    if (-not $PersonMap) { $PersonMap = [ordered]@{} }
    $ordered = @($People | Where-Object { $_ -and $_.Trim() } | Sort-Object { if (Get-PersonAccountId $_) { 0 } elseif (Get-PersonHint $_) { 1 } else { 2 } })
    foreach ($p in $ordered) {
        $key = $p.Trim()
        if ($PersonMap.Contains($key)) { continue }
        $ps = Resolve-PersonPseudonym -Directory $PersonDirectory -Name $key
        if ($ps) { $PersonMap[$key] = $ps }
    }
    $variants = foreach ($k in $PersonMap.Keys) { foreach ($v in (Get-PersonVariants $k)) { [pscustomobject]@{ V = $v; P = $PersonMap[$k] } } }
    foreach ($x in @($variants | Sort-Object { $_.V.Length } -Descending)) {
        $n = @{ v = 0 }
        $rep = $x.P
        $s = (New-TermRegex $x.V).Replace($s, { param($m) $n.v++; $rep })
        & $bump 'person' $n.v
    }

    return [pscustomobject]@{ Text = $s; Counts = $counts; PersonMap = $PersonMap }
}

function Get-ShannonEntropy {
    param([string]$Text)
    if (-not $Text) { return 0.0 }
    $freq = @{}
    foreach ($c in $Text.ToCharArray()) { $freq[$c] = 1 + [int]$freq[$c] }
    $h = 0.0
    foreach ($v in $freq.Values) { $p = $v / $Text.Length; $h -= $p * [Math]::Log($p, 2) }
    return $h
}

function Test-Sensitive {
    <#
    마스킹 뒤 남은 금지 패턴을 찾는다. 반환: 발견 목록 [pscustomobject]@{ Rule; Line; Count }. 값은 돌려주지 않는다.
    -People: 원래 이름 목록(구조화된 필드). 남아 있으면 실패다.
    -ForWiki: OneDrive·raw 경로도 금지한다.
    #>
    param(
        [Parameter(Mandatory)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory)]$Rules,
        [string[]]$People = @(),
        [switch]$ForWiki
    )
    $found = [System.Collections.Generic.List[object]]::new()
    $lines = ($Text -replace "`r`n?", "`n") -split "`n"
    $checks = [System.Collections.Generic.List[object]]::new()
    foreach ($r in $Rules.Rules) { $checks.Add([pscustomobject]@{ Name = $r.Name; Regex = $r.Regex }) }
    foreach ($t in $Rules.Terms) { $checks.Add([pscustomobject]@{ Name = 'term'; Regex = $t.Regex }) }
    foreach ($p in $People) { foreach ($v in (Get-PersonVariants $p)) { $checks.Add([pscustomobject]@{ Name = 'person'; Regex = (New-TermRegex $v) }) } }
    if ($ForWiki) { $checks.Add([pscustomobject]@{ Name = 'raw_path'; Regex = [regex]'(?i)OneDrive|second-brain-raw' }) }

    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        foreach ($c in $checks) {
            $ms = @($c.Regex.Matches($line))
            if ($c.Name -eq 'issue_key') {
                $ms = @($ms | Where-Object { $v = $_.Value; -not ($Rules.IssueKeyExceptions | Where-Object { $_.IsMatch($v) }) })
            }
            if ($ms.Count) { $found.Add([pscustomobject]@{ Rule = $c.Name; Line = $i + 1; Count = $ms.Count }) }
        }
        # 토큰 의심: 32자 이상, 영문 대소문자와 숫자가 섞이고 엔트로피가 높은 문자열
        foreach ($tok in [regex]::Matches($line, '[A-Za-z0-9+/=_\-]{32,}')) {
            # 이슈 키(PROJ-123)가 든 브랜치·문서 경로는 토큰이 아니다: 이슈 키 부분을 빼고 다시 잰다
            $v = $tok.Value -creplace '\b[A-Z][A-Z0-9]{1,9}-\d{1,6}\b', ''
            if ($v.Length -lt 32) { continue }
            if ($v -cmatch '[a-z]' -and $v -cmatch '[A-Z]' -and $v -match '\d' -and (Get-ShannonEntropy $v) -ge 4.3) {
                $found.Add([pscustomobject]@{ Rule = 'high_entropy'; Line = $i + 1; Count = 1 })
            }
        }
    }
    return $found.ToArray()
}

Export-ModuleMember -Function Get-SecondBrainRawRoot, Import-MaskRules, ConvertTo-AsciiWordBoundary, New-TermRegex, Get-PersonVariants,
    Get-PersonHint, Get-PersonAccountId, New-PersonDirectory, Resolve-PersonPseudonym, Save-PersonDirectory, Invoke-Mask, Test-Sensitive, Get-ShannonEntropy
