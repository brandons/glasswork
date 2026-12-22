# Checks install.ps1 and uninstall.ps1 on Windows, run as the README's one-liners run them, in a throwaway
# AppData with a stand-in Spicetify and Spotify. Run by .github/workflows/check.yml in Windows PowerShell
# and in PowerShell 7.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$sandbox = Join-Path ([IO.Path]::GetTempPath()) ("glasswork-check-" + [guid]::NewGuid())
New-Item -ItemType Directory -Force "$sandbox\appdata", "$sandbox\bin" | Out-Null
$env:APPDATA = "$sandbox\appdata"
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

Write-Host '==> Install again, as an update'
New-Item -ItemType File -Force "$theme\left-over" | Out-Null
Get-Content "$root\install.ps1" -Raw | Invoke-Expression
if ((Test-Path "$theme\left-over") -or -not (Test-Path "$theme\theme.js")) { Fail 'installing again did not replace the theme.' }

Write-Host '==> Uninstall'
Remove-Item $log
Get-Content "$root\uninstall.ps1" -Raw | Invoke-Expression
if (Test-Path $theme) { Fail 'the theme folder is still there.' }
$calls = Get-Content $log -Raw
if ($calls -notmatch 'config current_theme') { Fail 'the theme was not deselected.' }
if ($calls -notmatch '(?m)^apply') { Fail 'Spotify was not reapplied.' }

Remove-Item -Recurse -Force $sandbox
Write-Host '==> All Windows checks passed' -ForegroundColor Green
