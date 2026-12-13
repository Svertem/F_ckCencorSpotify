param([Parameter(Mandatory=$true)][string]$Extensions,[string]$TrackKey,[switch]$UseCache)

$ErrorActionPreference = 'Stop'
$encoding = New-Object Text.UTF8Encoding($false)
$root = $PSScriptRoot
$library = Join-Path $root 'Archive'
New-Item -ItemType Directory -Force -Path $library | Out-Null
$catalogFile = Join-Path $root 'catalog.json'
$indexFile = Join-Path $root 'archive-index.json'
$source = 'https://raw.githubusercontent.com/Svertem/F_ckCencorSpotify/main/catalog.json?archive=' +
    [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
try {
    if ($UseCache) { throw 'Use the current index first.' }
    $response = Invoke-WebRequest -UseBasicParsing -Uri $source -TimeoutSec 12
    $json = [Text.Encoding]::UTF8.GetString($response.RawContentStream.ToArray())
    $catalog = $json | ConvertFrom-Json
    if ($catalog.version -ne 1 -or $catalog.archiveSchema -ne 1 -or $null -eq $catalog.releases) {
        throw 'Invalid archive catalog.'
    }
    [IO.File]::WriteAllText($catalogFile,$json,$encoding)
} catch {
    if (-not (Test-Path -LiteralPath $catalogFile)) { throw }
    $catalog = [IO.File]::ReadAllText($catalogFile) | ConvertFrom-Json
}
$archiveIndex = $null
if (-not $UseCache) {
    try {
        $response = Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/Svertem/F_ckCencorSpotify/main/archive-index.json' -TimeoutSec 12
        $indexJson = [Text.Encoding]::UTF8.GetString($response.RawContentStream.ToArray())
        $candidate = $indexJson | ConvertFrom-Json
        if ($candidate.version -ne 1 -or $candidate.tracks.Count -lt 50) { throw 'Invalid archive index.' }
        [IO.File]::WriteAllText($indexFile,$indexJson,$encoding)
        $archiveIndex = $candidate
    } catch {}
}
if (-not $archiveIndex -and (Test-Path -LiteralPath $indexFile)) {
    $archiveIndex = [IO.File]::ReadAllText($indexFile) | ConvertFrom-Json
}

$companion = Join-Path $Extensions 'spotify-uncensor-library.js'
$folderJson = ConvertTo-Json -InputObject $library -Compress
$catalogJson = ConvertTo-Json -InputObject $catalog -Depth 12 -Compress
$scriptText = 'globalThis.__spotifyUncensorArchiveFolder = ' + $folderJson + ';' +
    'globalThis.__spotifyUncensorArchiveCatalog = ' + $catalogJson + ';'
if ($archiveIndex) {
    $scriptText += 'globalThis.__spotifyUncensorArchiveIndex = ' +
        (ConvertTo-Json -InputObject $archiveIndex -Depth 12 -Compress) + ';'
}
$bridgeFile = Join-Path $root 'archive-bridge.json'
if (Test-Path -LiteralPath $bridgeFile) {
    $scriptText += 'globalThis.__spotifyUncensorArchiveBridge = ' + [IO.File]::ReadAllText($bridgeFile) + ';'
}
if (-not (Test-Path -LiteralPath $companion) -or [IO.File]::ReadAllText($companion) -cne $scriptText) {
    [IO.File]::WriteAllText($companion,$scriptText,$encoding)
}
if (-not $TrackKey) { return }

function Write-TagFrame($stream,[string]$id,[byte[]]$payload) {
    $stream.Write([Text.Encoding]::ASCII.GetBytes($id),0,4)
    $bytes = [BitConverter]::GetBytes([int]$payload.Length)
    [Array]::Reverse($bytes)
    $stream.Write($bytes,0,4)
    $stream.WriteByte(0)
    $stream.WriteByte(0)
    $stream.Write($payload,0,$payload.Length)
}

function Write-TextFrame($stream,[string]$id,[string]$value) {
    $text = [Text.Encoding]::Unicode.GetBytes($value)
    Write-TagFrame $stream $id ([byte[]](@(1,255,254) + $text))
}

function Save-Track($entry,$release,[string]$destination) {
    $temporary = $destination + '.partial'
    $output = $null
    $tag = New-Object IO.MemoryStream
    try {
        $response = Invoke-WebRequest -UseBasicParsing -Uri $entry.audio -TimeoutSec 35 -MaximumRedirection 0
        $bytes = $response.RawContentStream.ToArray()
        if ($bytes.Length -lt 128 -or $bytes.Length -gt 40MB) { throw 'Unexpected audio file size.' }
        $offset = 0
        if ([Text.Encoding]::ASCII.GetString($bytes,0,3) -eq 'ID3') {
            $offset = 10 + ([int]$bytes[6] -shl 21) + ([int]$bytes[7] -shl 14) + ([int]$bytes[8] -shl 7) + $bytes[9]
            if ($bytes[3] -eq 4 -and ($bytes[5] -band 16)) { $offset += 10 }
        }
        if ($offset + 2 -ge $bytes.Length -or $bytes[$offset] -ne 255 -or ($bytes[$offset+1] -band 224) -ne 224) {
            throw 'The downloaded source is not MP3 audio.'
        }
        Write-TextFrame $tag 'TIT2' $entry.title
        Write-TextFrame $tag 'TPE1' $release.artistName
        Write-TextFrame $tag 'TALB' $release.title
        if ($entry.position) { Write-TextFrame $tag 'TRCK' $entry.position }
        if ($release.cover -match '^https://(?:music-avatars\.music\.yandex\.net|get-music-content\.yandex\.net|is1-ssl\.mzstatic\.com)/[^?#]+$') {
            try {
                $image = (Invoke-WebRequest -UseBasicParsing -Uri $release.cover -TimeoutSec 7).RawContentStream.ToArray()
                if ($image.Length -gt 3 -and $image.Length -le 1MB -and $image[0] -eq 255 -and $image[1] -eq 216) {
                    $prefix = [byte[]](@(0) + [Text.Encoding]::ASCII.GetBytes('image/jpeg') + @(0,3,0))
                    Write-TagFrame $tag 'APIC' ([byte[]]($prefix + $image))
                }
            } catch {}
        }
        $size = [int]$tag.Length
        $header = [byte[]]@(73,68,51,3,0,0,(($size -shr 21) -band 127),(($size -shr 14) -band 127),(($size -shr 7) -band 127),($size -band 127))
        $output = [IO.File]::Create($temporary)
        $output.Write($header,0,$header.Length)
        $tag.WriteTo($output)
        $output.Write($bytes,$offset,$bytes.Length-$offset)
        $output.Dispose()
        $output = $null
        Move-Item -LiteralPath $temporary -Destination $destination -Force
    } finally {
        if ($output) { $output.Dispose() }
        $tag.Dispose()
        if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary }
    }
}

