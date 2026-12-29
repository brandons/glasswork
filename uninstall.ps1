# Removes Glasswork on Windows and puts Spotify back to its own look. Spicetify stays installed.
# Usage, in PowerShell: iwr -useb https://raw.githubusercontent.com/brandons/glasswork/main/uninstall.ps1 | iex
& {
  $ErrorActionPreference = 'Stop'
  function Say($text) { Write-Host "==> $text" -ForegroundColor Cyan }
  try {
    if (-not (Get-Command spicetify -ErrorAction SilentlyContinue)) { $env:PATH = "$env:LOCALAPPDATA\spicetify;$env:PATH" }
    if (-not (Get-Command spicetify -ErrorAction SilentlyContinue)) { throw 'Spicetify is not installed, so there is nothing to remove.' }

    $userdata = "$env:APPDATA\spicetify"
    try {
      $path = (& spicetify path userdata 2>$null | Select-Object -Last 1)
      if ($path -and (Test-Path $path.Trim())) { $userdata = $path.Trim() }
    } catch {}

    Say 'Switching Spotify back to its own theme'
    & spicetify config current_theme ' '
    if ($LASTEXITCODE) { throw 'spicetify config failed.' }
    & spicetify apply
    if ($LASTEXITCODE) { throw 'spicetify apply failed.' }

    $theme = Join-Path $userdata 'Themes\Glasswork'
    if (Test-Path $theme) { Remove-Item -Recurse -Force $theme }
    Unregister-ScheduledTask -TaskName 'Glasswork update' -Confirm:$false -ErrorAction SilentlyContinue
    if (Test-Path "$env:LOCALAPPDATA\Glasswork") { Remove-Item -Recurse -Force "$env:LOCALAPPDATA\Glasswork" }
    Say 'Glasswork is removed. Spicetify is still installed; run "spicetify restore" to take it out of Spotify too.'
  } catch {
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
  }
}
