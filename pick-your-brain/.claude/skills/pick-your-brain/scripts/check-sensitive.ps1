# 파일에 금지 패턴이 남았는지 검사한다. 걸리면 규칙 이름과 줄 번호만 출력하고 종료 코드 1로 끝난다.
#   pwsh -NoProfile -File scripts\check-sensitive.ps1 -Path a.md [-Path b.md ...] [-ForWiki] [-SchemaDir <dir>]
# -ForWiki: OneDrive·raw 경로도 금지한다(wiki 페이지 검사용).
# pwsh -File은 배열을 넘기지 못하므로 남는 위치 인수를 모두 Path로 받는다. 다른 매개변수는 이름으로만 받는다.
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory, Position = 0, ValueFromRemainingArguments)][string[]]$Path,
    [switch]$ForWiki,
    [string]$SchemaDir
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Mask.psm1') -Force

$rules = if ($SchemaDir) { Import-MaskRules -SchemaDir $SchemaDir } else { Import-MaskRules }
$failed = 0
foreach ($p in $Path) {
    $text = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $p))
    $f = @(Test-Sensitive -Text $text -Rules $rules -ForWiki:$ForWiki)
    if ($f.Count) {
        $failed++
        Write-Host ("FAIL {0}: {1}" -f $p, (($f | ForEach-Object { "$($_.Rule)@L$($_.Line)" }) -join ' '))
    } else {
        Write-Host "PASS $p"
    }
}
if ($failed) { exit 1 }
