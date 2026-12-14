# 파일 하나를 마스킹한다. 출력은 규칙별 개수뿐이다(원래 값은 출력하지 않는다).
#   pwsh -NoProfile -File scripts\mask.ps1 -Path in.md -OutPath out.md [-People '이름1','이름2'] [-SchemaDir <dir>]
# 마스킹 뒤 재검사(Test-Sensitive)까지 하고, 걸리면 OutPath를 쓰지 않고 종료 코드 2로 끝난다.
[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory)][string]$Path,
    [Parameter(Mandatory)][string]$OutPath,
    [string[]]$People = @(),
    [string]$SchemaDir
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Mask.psm1') -Force

$rules = if ($SchemaDir) { Import-MaskRules -SchemaDir $SchemaDir } else { Import-MaskRules }
$text = [System.IO.File]::ReadAllText((Resolve-Path -LiteralPath $Path))
$r = Invoke-Mask -Text $text -Rules $rules -People $People
$findings = @(Test-Sensitive -Text $r.Text -Rules $rules -People $People)

$summary = if ($r.Counts.Count) { ($r.Counts.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ' ' } else { 'none' }
Write-Host "masked: $summary"
if ($findings.Count) {
    Write-Host ("check-sensitive FAIL: " + (($findings | ForEach-Object { "$($_.Rule)@L$($_.Line)" }) -join ' '))
    exit 2
}
[System.IO.File]::WriteAllText($OutPath, $r.Text, [System.Text.UTF8Encoding]::new($false))
Write-Host 'check-sensitive PASS'
