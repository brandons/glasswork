# Checks install.ps1 and uninstall.ps1 on Windows, run as the README's one-liners run them, in a throwaway
# AppData with a stand-in Spicetify and Spotify. Run by .github/workflows/check.yml in Windows PowerShell
# and in PowerShell 7.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$sandbox = Join-Path ([IO.Path]::GetTempPath()) ("glasswork-check-" + [guid]::NewGuid())
New-Item -ItemType Directory -Force "$sandbox\appdata", "$sandbox\localappdata", "$sandbox\bin" | Out-Null
$env:APPDATA = "$sandbox\appdata"
$env:LOCALAPPDATA = "$sandbox\localappdata"
$env:GLASSWORK_AUTO_UPDATE = '0'
$app = "$env:LOCALAPPDATA\Glasswork"
$task = 'Glasswork update'
function Updates($mode) {
  if ((Get-Content "$theme\theme.js" -Raw) -notmatch "(?m)^  const UPDATES = `"$mode`";") { Fail "theme.js does not say updates are $mode." }
}
$log = "$sandbox\spicetify.log"
Set-Content "$sandbox\bin\spicetify.cmd" "@echo %* >> `"$log`""
$env:PATH = "$sandbox\bin;$env:PATH"
git -C $root archive --format=tar.gz --prefix=glasswork/ -o "$sandbox\glasswork.tar.gz" HEAD
$env:GLASSWORK_DOWNLOAD = "$sandbox\glasswork.tar.gz"
function Fail($text) { Write-Host "Check failed: $text" -ForegroundColor Red; exit 1 }
$theme = "$env:APPDATA\spicetify\Themes\Glasswork"

Write-Host '==> Without Spotify, install stops before changing anything'
$env:GLASSWORK_SPOTIFY = "$sandbox\missing\Spotify.exe"
Get-Content "$root\install.ps1" -Raw | Invoke-Expression
if ((Test-Path $theme) -or (Test-Path $log)) { Fail 'install went ahead without Spotify.' }

Write-Host '==> Install'
New-Item -ItemType File -Force "$sandbox\Spotify\Spotify.exe" | Out-Null
$env:GLASSWORK_SPOTIFY = "$sandbox\Spotify\Spotify.exe"
Get-Content "$root\install.ps1" -Raw | Invoke-Expression
foreach ($file in 'user.css', 'theme.js', 'color.ini') { if (-not (Test-Path "$theme\$file")) { Fail "the theme is missing $file." } }
$calls = Get-Content $log -Raw
if ($calls -notmatch 'config current_theme Glasswork') { Fail 'the theme was not selected.' }
if ($calls -notmatch 'backup apply') { Fail 'the theme was not applied.' }
foreach ($file in 'install.ps1', 'update.ps1', 'VERSION') { if (-not (Test-Path "$app\$file")) { Fail "$app is missing $file." } }
if (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue) { Fail 'automatic updates were turned on without asking.' }
Updates manual

Write-Host '==> Install again, as an update'
New-Item -ItemType File -Force "$theme\left-over" | Out-Null
Get-Content "$root\install.ps1" -Raw | Invoke-Expression
if ((Test-Path "$theme\left-over") -or -not (Test-Path "$theme\theme.js")) { Fail 'installing again did not replace the theme.' }

Write-Host '==> Automatic updates'
$env:GLASSWORK_AUTO_UPDATE = '1'
Get-Content "$root\install.ps1" -Raw | Invoke-Expression
$env:GLASSWORK_AUTO_UPDATE = '0'
$scheduled = Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue
if (-not $scheduled) { Fail 'the update task was not registered.' }
if ($scheduled.Actions[0].Arguments -notmatch [regex]::Escape("$app\update.ps1")) { Fail 'the update task does not run update.ps1.' }
Updates auto
$installed = (Get-Content "$app\VERSION" -Raw).Trim()
New-Item -ItemType File -Force "$theme\left-over" | Out-Null
$env:GLASSWORK_AUTO = '1'
$env:GLASSWORK_LATEST = $installed
Get-Content "$app\install.ps1" -Raw | Invoke-Expression
if (-not (Test-Path "$theme\left-over")) { Fail 'an automatic update ran with no newer release.' }
Remove-Item $log
$env:GLASSWORK_LATEST = 'v9.9.9'
Get-Content "$app\install.ps1" -Raw | Invoke-Expression
$env:GLASSWORK_AUTO = $null
$env:GLASSWORK_LATEST = $null
if (Test-Path "$theme\left-over") { Fail 'an automatic update did not install the newer release.' }
$calls = Get-Content $log -Raw
if ($calls -notmatch '(?m)^refresh') { Fail 'an automatic update did not refresh the theme.' }
if ($calls -match 'apply') { Fail 'an automatic update restarted Spotify.' }
Updates auto

Write-Host '==> Uninstall'
Remove-Item $log
Get-Content "$root\uninstall.ps1" -Raw | Invoke-Expression
if (Test-Path $theme) { Fail 'the theme folder is still there.' }
$calls = Get-Content $log -Raw
if ($calls -notmatch 'config current_theme') { Fail 'the theme was not deselected.' }
if ($calls -notmatch '(?m)^apply') { Fail 'Spotify was not reapplied.' }
if (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue) { Fail 'the update task is still there.' }
if (Test-Path $app) { Fail "$app is still there." }

Remove-Item -Recurse -Force $sandbox
Write-Host '==> All Windows checks passed' -ForegroundColor Green
