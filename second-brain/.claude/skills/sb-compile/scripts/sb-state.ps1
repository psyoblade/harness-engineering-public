# sb-compile 상태(raw _state/compile-state.json)를 바꾼다. LLM 없음.
#   pwsh -NoProfile -File sb-state.ps1 -Mark -PlanFile <plan.tsv> -Branch compile/<yyyy-MM-dd> -Commit <sha>   # PR 대기로 기록
#   pwsh -NoProfile -File sb-state.ps1 -Sync [-WikiRoot <wiki>]                                             # 병합된 PR 을 확정
#   pwsh -NoProfile -File sb-state.ps1 -Reject -Branch compile/<yyyy-MM-dd>                                 # 반려: 그 브랜치의 파일을 다시 후보로
#   pwsh -NoProfile -File sb-state.ps1 -Show                                                                # 상태 개수
#   pwsh -NoProfile -File sb-state.ps1 -Open                                                                # 아직 병합되지 않은 compile 브랜치(OPEN=<브랜치>, 없으면 OPEN=)
# - 상태: { "version": 1, "files": { "<키>": { "hash", "status": "pending|merged", "branch", "commit", "at" } } }
# - Sync: wiki 에서 git fetch 뒤, pending 의 commit 이 원격 기본 브랜치에 들어갔으면 merged 로 바꾼다
#   (브랜치를 지워도 commit 으로 판정한다. squash 병합이면 판정하지 못하므로 그때는 -Reject 없이 다시 -Mark 하지 말고 알린다).
[CmdletBinding(PositionalBinding = $false)]
param(
    [switch]$Mark,
    [switch]$Sync,
    [switch]$Reject,
    [switch]$Show,
    [switch]$Open,
    [string]$PlanFile,
    [string]$Branch,
    [string]$Commit,
    [string]$RawRoot,
    [string]$WikiRoot
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$cfg = Join-Path $HOME '.claude/second-brain.json'
$conf = if (Test-Path -LiteralPath $cfg) { Get-Content -LiteralPath $cfg -Raw | ConvertFrom-Json } else { $null }
function Get-Conf([string]$Name) { if ($conf -and $conf.PSObject.Properties[$Name]) { [string]$conf.$Name } else { '' } }
if (-not $RawRoot) { $RawRoot = if ($env:SECOND_BRAIN_RAW) { $env:SECOND_BRAIN_RAW } else { Get-Conf 'raw' } }
if (-not $WikiRoot) { $WikiRoot = if ($env:SECOND_BRAIN_WIKI) { $env:SECOND_BRAIN_WIKI } else { Get-Conf 'wiki' } }
$statePath = Join-Path $RawRoot '_state/compile-state.json'

$files = [ordered]@{}
if (Test-Path -LiteralPath $statePath) {
    $st = Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
    if ($st.PSObject.Properties['files']) { foreach ($p in $st.files.PSObject.Properties) { $files[$p.Name] = [ordered]@{ hash = $p.Value.hash; status = $p.Value.status; branch = $p.Value.branch; commit = $p.Value.commit; at = $p.Value.at } } }
}
function Save-State {
    New-Item -ItemType Directory -Force -Path (Split-Path $statePath) | Out-Null
    $json = [ordered]@{ version = 1; files = $files } | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText($statePath, $json.Replace("`r`n", "`n") + "`n", [System.Text.UTF8Encoding]::new($false))
}
$kst = [System.TimeZoneInfo]::FindSystemTimeZoneById('Korea Standard Time')
$now = [System.TimeZoneInfo]::ConvertTime([DateTimeOffset]::Now, $kst).ToString('yyyy-MM-ddTHH:mm:sszzz')

if ($Mark) {
    if (-not $PlanFile -or -not $Branch -or -not $Commit) { Write-Host '-Mark 에는 -PlanFile, -Branch, -Commit 이 필요하다'; exit 3 }
    $n = 0
    foreach ($line in [System.IO.File]::ReadAllLines($PlanFile)) {
        $p = $line.Split("`t")
        if ($p.Count -lt 3 -or $p[0] -notin 'NEW', 'CHANGED') { continue }
        $files[$p[1]] = [ordered]@{ hash = $p[2]; status = 'pending'; branch = $Branch; commit = $Commit; at = $now }
        $n++
    }
    Save-State
    Write-Host "marked pending=$n branch=$Branch"
} elseif ($Sync) {
    if (-not $WikiRoot -or -not (Test-Path -LiteralPath (Join-Path $WikiRoot '.git'))) { Write-Host 'wiki git 저장소를 찾지 못했다'; exit 2 }
    & git -C $WikiRoot fetch -q origin 2>$null
    $head = (& git -C $WikiRoot symbolic-ref -q --short refs/remotes/origin/HEAD 2>$null)
    if (-not $head) { $head = 'origin/master' }
    $merged = 0; $pending = 0
    $checked = @{}
    foreach ($k in @($files.Keys)) {
        $e = $files[$k]
        if ($e.status -ne 'pending') { continue }
        $c = [string]$e.commit
        if (-not $checked.ContainsKey($c)) {
            & git -C $WikiRoot merge-base --is-ancestor $c $head 2>$null
            $checked[$c] = ($LASTEXITCODE -eq 0)
        }
        if ($checked[$c]) { $e.status = 'merged'; $e.at = $now; $merged++ } else { $pending++ }
    }
    Save-State
    Write-Host "sync merged=$merged still-pending=$pending base=$head"
} elseif ($Reject) {
    if (-not $Branch) { Write-Host '-Reject 에는 -Branch 가 필요하다'; exit 3 }
    $n = 0
    foreach ($k in @($files.Keys)) { if ($files[$k].status -eq 'pending' -and $files[$k].branch -eq $Branch) { $files.Remove($k); $n++ } }
    Save-State
    Write-Host "rejected=$n branch=$Branch (다음 plan 에서 다시 후보가 된다)"
} elseif ($Show) {
    $g = @($files.Values | Group-Object { $_.status } | ForEach-Object { "$($_.Name)=$($_.Count)" })
    Write-Host ("files=$($files.Count) " + ($g -join ' '))
    foreach ($b in @($files.Values | Where-Object { $_.status -eq 'pending' } | Group-Object { $_.branch })) { Write-Host "  pending $($b.Name) files=$($b.Count)" }
} elseif ($Open) {
    # 병합 전 PR 이 있으면 sb-compile 은 그 브랜치에 이어 커밋한다. 여럿이면 가장 최근 것
    $last = @($files.Values | Where-Object { $_.status -eq 'pending' } | Sort-Object { [string]$_.at } | Select-Object -Last 1)
    Write-Host ('OPEN=' + $(if ($last.Count) { [string]$last[0].branch } else { '' }))
} else {
    Write-Host '-Mark, -Sync, -Reject, -Show, -Open 중 하나를 준다'; exit 3
}
