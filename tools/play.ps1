# Starts a Stormbound Isles game night on this PC: builds the web app if the code changed,
# starts the game server, and prints the addresses to open on phones and laptops.
#
#   play.bat              friends on the same Wi-Fi
#   play.bat -Internet    also a public https address (Cloudflare quick tunnel), for friends elsewhere
#   play.bat -Port 9000   another port (default 8080)
#   play.bat -Rebuild     rebuild the web app even if nothing changed
#
# Stop with Ctrl+C: rooms in progress are saved and come back the next time you start.
param(
  [int]$Port = 8080,
  [switch]$Internet,
  [switch]$Rebuild
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
# One Flutter package at the repo root: the app, the engine (lib/core) and the server (bin/server.dart).
$client = $root
$server = $root
$web = Join-Path $root 'build\web'

function Say($text, $color = 'Gray') { Write-Host $text -ForegroundColor $color }

foreach ($tool in 'flutter', 'dart') {
  if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
    Say "Could not find '$tool'. Install Flutter (it includes Dart) and make sure it is on PATH." Red
    exit 1
  }
}

# ---- 1. The web app: rebuild only when the code changed since the last build ----------------
$sources = @(
  (Join-Path $client 'lib'), (Join-Path $client 'web'), (Join-Path $client 'assets'),
  (Join-Path $client 'pubspec.yaml')
)
$newest = $sources | ForEach-Object { Get-ChildItem $_ -Recurse -File -ErrorAction SilentlyContinue } |
  Sort-Object LastWriteTime -Descending | Select-Object -First 1
$stamp = Join-Path $web 'index.html'
$fonts = Join-Path $web 'assets\FontManifest.json'
$stale = $Rebuild -or -not (Test-Path $stamp) -or -not (Test-Path $fonts) -or
  ($newest -and $newest.LastWriteTime -gt (Get-Item $stamp).LastWriteTime)
if ($stale) {
  Say 'Building the web app (a minute or two)...' Cyan
  Push-Location $client
  try {
    # A clean build: incremental web builds can drop the font list.
    flutter clean | Out-Null
    flutter build web --release
    if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed' }
  } finally {
    Pop-Location
  }
  if (-not (Test-Path $fonts)) { Say 'The build has no FontManifest.json; run play.bat -Rebuild.' Red; exit 1 }
} else {
  Say 'Web app is up to date.' DarkGray
}

# ---- 2. Is the port free? --------------------------------------------------------------------
if (Get-NetTCPConnection -LocalPort $Port -State Listen -ErrorAction SilentlyContinue) {
  Say "Port $Port is already in use (is a game server already running?). Try: play.bat -Port 9000" Red
  exit 1
}

# ---- 3. Optional: a public address through a Cloudflare quick tunnel -------------------------
$tunnel = $null
if ($Internet) {
  $cf = Get-Command cloudflared -ErrorAction SilentlyContinue
  $cfPath = if ($cf) { $cf.Source } else { Join-Path $root 'tools\bin\cloudflared.exe' }
  if (-not (Test-Path $cfPath)) {
    Say 'cloudflared is not installed, so there is no internet address this time.' Yellow
    Say '  Install it once with:  winget install --id Cloudflare.cloudflared' Yellow
    Say '  (or put cloudflared.exe in tools\bin\). Same-Wi-Fi play still works.' Yellow
  } else {
    # A tunnel left over from a window closed without Ctrl+C would otherwise keep running.
    Get-Process cloudflared -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $cfPath } |
      Stop-Process -Force -ErrorAction SilentlyContinue
    $log = Join-Path $env:TEMP "stormbound-tunnel-$Port.log"
    Remove-Item $log -ErrorAction SilentlyContinue
    # http2 works on networks that block the UDP the default protocol needs (college Wi-Fi).
    $tunnel = Start-Process $cfPath -ArgumentList 'tunnel', '--url', "http://localhost:$Port", '--protocol', 'http2' `
      -RedirectStandardError $log -WindowStyle Hidden -PassThru
  }
}

# ---- 4. Addresses to share ---------------------------------------------------------------------
$ips = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
  Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' } |
  Select-Object -ExpandProperty IPAddress
Say ''
Say '================ Stormbound Isles ================' Green
Say "On this PC:        http://localhost:$Port" White
foreach ($ip in $ips) { Say "Same Wi-Fi:        http://${ip}:$Port" White }

# The tunnel gives its address after a few seconds (it does not need the server running yet).
if ($tunnel) {
  Say 'Asking Cloudflare for an internet address...' DarkGray
  $url = $null
  for ($i = 0; $i -lt 40 -and -not $url -and -not $tunnel.HasExited; $i++) {
    Start-Sleep -Seconds 1
    if (Test-Path $log) {
      $m = Select-String -Path $log -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' | Select-Object -First 1
      if ($m) { $url = $m.Matches[0].Value }
    }
  }
  if ($url) {
    Say "Internet address:  $url" Green
    Say '  Send it to friends elsewhere. It changes every time you start, and needs this PC on.' DarkGray
  } else {
    Say "The tunnel gave no address (see $log). Same-Wi-Fi play still works." Yellow
  }
}
Say ''
Say 'Open the address, choose Play online, create a room and share its code or join link.' Gray
Say 'If phones cannot connect, allow "dart" through the Windows firewall when it asks.' DarkGray
Say 'Stop with Ctrl+C. Rooms in progress are saved and come back next time.' DarkGray
Say '==================================================' Green
Say ''

try {
  Push-Location $server
  dart run bin/server.dart --port $Port --web $web
} finally {
  Pop-Location
  if ($tunnel -and -not $tunnel.HasExited) { Stop-Process -Id $tunnel.Id -Force -ErrorAction SilentlyContinue }
}
