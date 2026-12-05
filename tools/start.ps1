# Starts everything needed to use the system from any device:
#   1. the API (Production mode, reachable only from this PC)
#   2. the website server (serves the web app and forwards /api to the API)
#   3. a Cloudflare quick tunnel that gives a public https link to the website
# Each runs in its own window. Close those windows to stop.
$ErrorActionPreference = 'Stop'
$root    = Split-Path -Parent $PSScriptRoot
$apiDir  = Join-Path $root 'HRHiringSystemAPI_Following_Your_Style_NET10\HRHiringSystemAPI'
$appDir  = Join-Path $root 'flutter_application_3\flutter_application_3'
$webDir  = Join-Path $appDir 'build\web'
$dataDir = Join-Path $env:LOCALAPPDATA 'HRHiring'
$apiPort = 5188
$webPort = 8080

function Write-Step($text) { Write-Host "`n>> $text" -ForegroundColor Cyan }
function Test-Port($port) { [bool](Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue) }

foreach ($tool in 'dotnet', 'node', 'cloudflared') {
  if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool is not installed or not on PATH." }
}
New-Item -ItemType Directory -Force $dataDir | Out-Null

# Signing key for login tokens: generated once on this PC and kept outside the project (never committed).
$keyFile = Join-Path $dataDir 'jwt.key'
if (-not (Test-Path $keyFile)) {
  $bytes = New-Object byte[] 48
  [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  [Convert]::ToBase64String($bytes) | Set-Content -NoNewline -Encoding ascii $keyFile
  Write-Host "Created a new token signing key in $keyFile"
}

# 1. API
Write-Step 'Starting the API'
if (Test-Port $apiPort) {
  Write-Host "Port $apiPort is already in use: assuming the API is already running." -ForegroundColor Yellow
} else {
  $env:ASPNETCORE_ENVIRONMENT = 'Production'
  $env:Jwt__Key = (Get-Content -Raw $keyFile).Trim()
  $env:ASPNETCORE_URLS = "http://127.0.0.1:$apiPort"
  Start-Process cmd -WorkingDirectory $apiDir -ArgumentList '/k', "title HR Hiring - API && dotnet run --no-launch-profile"
  Remove-Item Env:Jwt__Key
}
Write-Host 'Waiting for the API to answer (the first start can take a minute)...'
$ok = $false
for ($i = 0; $i -lt 120 -and -not $ok; $i++) {
  try { $ok = (Invoke-WebRequest "http://127.0.0.1:$apiPort/health" -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200 } catch { Start-Sleep 1 }
}
if (-not $ok) { throw 'The API did not start. Look at the "HR Hiring - API" window for the error (is SQL Server running?).' }
Write-Host 'API is healthy.' -ForegroundColor Green

# 2. Website
Write-Step 'Starting the website'
if (-not (Test-Path (Join-Path $webDir 'index.html'))) {
  Write-Host 'No web build found: building it now (takes a few minutes)...'
  Push-Location $appDir
  try { flutter build web --release --dart-define=API_SAME_ORIGIN=true } finally { Pop-Location }
}
if (Test-Port $webPort) {
  Write-Host "Port $webPort is already in use: assuming the website server is already running." -ForegroundColor Yellow
} else {
  Start-Process cmd -WorkingDirectory $root -ArgumentList '/k', "title HR Hiring - Website && node tools\serve.js `"$webDir`" $webPort http://127.0.0.1:$apiPort"
}

# 3. Public link
Write-Step 'Opening the public link (Cloudflare quick tunnel)'
$log = Join-Path $dataDir 'tunnel.log'
Remove-Item $log -ErrorAction SilentlyContinue
Start-Process cmd -ArgumentList '/k', "title HR Hiring - Public link && cloudflared tunnel --no-autoupdate --url http://127.0.0.1:$webPort --logfile `"$log`""
$url = $null
for ($i = 0; $i -lt 60 -and -not $url; $i++) {
  Start-Sleep 1
  if (Test-Path $log) {
    $m = Select-String -Path $log -Pattern 'https://[a-z0-9-]+\.trycloudflare\.com' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($m) { $url = $m.Matches[0].Value }
  }
}

Write-Host ''
Write-Host "On this PC:  http://localhost:$webPort" -ForegroundColor Green
if ($url) {
  Set-Content -Encoding utf8 (Join-Path $root 'PUBLIC_LINK.txt') $url
  try { Set-Clipboard $url } catch {}
  Write-Host "Public link (phones and other computers): $url" -ForegroundColor Green
  Write-Host '(copied to the clipboard and saved in PUBLIC_LINK.txt; it changes every time you start)'
  Start-Process $url
} else {
  Write-Host 'Could not read the public link yet. Check the "HR Hiring - Public link" window.' -ForegroundColor Yellow
  Start-Process "http://localhost:$webPort"
}
Write-Host "`nTo stop everything, close the three 'HR Hiring' windows."
