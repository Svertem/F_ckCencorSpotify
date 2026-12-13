param([switch]$NoRestart)

$ErrorActionPreference = 'Stop'
$command = Get-Command spicetify -ErrorAction SilentlyContinue
$spice = if ($command) { $command.Source } else { Join-Path $env:LOCALAPPDATA 'spicetify\spicetify.exe' }
if (-not (Test-Path -LiteralPath $spice -PathType Leaf)) {
    Write-Host "Spicetify not found. Install it first: https://spicetify.app/docs/getting-started/" -ForegroundColor Yellow
    exit 1
}
$configPath = (& $spice -c | Select-Object -Last 1).Trim()
if ($LASTEXITCODE -ne 0 -or -not $configPath) { throw 'Unable to locate Spicetify config.' }
$extensions = Join-Path (Split-Path -Parent $configPath) 'Extensions'
New-Item -ItemType Directory -Force -Path $extensions | Out-Null
$source = Join-Path $PSScriptRoot 'spotify-uncensor.js'
$dest = Join-Path $extensions 'spotify-uncensor.js'
$updateDir = Join-Path $env:LOCALAPPDATA 'F_ckCencorSpotify'
New-Item -ItemType Directory -Force -Path $updateDir | Out-Null
$updateScript = Join-Path $updateDir 'update.ps1'
$archiveScript = Join-Path $updateDir 'sync-archive.ps1'
$bridgeScript = Join-Path $updateDir 'archive-bridge.ps1'
$bridgeConfig = Join-Path $updateDir 'archive-bridge.json'
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'update.ps1') -Destination $updateScript -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'sync-archive.ps1') -Destination $archiveScript -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'archive-bridge.ps1') -Destination $bridgeScript -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'catalog.json') -Destination (Join-Path $updateDir 'catalog.json') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'archive-index.json') -Destination (Join-Path $updateDir 'archive-index.json') -Force
@{spicetify=$spice;extensions=$extensions} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $updateDir 'update.json') -Encoding UTF8
if (-not (Test-Path -LiteralPath $bridgeConfig)) {
    $probe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
    $probe.Start()
    try { $port = $probe.LocalEndpoint.Port } finally { $probe.Stop() }
    $token = [Guid]::NewGuid().ToString('N') + [Guid]::NewGuid().ToString('N')
    $json = @{port=$port;token=$token} | ConvertTo-Json -Compress
    [IO.File]::WriteAllText($bridgeConfig,$json)
}
& $archiveScript -Extensions $extensions

Copy-Item -LiteralPath $source -Destination $dest -Force
& $spice config extensions spotify-uncensor-library.js
if ($LASTEXITCODE -ne 0) { throw 'Spicetify archive configuration failed.' }
& $spice config extensions spotify-uncensor.js
if ($LASTEXITCODE -ne 0) { throw 'Spicetify configuration failed.' }
& $spice -n apply
if ($LASTEXITCODE -ne 0) { throw 'Spicetify apply failed. If this is your first install, run spicetify backup apply and retry.' }

$user = [Security.Principal.WindowsIdentity]::GetCurrent()
$taskName = 'F_ckCencorSpotify Update ' + $user.User.Value
$principal = New-ScheduledTaskPrincipal -UserId $user.Name -LogonType Interactive -RunLevel Limited
$arguments = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $updateScript + '"'
$powershell = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$action = New-ScheduledTaskAction -Execute $powershell -Argument $arguments
$triggers = @(New-ScheduledTaskTrigger -AtLogOn -User $user.Name; New-ScheduledTaskTrigger -Daily -At '12:00')
$taskSettings = New-ScheduledTaskSettingsSet -StartWhenAvailable -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $triggers -Principal $principal -Settings $taskSettings -Force | Out-Null
$bridgeTask = 'F_ckCencorSpotify Archive ' + $user.User.Value
$existing = Get-ScheduledTask -TaskName $bridgeTask -ErrorAction SilentlyContinue
if ($existing -and $existing.State -eq 'Running') { Stop-ScheduledTask -InputObject $existing }
$bridgeArgs = '-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $bridgeScript + '"'
$bridgeAction = New-ScheduledTaskAction -Execute $powershell -Argument $bridgeArgs
$bridgeTrigger = New-ScheduledTaskTrigger -AtLogOn -User $user.Name
$bridgeSettings = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName $bridgeTask -Action $bridgeAction -Trigger $bridgeTrigger -Principal $principal -Settings $bridgeSettings -Force | Out-Null
Start-ScheduledTask -TaskName $bridgeTask

$port = ([IO.File]::ReadAllText($bridgeConfig) | ConvertFrom-Json).port
$bridgeReady = $false
for ($attempt=0; $attempt -lt 20; $attempt++) {
    $connection = [Net.Sockets.TcpClient]::new()
    try {
        $connection.Connect([Net.IPAddress]::Loopback,[int]$port)
        $bridgeReady = $true
        break
    } catch [Net.Sockets.SocketException] {
        Start-Sleep -Milliseconds 250
    } finally { $connection.Dispose() }
}
if (-not $bridgeReady) { throw 'Spotify Uncensor archive service did not start.' }
if (-not $NoRestart) {
    & $spice restart
    if ($LASTEXITCODE -ne 0) { throw 'Spicetify could not restart Spotify.' }
}

Write-Host "Installed. Restart Spotify if needed; click Spotify Uncensor in the top bar." -ForegroundColor Green
