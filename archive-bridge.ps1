$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$config = [IO.File]::ReadAllText((Join-Path $root 'update.json')) | ConvertFrom-Json
$bridge = [IO.File]::ReadAllText((Join-Path $root 'archive-bridge.json')) | ConvertFrom-Json
$origin = 'https://xpui.app.spotify.com'
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,[int]$bridge.port)

function Send-Response($stream,[string]$status,[string]$allowOrigin,[string]$body='') {
    $payload = [Text.Encoding]::UTF8.GetBytes($body)
    $headers = "HTTP/1.1 $status`r`nConnection: close`r`nContent-Length: $($payload.Length)`r`n"
    if ($payload.Length) { $headers += "Content-Type: application/json; charset=utf-8`r`n" }
    if ($allowOrigin) {
        $headers += "Access-Control-Allow-Origin: $allowOrigin`r`nAccess-Control-Allow-Methods: POST, OPTIONS`r`n"
        $headers += "Access-Control-Allow-Headers: Content-Type`r`nAccess-Control-Allow-Private-Network: true`r`n"
    }
    $bytes = [Text.Encoding]::ASCII.GetBytes($headers + "`r`n")
    $stream.Write($bytes,0,$bytes.Length)
    if ($payload.Length) { $stream.Write($payload,0,$payload.Length) }
}

function Get-UpdateStatus([bool]$start) {
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $task = Get-ScheduledTask -TaskName "F_ckCencorSpotify Update $sid"
    $running = $task.State -in @('Running','Queued')
    $receipt = $null
    $statusPath = Join-Path $root 'update-status.json'
    if ([IO.File]::Exists($statusPath)) {
        $receipt = [IO.File]::ReadAllText($statusPath) | ConvertFrom-Json
    }
    if ($start -and -not $running) {
        Start-ScheduledTask -InputObject $task
        $running = $true
    }
    @{running=$running;receipt=$receipt} | ConvertTo-Json -Depth 3 -Compress
}

$listener.Start()
try {
    while ($true) {
        $client = $listener.AcceptTcpClient()
        try {
            $stream = $client.GetStream()
            $stream.ReadTimeout = 4000
            $stream.WriteTimeout = 4000
            $reader = [IO.StreamReader]::new($stream,[Text.Encoding]::UTF8,$false,1024,$true)
            $request = $reader.ReadLine()
            $headers = @{}
            for ($n=0; $n -lt 32; $n++) {
                $line = $reader.ReadLine()
                if (-not $line) { break }
                if ($line.Length -gt 2048 -or $line -notmatch '^([A-Za-z0-9-]+):\s*(.*)$') { throw 'Invalid header.' }
                $headers[$Matches[1]] = $Matches[2]
            }
            if ($n -eq 32 -or $headers.Host -cne "127.0.0.1:$($bridge.port)" -or $headers.Origin -cne $origin) {
                Send-Response $stream '403 Forbidden' ''
                continue
            }
            if ($request -match '^OPTIONS /(?:archive|update) HTTP/1\.[01]$') {
                Send-Response $stream '204 No Content' $origin
                continue
            }
            $length=0
            $endpoint = [regex]::Match($request,'^POST /(archive|update) HTTP/1\.[01]$')
            if (-not $endpoint.Success -or
                -not [int]::TryParse($headers['Content-Length'],[ref]$length) -or $length -lt 1 -or $length -gt 512) {
                Send-Response $stream '400 Bad Request' $origin
                continue
            }
            $route = $endpoint.Groups[1].Value
            $chars = New-Object char[] $length
            if ($reader.ReadBlock($chars,0,$length) -ne $length) { throw 'Incomplete request.' }
            $body = (-join $chars) | ConvertFrom-Json
            if ($body.token -cne $bridge.token) {
                Send-Response $stream '403 Forbidden' $origin
                continue
            }
            if ($route -eq 'update') {
                $status = Get-UpdateStatus ($body.start -is [bool] -and $body.start)
                Send-Response $stream '200 OK' $origin $status
                continue
            }
            if ($body.key -notmatch '^(?:spotify:track:[A-Za-z0-9]{22}|[a-z0-9][a-z0-9._-]{0,80})$') {
                Send-Response $stream '400 Bad Request' $origin
                continue
            }
            $sync = Join-Path $root 'sync-archive.ps1'
            try { & $sync -Extensions $config.extensions -TrackKey $body.key -UseCache }
            catch { & $sync -Extensions $config.extensions -TrackKey $body.key }
            Send-Response $stream '204 No Content' $origin
        } catch {
            if ($stream) { try { Send-Response $stream '502 Bad Gateway' $origin } catch {} }
        } finally {
            $client.Dispose()
            $stream = $null
        }
    }
} finally { $listener.Stop() }
