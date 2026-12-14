# Register the statusline wrapper as Claude Code's statusLine in settings.json (idempotent).
# Usage: pwsh -NoProfile -ExecutionPolicy Bypass -File set-claude-statusline.ps1 [-Upstream <command>] [-ClaudeHome <dir>]
#   -Upstream : command to run after the segments (e.g. buddy-status.sh). Saved to <ClaudeHome>/statusline-upstream.
# Run it again to restore the statusLine when another tool (e.g. claude-buddy) has overwritten it.
# Keeps other settings and backs up to settings.json.bak-<timestamp> only when something changes.
# ASCII only: Windows PowerShell 5.1 reads BOM-less files as ANSI.
param(
    [string]$ClaudeHome = (Join-Path $env:USERPROFILE '.claude'),
    [string]$Upstream
)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding $false

$settings = Join-Path $ClaudeHome 'settings.json'
$wrapper  = Join-Path $ClaudeHome 'hooks\statusline.sh'
$target   = $wrapper -replace '\\', '/'

if (-not (Test-Path $settings)) { throw "settings.json not found: $settings" }
if (-not (Test-Path $wrapper))  { throw "wrapper not installed: $wrapper (run: install-claude-hook.bat statusline)" }

$upFile = Join-Path $ClaudeHome 'statusline-upstream'
if ($Upstream) {
    [IO.File]::WriteAllText($upFile, "$Upstream`n", $utf8)
    Write-Host "  [statusline] upstream saved: $Upstream"
} elseif (-not (Test-Path $upFile)) {
    Write-Host "  [statusline] no upstream set, only segments are shown. Use -Upstream '<command>' to chain one."
}

$s = [IO.File]::ReadAllText($settings, [Text.Encoding]::UTF8) | ConvertFrom-Json
$prev = $s.statusLine
if ($prev -and $prev.command -eq $target) {
    Write-Host "  [statusline] already registered: $target"
    exit 0
}

$padding = 1
$refresh = 1
if ($prev) {
    if ($null -ne $prev.padding) { $padding = $prev.padding }
    if ($null -ne $prev.refreshInterval) { $refresh = $prev.refreshInterval }
}

$backup = "$settings.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
Copy-Item $settings $backup
$new = [pscustomobject]@{ type = 'command'; command = $target; padding = $padding; refreshInterval = $refresh }
$s | Add-Member -NotePropertyName statusLine -NotePropertyValue $new -Force
[IO.File]::WriteAllText($settings, ($s | ConvertTo-Json -Depth 32), $utf8)

$was = if ($prev) { $prev.command } else { '(none)' }
Write-Host "  [statusline] registered: $target"
Write-Host "  [statusline] previous  : $was"
Write-Host "  [statusline] backup    : $backup"
