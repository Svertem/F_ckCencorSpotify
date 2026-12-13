$ErrorActionPreference = 'Stop'
$command = Get-Command spicetify -ErrorAction SilentlyContinue
$spice = if ($command) { $command.Source } else { Join-Path $env:LOCALAPPDATA 'spicetify\spicetify.exe' }
if (-not (Test-Path -LiteralPath $spice -PathType Leaf)) { throw 'Spicetify not found.' }
$configPath = (& $spice -c | Select-Object -Last 1).Trim()
if ($LASTEXITCODE -ne 0 -or -not $configPath) { throw 'Unable to locate Spicetify config.' }
& $spice config extensions spotify-uncensor.js-
if ($LASTEXITCODE -ne 0) { throw 'Spicetify configuration failed.' }
& $spice config extensions spotify-uncensor-library.js-
if ($LASTEXITCODE -ne 0) { throw 'Spicetify archive configuration failed.' }
& $spice apply
if ($LASTEXITCODE -ne 0) { throw 'Spicetify apply failed; extension file kept.' }
$dest = Join-Path (Join-Path (Split-Path -Parent $configPath) 'Extensions') 'spotify-uncensor.js'
if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest }
$companion = Join-Path (Split-Path -Parent $dest) 'spotify-uncensor-library.js'
if (Test-Path -LiteralPath $companion) { Remove-Item -LiteralPath $companion }
$sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
foreach ($taskName in "F_ckCencorSpotify Update $sid","F_ckCencorSpotify Archive $sid") {
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    if ($task) {
        Stop-ScheduledTask -InputObject $task -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -InputObject $task -Confirm:$false
    }
}
$updateDir = Join-Path $env:LOCALAPPDATA 'F_ckCencorSpotify'
foreach ($name in 'update.ps1','update.json','update-status.json','update-status.json.tmp','sync-archive.ps1','catalog.json','archive-index.json','archive-bridge.ps1','archive-bridge.json') {
    $file = Join-Path $updateDir $name
    if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
}
Write-Host 'Spotify Uncensor removed. Other extensions were not changed.' -ForegroundColor Green
