$ErrorActionPreference = 'Stop'

# The installer saves the exact Spicetify executable and config directory.
$config = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'update.json') -Raw | ConvertFrom-Json
$extension = Join-Path $config.extensions 'spotify-uncensor.js'
if (-not (Test-Path -LiteralPath $extension -PathType Leaf)) { exit 0 }

$current = [regex]::Match([IO.File]::ReadAllText($extension), "const VERSION = '(\d+\.\d+\.\d+)';")
if (-not $current.Success) { throw 'Installed version not found.' }

$repository = 'https://api.github.com/repos/Svertem/F_ckCencorSpotify'
$headers = @{ Accept = 'application/vnd.github+json'; 'User-Agent' = 'F_ckCencorSpotify-Updater' }
$release = Invoke-RestMethod -Uri "$repository/releases/latest" -Headers $headers -TimeoutSec 20
if ($release.tag_name -notmatch '^v(\d+\.\d+\.\d+)$') { exit 0 }
$version = $Matches[1]
if ([version]$version -le [version]$current.Groups[1].Value) { exit 0 }

$asset = $release.assets | Where-Object name -CEQ 'spotify-uncensor.js' | Select-Object -First 1
$downloadUrl = "https://github.com/Svertem/F_ckCencorSpotify/releases/download/v$version/spotify-uncensor.js"
if (-not $asset -or $asset.browser_download_url -cne $downloadUrl -or
    $asset.digest -notmatch '^sha256:([a-fA-F0-9]{64})$' -or
    $asset.size -lt 10000 -or $asset.size -gt 5000000) { exit 0 }
$expected = $Matches[1]

$temp = Join-Path $config.extensions ([IO.Path]::GetRandomFileName())
$backup = $temp + '.backup'
$rejected = $temp + '.rejected'
$keepBackup = $false
try {
    Invoke-WebRequest -UseBasicParsing -Uri $downloadUrl -OutFile $temp -TimeoutSec 30
    if ((Get-FileHash -LiteralPath $temp).Hash -ne $expected) { throw 'Update digest did not match.' }
    if ([IO.File]::ReadAllText($temp) -notmatch [regex]::Escape("const VERSION = '$version';")) {
        throw 'Update version did not match.'
    }
    [IO.File]::Replace($temp, $extension, $backup)
    $keepBackup = $true
    try {
        & $config.spicetify -n -e refresh
        if ($LASTEXITCODE -ne 0) { throw 'Spicetify could not refresh the extension.' }
    } catch {
        [IO.File]::Replace($backup, $extension, $rejected)
        $keepBackup = $false
        & $config.spicetify -n -e refresh
        throw
    }
    $keepBackup = $false
} finally {
    $cleanup = @($temp,$rejected)
    if (-not $keepBackup) { $cleanup += $backup }
    foreach ($file in $cleanup) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
}
