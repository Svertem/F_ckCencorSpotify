$ErrorActionPreference = 'Stop'
$updateStatusPath = Join-Path $PSScriptRoot 'update-status.json'

function Write-UpdateStatus([string]$state,[string]$version) {
    $receipt = @{
        state = $state
        version = $version
        checkedAt = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    } | ConvertTo-Json -Compress
    $tempStatus = $updateStatusPath + '.tmp'
    [IO.File]::WriteAllText($tempStatus,$receipt)
    if ([IO.File]::Exists($updateStatusPath)) {
        [IO.File]::Replace($tempStatus,$updateStatusPath,[NullString]::Value)
    } else {
        [IO.File]::Move($tempStatus,$updateStatusPath)
    }
}

$installedVersion = ''
try {

    # The installer saves the exact Spicetify executable and config directory.
    $config = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'update.json') -Raw | ConvertFrom-Json
    $extension = Join-Path $config.extensions 'spotify-uncensor.js'
    if (-not (Test-Path -LiteralPath $extension -PathType Leaf)) { throw 'Installed extension not found.' }
    $archiveScript = Join-Path $PSScriptRoot 'sync-archive.ps1'
    if (Test-Path -LiteralPath $archiveScript) {
        try { & $archiveScript -Extensions $config.extensions }
        catch { Write-Warning "Archive sync failed: $($_.Exception.Message)" }
    }

    $current = [regex]::Match([IO.File]::ReadAllText($extension), "const VERSION = '(\d+\.\d+\.\d+)';")
    if (-not $current.Success) { throw 'Installed version not found.' }
    $installedVersion = $current.Groups[1].Value

    $repository = 'https://github.com/Svertem/F_ckCencorSpotify'
    $release = Invoke-RestMethod -UseBasicParsing -Uri "$repository/releases/latest/download/update-feed.json" -TimeoutSec 20
    if ($release.version -notmatch '^\d+\.\d+\.\d+$') { throw 'Invalid release version.' }
    $version = $release.version
    if ([version]$version -le [version]$installedVersion) {
        Write-UpdateStatus 'current' $installedVersion
        return
    }

    $downloadUrl = "$repository/releases/download/v$version/spotify-uncensor.js"
    if ($release.sha256 -notmatch '^[a-fA-F0-9]{64}$' -or
        $release.size -lt 10000 -or $release.size -gt 5000000) { throw 'Invalid release manifest.' }

    $temp = Join-Path $config.extensions ([IO.Path]::GetRandomFileName())
    $backup = $temp + '.backup'
    $rejected = $temp + '.rejected'
    $keepBackup = $false
    try {
        Invoke-WebRequest -UseBasicParsing -Uri $downloadUrl -OutFile $temp -TimeoutSec 30
        if ((Get-Item -LiteralPath $temp).Length -ne $release.size -or
            (Get-FileHash -LiteralPath $temp).Hash -ne $release.sha256) { throw 'Update digest did not match.' }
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
        $installedVersion = $version
    } finally {
        $cleanup = @($temp,$rejected)
        if (-not $keepBackup) { $cleanup += $backup }
        foreach ($file in $cleanup) {
            if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
        }
    }
    Write-UpdateStatus 'installed' $installedVersion
} catch {
    Write-UpdateStatus 'error' $installedVersion
    throw
}
