# sb-guard.sh 가 wiki 페이지 쓰기일 때만 부른다. 훅 입력(JSON)을 stdin 으로 받아 새로 쓰는 내용을 검사한다.
# 금지 패턴이 있으면 규칙 이름과 줄 번호만 stderr 에 쓰고 exit 2(도구 호출을 막는다). 값은 출력하지 않는다.
param([string]$Rel = '')
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Stop-Guard([string]$Msg) { [Console]::Error.WriteLine("[sb-guard] $Msg"); exit 2 }

$maskModule = if ($env:SB_MASK_MODULE) { $env:SB_MASK_MODULE } else { Join-Path $HOME '.claude/skills/pick-your-brain/scripts/Mask.psm1' }
if (-not (Test-Path -LiteralPath $maskModule)) { Stop-Guard '마스킹 모듈이 없어 검사하지 못했다: install-claude-skill.bat pick-your-brain' }
try {
    Import-Module $maskModule -Force
    $rules = Import-MaskRules
} catch { Stop-Guard "마스킹 규칙을 읽지 못했다: $($_.Exception.Message)" }

try { $hook = [Console]::In.ReadToEnd() | ConvertFrom-Json } catch { Stop-Guard '훅 입력을 읽지 못했다' }
$ti = $hook.tool_input
$texts = [System.Collections.Generic.List[string]]::new()
foreach ($k in 'content', 'new_string') { $p = $ti.PSObject.Properties[$k]; if ($p -and $p.Value) { $texts.Add([string]$p.Value) } }
$edits = $ti.PSObject.Properties['edits']
if ($edits -and $edits.Value) { foreach ($e in $edits.Value) { $p = $e.PSObject.Properties['new_string']; if ($p -and $p.Value) { $texts.Add([string]$p.Value) } } }
if ($texts.Count -eq 0) { exit 0 }

$found = [System.Collections.Generic.List[string]]::new()
foreach ($t in $texts) {
    foreach ($f in @(Test-Sensitive -Text $t -Rules $rules -ForWiki)) { $found.Add("$($f.Rule)(줄 $($f.Line))") }
}
if ($found.Count) {
    Stop-Guard ("wiki 페이지($Rel)에 금지 패턴이 있어 쓰지 않았다: " + (($found | Select-Object -Unique) -join ', ') + '. 값을 빼거나 일반화한 뒤 다시 쓴다(AGENTS.md 거름망).')
}
exit 0