$hasher=[Security.Cryptography.SHA256]::Create()
$found = $false
try {
    $releases = $catalog.releases
    if ($TrackKey -match '^fk-[0-9]+$') {
        $entry = $archiveIndex.tracks | Where-Object archiveId -CEQ $TrackKey | Select-Object -First 1
        if ($entry) {
            $releases = @(@{artist=$entry.artistName;artistName=$entry.artistName;title=$entry.albumName;
                cover=$entry.cover;tracks=@($entry)})
        } else { $releases = @() }
    }
    foreach ($release in $releases) {
        if (-not $release.artistName -or -not $release.title) { continue }
        foreach ($entry in $release.tracks) {
            $key=if($entry.spotify){$entry.spotify}else{$entry.archiveId}
            if ($key -cne $TrackKey) { continue }
            if (-not $entry.title -or $entry.audio -notmatch '^https://(?:raw\.githubusercontent\.com/(?:fcensor-data|Svertem)/[^#]+|cdn\.livemuz\.com/music/tracks/[0-9]+/[a-zA-Z0-9_-]+\.mp3)$') { continue }
            $identity = "$($release.artist)|$($release.title)|$($entry.title)"
            $fileId = [BitConverter]::ToString($hasher.ComputeHash($encoding.GetBytes($identity))).Replace('-','').ToLowerInvariant()
            $path = Join-Path $library ($fileId + '.mp3')
            $stamp = Join-Path $root ($fileId + '.source')
            $revision = "$($entry.audio)|$($release.artistName)|$($entry.position)|$($release.cover)"
            if (-not ((Test-Path -LiteralPath $path) -and (Test-Path -LiteralPath $stamp) -and [IO.File]::ReadAllText($stamp) -ceq $revision)) {
                Save-Track $entry $release $path
                [IO.File]::WriteAllText($stamp,$revision,$encoding)
            }
            $found = $true
            break
        }
        if ($found) { break }
    }
} finally { $hasher.Dispose() }
if (-not $found) { throw 'Archive entry is not in the approved catalog.' }
