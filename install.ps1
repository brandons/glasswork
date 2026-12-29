# Installs Glasswork on Windows: Spicetify (if needed) and the theme. Running it again updates Glasswork.
# Usage, in PowerShell: iwr -useb https://raw.githubusercontent.com/brandons/glasswork/main/install.ps1 | iex
# It asks whether to update automatically; set GLASSWORK_AUTO_UPDATE to 1 or 0 to answer ahead. Automatic updates
# are a scheduled task that runs a copy of this script, kept in %LOCALAPPDATA%\Glasswork, with GLASSWORK_AUTO=1:
# it installs a newer release if there is one and refreshes the theme without restarting Spotify.
# Everything runs inside a script block so an error stops the install without closing the PowerShell window.
& {
  $ErrorActionPreference = 'Stop'
  $repo = if ($env:GLASSWORK_REPO) { $env:GLASSWORK_REPO } else { 'brandons/glasswork' }
  $download = if ($env:GLASSWORK_DOWNLOAD) { $env:GLASSWORK_DOWNLOAD } else { "https://github.com/$repo/releases/latest/download/glasswork.tar.gz" }
  $spotify = if ($env:GLASSWORK_SPOTIFY) { $env:GLASSWORK_SPOTIFY } else { "$env:APPDATA\Spotify\Spotify.exe" }
  $auto = $env:GLASSWORK_AUTO -eq '1'
  $app = "$env:LOCALAPPDATA\Glasswork"
  $task = 'Glasswork update'
  function Say($text) { Write-Host "==> $text" -ForegroundColor Cyan }
  function Invoke-Spicetify { & spicetify @args; if ($LASTEXITCODE) { throw "spicetify $args failed." } }

  try {
    if ($auto) {
      $latest = $env:GLASSWORK_LATEST
      if (-not $latest) { $latest = (Invoke-RestMethod -UseBasicParsing "https://api.github.com/repos/$repo/releases/latest").tag_name }
      $installed = if (Test-Path "$app\VERSION") { (Get-Content "$app\VERSION" -Raw).Trim() } else { '' }
      if (-not $latest -or $latest -eq $installed) { return }
      if (-not $env:GLASSWORK_DOWNLOAD) { $download = "https://github.com/$repo/releases/download/$latest/glasswork.tar.gz" }
      Say "$(Get-Date -Format 'yyyy-MM-dd HH:mm') Updating to Glasswork $latest"
    }

    if (-not (Test-Path $spotify)) {
      $store = $null
      try { $store = Get-AppxPackage -Name '*SpotifyMusic*' -ErrorAction SilentlyContinue } catch {}
      if ($store) {
        throw 'This Spotify is the Microsoft Store version, which Spicetify cannot change. Uninstall it, install Spotify from https://www.spotify.com/download, open it once, and run this again.'
      }
      throw 'Spotify is not installed. Install it from https://www.spotify.com/download, open it once, and run this again.'
    }

    if (-not (Get-Command spicetify -ErrorAction SilentlyContinue)) { $env:PATH = "$env:LOCALAPPDATA\spicetify;$env:PATH" }
    if (-not (Get-Command spicetify -ErrorAction SilentlyContinue)) {
      if ($auto) { throw 'Spicetify is not installed.' }
      Say 'Installing Spicetify'
      Invoke-Expression (Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/spicetify/cli/main/install.ps1').Content
      $env:PATH = "$env:LOCALAPPDATA\spicetify;$env:PATH"
      if (-not (Get-Command spicetify -ErrorAction SilentlyContinue)) { throw 'Spicetify did not install.' }
    }

    if (-not $auto) { Say 'Downloading the latest Glasswork' }
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ("glasswork-" + [guid]::NewGuid())
    New-Item -ItemType Directory -Force $tmp | Out-Null
    if (Test-Path $download) { Copy-Item $download "$tmp\glasswork.tar.gz" }
    else { Invoke-WebRequest -UseBasicParsing $download -OutFile "$tmp\glasswork.tar.gz" }
    tar -xzf "$tmp\glasswork.tar.gz" -C $tmp
    if ($LASTEXITCODE) { throw 'The download could not be unpacked.' }

    $userdata = "$env:APPDATA\spicetify"
    try {
      $path = (& spicetify path userdata 2>$null | Select-Object -Last 1)
      if ($path -and (Test-Path $path.Trim())) { $userdata = $path.Trim() }
    } catch {}
    $theme = Join-Path $userdata 'Themes\Glasswork'
    if (-not $auto) { Say "Installing the theme in $theme" }
    if (Test-Path $theme) { Remove-Item -Recurse -Force $theme }
    New-Item -ItemType Directory -Force (Split-Path $theme) | Out-Null
    Move-Item "$tmp\glasswork\theme" $theme

    # The scheduled task runs this release's copy of the script, so the next update uses the newest installer.
    New-Item -ItemType Directory -Force $app | Out-Null
    Copy-Item "$tmp\glasswork\install.ps1" "$app\install.ps1" -Force
    $version = if (Test-Path "$tmp\glasswork\VERSION") { (Get-Content "$tmp\glasswork\VERSION" -Raw).Trim() } else { 'dev' }
    Set-Content "$app\VERSION" $version
    Set-Content "$app\update.ps1" "`$env:GLASSWORK_AUTO = '1'`r`n& `"`$PSScriptRoot\install.ps1`" *>> `"`$PSScriptRoot\update.log`""
    Remove-Item -Recurse -Force $tmp

    if (-not $auto) {
      $want = $env:GLASSWORK_AUTO_UPDATE
      if (-not $want) {
        Write-Host ''
        Write-Host 'Automatic updates (recommended)' -ForegroundColor White
        Write-Host 'A scheduled task checks GitHub for a new Glasswork release twice a day and installs it. Spotify is not'
        Write-Host 'restarted; the update loads the next time you open it. Settings > Theme shows which version you have.'
        $reply = Read-Host 'Keep Glasswork up to date automatically? [Y/n]'
        $want = if ($reply -match '^[nN]') { '0' } else { '1' }
      }
      if ($want -eq '1') {
        Say 'Turning on automatic updates'
        $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$app\update.ps1`""
        $triggers = @((New-ScheduledTaskTrigger -Daily -At '10:00'), (New-ScheduledTaskTrigger -Daily -At '22:00'))
        $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
        try {
          Register-ScheduledTask -TaskName $task -Action $action -Trigger $triggers -Settings $settings -Description 'Installs new Glasswork releases for Spotify.' -Force | Out-Null
        } catch {
          Write-Host "Could not turn on automatic updates: $($_.Exception.Message) Run this line again to update." -ForegroundColor Yellow
        }
      } else {
        Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
      }
    }

    # theme.js shows in Settings > Theme whether updates are automatic.
    $updates = if (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue) { 'auto' } else { 'manual' }
    $js = "$theme\theme.js"
    $utf8 = New-Object Text.UTF8Encoding $false
    [IO.File]::WriteAllText($js, ([IO.File]::ReadAllText($js) -replace '(?m)^  const UPDATES = "\w+";', "  const UPDATES = `"$updates`";"), $utf8)

    if ($auto) {
      Invoke-Spicetify refresh
      Say 'Updated. It loads the next time Spotify opens.'
    } else {
      Say 'Applying it to Spotify'
      Invoke-Spicetify config current_theme Glasswork color_scheme Base inject_theme_js 1 inject_css 1 replace_colors 1
      Invoke-Spicetify backup apply
      Say 'Done. Spotify restarts with Glasswork. Switch light and dark with the button in the toolbar, and find the settings in Settings > Theme.'
    }
  } catch {
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
  }
}
