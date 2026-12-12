$ErrorActionPreference = 'Stop'
Get-Command spicetify -ErrorAction Stop | Out-Null
$configPath = (& spicetify -c | Select-Object -Last 1).Trim()
if ($LASTEXITCODE -ne 0 -or -not $configPath) { throw 'Unable to locate Spicetify config.' }
& spicetify config extensions spotify-uncensor.js-
if ($LASTEXITCODE -ne 0) { throw 'Spicetify configuration failed.' }
& spicetify apply
if ($LASTEXITCODE -ne 0) { throw 'Spicetify apply failed; extension file kept.' }
$dest = Join-Path (Join-Path (Split-Path -Parent $configPath) 'Extensions') 'spotify-uncensor.js'
if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest }
Write-Host 'Spotify Uncensor removed. Other extensions were not changed.' -ForegroundColor Green
