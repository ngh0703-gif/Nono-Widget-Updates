$ErrorActionPreference = 'Continue'

$AppDir = Join-Path $env:LOCALAPPDATA 'NonoWidget'
$StatusPath = Join-Path $AppDir 'status.json'
$ConnectionPath = Join-Path $AppDir 'connection.json'
$LogPath = Join-Path $AppDir 'server.log'
New-Item -ItemType Directory -Path $AppDir -Force | Out-Null

function Log([string]$t) {
    try {
        Add-Content -Path $LogPath -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $t) -Encoding UTF8
    } catch {}
}

$port = 27183
$listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Loopback, $port)
try {
    $listener.Start()
} catch {
    Log ("start failed: " + $_.Exception.Message)
    exit 2
}

Log "server started 0.3.7 on 127.0.0.1:$port"

function Send-Response($stream, [int]$code, [string]$body) {
    $status = if ($code -eq 200) { 'OK' } else { 'Bad Request' }
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($body)
    $head = "HTTP/1.1 $code $status`r`nContent-Type: application/json; charset=utf-8`r`nAccess-Control-Allow-Origin: *`r`nAccess-Control-Allow-Methods: POST, GET, OPTIONS`r`nAccess-Control-Allow-Headers: Content-Type`r`nContent-Length: $($bytes.Length)`r`nConnection: close`r`n`r`n"
    $hb = [System.Text.Encoding]::ASCII.GetBytes($head)
    $stream.Write($hb,0,$hb.Length)
    $stream.Write($bytes,0,$bytes.Length)
    $stream.Flush()
}

function Read-AsciiBody($reader, [int]$length) {
    if ($length -lt 1) { return '' }
    $chars = New-Object char[] $length
    $read = 0
    while ($read -lt $length) {
        $n = $reader.Read($chars, $read, $length - $read)
        if ($n -le 0) { break }
        $read += $n
    }
    return (New-Object string($chars,0,$read))
}

function Decode-Payload([string]$encoded) {
    $jsonBytes = [Convert]::FromBase64String($encoded)
    $json = [System.Text.Encoding]::UTF8.GetString($jsonBytes)
    return ($json | ConvertFrom-Json)
}

while ($true) {
    $client = $null
    try {
        $client = $listener.AcceptTcpClient()
        $stream = $client.GetStream()
        $reader = New-Object System.IO.StreamReader(
            $stream,
            [System.Text.Encoding]::ASCII,
            $false,
            4096,
            $true
        )

        $requestLine = $reader.ReadLine()
        if (-not $requestLine) { continue }

        $contentLength = 0
        while ($true) {
            $line = $reader.ReadLine()
            if ($null -eq $line -or $line -eq '') { break }
            if ($line -match '^Content-Length:\s*(\d+)') {
                $contentLength = [int]$matches[1]
            }
        }

        if ($requestLine.StartsWith('OPTIONS ')) {
            Send-Response $stream 200 '{"ok":true}'
            continue
        }

        if ($requestLine.StartsWith('GET /ping ')) {
            Send-Response $stream 200 '{"ok":true,"version":"0.3.7"}'
            continue
        }

        if ($requestLine.StartsWith('POST /heartbeat ')) {
            if ($contentLength -lt 1 -or $contentLength -gt 65536) {
                Send-Response $stream 400 '{"ok":false,"error":"bad_length"}'
                continue
            }
            try {
                $encoded = Read-AsciiBody $reader $contentLength
                $obj = Decode-Payload $encoded
                [ordered]@{
                    sourceUrl = [string]$obj.sourceUrl
                    updated = (Get-Date).ToString('o')
                } | ConvertTo-Json | Set-Content -Path $ConnectionPath -Encoding UTF8
                Send-Response $stream 200 '{"ok":true}'
            } catch {
                Send-Response $stream 400 '{"ok":false,"error":"bad_heartbeat"}'
                Log ("bad heartbeat: " + $_.Exception.Message)
            }
            continue
        }

        if ($requestLine.StartsWith('POST /status ')) {
            if ($contentLength -lt 1 -or $contentLength -gt 1048576) {
                Send-Response $stream 400 '{"ok":false,"error":"bad_length"}'
                continue
            }
            try {
                $encoded = Read-AsciiBody $reader $contentLength
                $obj = Decode-Payload $encoded
                $raw = [string]$obj.raw
                if ([string]::IsNullOrWhiteSpace($raw)) {
                    Send-Response $stream 400 '{"ok":false,"error":"empty_status"}'
                    continue
                }
                $summary=@()
                try { $summary=@($obj.summary) } catch {}
                [ordered]@{
                    raw = $raw
                    summary = $summary
                    sourceUrl = [string]$obj.sourceUrl
                    updated = (Get-Date).ToString('o')
                } | ConvertTo-Json -Depth 6 | Set-Content -Path $StatusPath -Encoding UTF8

                [ordered]@{
                    sourceUrl = [string]$obj.sourceUrl
                    updated = (Get-Date).ToString('o')
                } | ConvertTo-Json | Set-Content -Path $ConnectionPath -Encoding UTF8

                Send-Response $stream 200 '{"ok":true}'
                Log 'full answer updated'
            } catch {
                Send-Response $stream 400 '{"ok":false,"error":"bad_payload"}'
                Log ("bad payload: " + $_.Exception.Message)
            }
            continue
        }

        Send-Response $stream 400 '{"ok":false,"error":"unknown_request"}'
    } catch {
        Log ("loop error: " + $_.Exception.Message)
    } finally {
        if ($null -ne $client) {
            try { $client.Close() } catch {}
        }
    }
}
