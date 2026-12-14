# second-brain wiki 저장소에 pre-commit 훅을 설치한다(다시 실행하면 덮어쓴다).
#   pwsh -NoProfile -File second-brain/install-wiki-hooks.ps1 [-WikiRoot <wiki>] [-Remove]
# wiki 경로는 -WikiRoot, SECOND_BRAIN_WIKI, ~/.claude/second-brain.json 의 wiki 순으로 정한다.
param([string]$WikiRoot, [switch]$Remove)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $WikiRoot) { $WikiRoot = $env:SECOND_BRAIN_WIKI }
if (-not $WikiRoot) {
    $cfg = Join-Path $HOME '.claude/second-brain.json'
    if (Test-Path -LiteralPath $cfg) { $WikiRoot = [string](Get-Content -LiteralPath $cfg -Raw | ConvertFrom-Json).PSObject.Properties['wiki']?.Value }
}
if (-not $WikiRoot -or -not (Test-Path -LiteralPath (Join-Path $WikiRoot 'schema/types.md'))) { Write-Host 'wiki 를 찾지 못했다(-WikiRoot, SECOND_BRAIN_WIKI, second-brain.json 의 wiki)'; exit 2 }

$hooksDir = (& git -C $WikiRoot rev-parse --git-path hooks).Trim()
if (-not [System.IO.Path]::IsPathRooted($hooksDir)) { $hooksDir = Join-Path $WikiRoot $hooksDir }
$target = Join-Path $hooksDir 'pre-commit'

if ($Remove) {
    if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target; Write-Host "removed $target" } else { Write-Host 'not installed' }
    exit 0
}
if ((Test-Path -LiteralPath $target) -and -not ((Get-Content -LiteralPath $target -Raw) -match 'second-brain wiki 저장소의 pre-commit')) {
    Copy-Item -LiteralPath $target "$target.bak-$(Get-Date -Format yyyyMMddHHmmss)"
    Write-Host '기존 pre-commit 을 .bak-<시각> 으로 백업했다'
}
New-Item -ItemType Directory -Force -Path $hooksDir | Out-Null
$text = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'githooks/pre-commit')) -replace "`r`n", "`n"
[System.IO.File]::WriteAllText($target, $text, [System.Text.UTF8Encoding]::new($false))
Write-Host "installed $target"
