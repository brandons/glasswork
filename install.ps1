# Installs Glasswork on Windows: Spicetify (if needed) and the theme. Running it again updates Glasswork.
# Usage, in PowerShell: iwr -useb https://raw.githubusercontent.com/brandons/glasswork/main/install.ps1 | iex
# Everything runs inside a script block so an error stops the install without closing the PowerShell window.
& {
  $ErrorActionPreference = 'Stop'
  $repo = if ($env:GLASSWORK_REPO) { $env:GLASSWORK_REPO } else { 'brandons/glasswork' }
  $download = if ($env:GLASSWORK_DOWNLOAD) { $env:GLASSWORK_DOWNLOAD } else { "https://github.com/$repo/releases/latest/download/glasswork.tar.gz" }
  $spotify = if ($env:GLASSWORK_SPOTIFY) { $env:GLASSWORK_SPOTIFY } else { "$env:APPDATA\Spotify\Spotify.exe" }
  function Say($text) { Write-Host "==> $text" -ForegroundColor Cyan }
  function Invoke-Spicetify { & spicetify @args; if ($LASTEXITCODE) { throw "spicetify $args failed." } }

  try {
    if (-not (Test-Path $spotify)) {
      $store = $null
      try { $store = Get-AppxPackage -Name '*SpotifyMusic*' -ErrorAction SilentlyContinue } catch {}
      if ($store) {
        throw 'This Spotify is the Microsoft Store version, which Spicetify cannot change. Uninstall it, install Spotify from https://www.spotify.com/download, open it once, and run this again.'
      }
      throw 'Spotify is not installed. Install it from https://www.spotify.com/download, open it once, and run this again.'
    }

    if (-not (Get-Command spicetify -ErrorAction SilentlyContinue)) {
      Say 'Installing Spicetify'
      Invoke-Expression (Invoke-WebRequest -UseBasicParsing 'https://raw.githubusercontent.com/spicetify/cli/main/install.ps1').Content
      $env:PATH = "$env:LOCALAPPDATA\spicetify;$env:PATH"
      if (-not (Get-Command spicetify -ErrorAction SilentlyContinue)) { throw 'Spicetify did not install.' }
    }

    Say 'Downloading the latest Glasswork'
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
    Say "Installing the theme in $theme"
    if (Test-Path $theme) { Remove-Item -Recurse -Force $theme }
    New-Item -ItemType Directory -Force (Split-Path $theme) | Out-Null
    Move-Item "$tmp\glasswork\theme" $theme
    Remove-Item -Recurse -Force $tmp

    Say 'Applying it to Spotify'
    Invoke-Spicetify config current_theme Glasswork color_scheme Base inject_theme_js 1 inject_css 1 replace_colors 1
    Invoke-Spicetify backup apply
    Say 'Done. Spotify restarts with Glasswork. Switch light and dark with the button in the toolbar, and find the settings in Settings > Theme.'
  } catch {
    Write-Host "Error: $($_.Exception.Message)" -ForegroundColor Red
  }
}
