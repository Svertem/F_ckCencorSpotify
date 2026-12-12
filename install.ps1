$ErrorActionPreference = 'Stop'
try {
    $spice = Get-Command spicetify -ErrorAction Stop
} catch {
    Write-Host "Spicetify not found. Install it first: https://spicetify.app/docs/getting-started/" -ForegroundColor Yellow
    exit 1
}
$configPath = (& spicetify -c | Select-Object -Last 1).Trim()
if ($LASTEXITCODE -ne 0 -or -not $configPath) { throw 'Unable to locate Spicetify config.' }
$extensions = Join-Path (Split-Path -Parent $configPath) 'Extensions'
New-Item -ItemType Directory -Force -Path $extensions | Out-Null
$source = Join-Path $PSScriptRoot 'spotify-uncensor.js'
$dest = Join-Path $extensions 'spotify-uncensor.js'
Copy-Item -LiteralPath $source -Destination $dest -Force
& spicetify config extensions spotify-uncensor.js
if ($LASTEXITCODE -ne 0) { throw 'Spicetify configuration failed.' }
& spicetify apply
if ($LASTEXITCODE -ne 0) { throw 'Spicetify apply failed. If this is your first install, run spicetify backup apply and retry.' }
Write-Host "Installed. Restart Spotify if needed; click Spotify Uncensor in the top bar." -ForegroundColor Green
