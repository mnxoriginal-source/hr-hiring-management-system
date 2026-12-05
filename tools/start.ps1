# One-click start for the HR Hiring Management System. Works on this PC or a new one:
#   0. checks the required programs (.NET 10 SDK, Node.js, cloudflared) and offers to install missing ones
#   1. finds a SQL Server on this PC (default instance, SQLEXPRESS or LocalDB) and offers to install one if none
#   2. starts the API (Production mode, reachable only from this PC); it creates/updates the database itself
#      and, when the database has no Admin yet, creates the first Admin account (login saved in ADMIN_LOGIN.txt)
#   3. starts the website server (web app + /api forwarding + the Android app download)
#   4. opens a Cloudflare quick tunnel: a public https link for phones and other computers
# Each server runs in its own window. Close those windows to stop.
$ErrorActionPreference = 'Stop'
$root    = Split-Path -Parent $PSScriptRoot
$apiDir  = Join-Path $root 'HRHiringSystemAPI_Following_Your_Style_NET10\HRHiringSystemAPI'
$appDir  = Join-Path $root 'flutter_application_3\flutter_application_3'
$dataDir = Join-Path $env:LOCALAPPDATA 'HRHiring'
$apiPort = 5188
$webPort = 8080
$dbName  = 'HRHiringManagementDB'

function Write-Step($text) { Write-Host "`n>> $text" -ForegroundColor Cyan }
function Write-Warn($text) { Write-Host $text -ForegroundColor Yellow }
function Test-Port($port) { [bool](Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue) }
function Update-Path {
  $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}
function Confirm-Install($what) {
  $answer = Read-Host "$what Install it now? (Y/N)"
  return $answer -match '^\s*(y|yes)\s*$'
}
function Install-WithWinget([string[]]$ids) {
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw 'winget (App Installer) is not available. Install the missing programs by hand, then run this again.'
  }
  foreach ($id in $ids) {
    Write-Host "Installing $id ..."
    winget install --id $id --exact --silent --accept-package-agreements --accept-source-agreements
  }
  Update-Path
}

New-Item -ItemType Directory -Force $dataDir | Out-Null

# 0. Required programs ---------------------------------------------------------------------------------------
Write-Step 'Checking required programs'
$missing = @()
$hasDotnet10 = $false
if (Get-Command dotnet -ErrorAction SilentlyContinue) { $hasDotnet10 = [bool]((dotnet --list-sdks) -match '^(1\d|[2-9]\d)\.') } # .NET SDK 10 or newer
if (-not $hasDotnet10) { $missing += [pscustomobject]@{ Name = '.NET 10 SDK'; Id = 'Microsoft.DotNet.SDK.10' } }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { $missing += [pscustomobject]@{ Name = 'Node.js'; Id = 'OpenJS.NodeJS.LTS' } }
if (-not (Get-Command cloudflared -ErrorAction SilentlyContinue)) { $missing += [pscustomobject]@{ Name = 'cloudflared'; Id = 'Cloudflare.cloudflared' } }
if ($missing.Count -gt 0) {
  $names = ($missing | ForEach-Object Name) -join ', '
  if (-not (Confirm-Install "Missing: $names.")) { throw "Install $names, then run this again." }
  Install-WithWinget ($missing | ForEach-Object Id)
  foreach ($tool in 'dotnet', 'node', 'cloudflared') {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) { throw "$tool is still not available. Close this window and run START_HR_HIRING.cmd again." }
  }
}
Write-Host 'All required programs are installed.' -ForegroundColor Green

# 1. SQL Server ----------------------------------------------------------------------------------------------
Write-Step 'Finding SQL Server'
function Test-Sql($server) {
  try {
    $c = New-Object System.Data.SqlClient.SqlConnection "Server=$server;Database=master;Integrated Security=True;Connect Timeout=5"
    $c.Open(); $c.Close(); return $true
  } catch { return $false }
}
function Start-SqlServices {
  foreach ($name in 'MSSQLSERVER', 'MSSQL$SQLEXPRESS') {
    $svc = Get-Service -Name $name -ErrorAction SilentlyContinue
    if ($svc -and $svc.Status -ne 'Running') {
      try { Start-Service $name; Write-Host "Started the $name service." } catch { Write-Warn "The $name service is stopped and could not be started (try running as administrator)." }
    }
  }
  if (Get-Command sqllocaldb -ErrorAction SilentlyContinue) { sqllocaldb start MSSQLLocalDB 2>$null | Out-Null }
}
$sqlFile = Join-Path $dataDir 'sql-server.txt'
$candidates = @()
if ($env:HRHIRING_SQL) { $candidates += $env:HRHIRING_SQL }
if (Test-Path $sqlFile) { $candidates += (Get-Content -Raw $sqlFile).Trim() }
$candidates += '.', '.\SQLEXPRESS', '(localdb)\MSSQLLocalDB'
Start-SqlServices
$sqlServer = $candidates | Where-Object { $_ } | Select-Object -Unique | Where-Object { Test-Sql $_ } | Select-Object -First 1
if (-not $sqlServer) {
  if (-not (Confirm-Install 'No SQL Server was found on this PC. SQL Server 2022 Express (free) is needed.')) {
    throw 'Install SQL Server (Express is enough), then run this again.'
  }
  Install-WithWinget @('Microsoft.SQLServer.2022.Express')
  Start-SqlServices
  $sqlServer = '.\SQLEXPRESS', '.', '(localdb)\MSSQLLocalDB' | Where-Object { Test-Sql $_ } | Select-Object -First 1
  if (-not $sqlServer) { throw 'SQL Server was installed but does not answer yet. Restart the PC and run this again.' }
}
Set-Content -Encoding ascii $sqlFile $sqlServer
Write-Host "Using SQL Server: $sqlServer (database $dbName; created automatically if it does not exist)" -ForegroundColor Green

# Signing key for login tokens: generated once on this PC and kept outside the project (never committed).
$keyFile = Join-Path $dataDir 'jwt.key'
if (-not (Test-Path $keyFile)) {
  $bytes = New-Object byte[] 48
  [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  [Convert]::ToBase64String($bytes) | Set-Content -NoNewline -Encoding ascii $keyFile
  Write-Host "Created a new token signing key in $keyFile"
}

# First Admin for an empty database: a login generated once on this PC. The API uses it only when the
# database has no Admin yet; an existing Admin is never changed.
$adminFile = Join-Path $dataDir 'first-admin.json'
if (-not (Test-Path $adminFile)) {
  $chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
  $b = New-Object byte[] 12; [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
  $pw = 'Ad' + (-join ($b | ForEach-Object { $chars[$_ % $chars.Length] })) + '9!'
  @{ email = 'admin@hrhiring.test'; password = $pw } | ConvertTo-Json | Set-Content -Encoding utf8 $adminFile
}
$firstAdmin = Get-Content -Raw $adminFile | ConvertFrom-Json

# 2. API -----------------------------------------------------------------------------------------------------
Write-Step 'Starting the API'
if (Test-Port $apiPort) {
  Write-Warn "Port $apiPort is already in use: assuming the API is already running."
} else {
  $env:ASPNETCORE_ENVIRONMENT = 'Production'
  $env:ASPNETCORE_URLS = "http://127.0.0.1:$apiPort"
  $env:ConnectionStrings__DefaultConnection = "Data Source=$sqlServer;Initial Catalog=$dbName;Integrated Security=True;Encrypt=False;TrustServerCertificate=True"
  $env:Jwt__Key = (Get-Content -Raw $keyFile).Trim()
  $env:Seed__AdminEmail = $firstAdmin.email
  $env:Seed__AdminPassword = $firstAdmin.password
  Start-Process cmd -WorkingDirectory $apiDir -ArgumentList '/k', "title HR Hiring - API && dotnet run --no-launch-profile"
  Remove-Item Env:Jwt__Key, Env:Seed__AdminPassword, Env:Seed__AdminEmail
}
Write-Host 'Waiting for the API to answer (the first start on a new PC can take a few minutes)...'
$ok = $false
for ($i = 0; $i -lt 300 -and -not $ok; $i++) {
  try { $ok = (Invoke-WebRequest "http://127.0.0.1:$apiPort/health" -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200 } catch { Start-Sleep 1 }
}
if (-not $ok) { throw 'The API did not start. Look at the "HR Hiring - API" window for the error.' }
Write-Host 'API is healthy.' -ForegroundColor Green

# Was the first Admin created from this PC's generated login? (Only then is it shown.)
$adminLoginFile = Join-Path $root 'ADMIN_LOGIN.txt'
$adminWorks = $false
$adminIsNew = -not (Test-Path $adminLoginFile)
try {
  $body = @{ email = $firstAdmin.email; password = $firstAdmin.password } | ConvertTo-Json
  $null = Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$apiPort/api/auth/login" -ContentType 'application/json' -Body $body
  $adminWorks = $true
} catch {}
if ($adminWorks) {
  @"
HR Hiring Management System - Admin login (keep private; this file is not uploaded to GitHub)
Email:    $($firstAdmin.email)
Password: $($firstAdmin.password)
At the first sign-in you are asked to choose your own password; after that use your new password
(this file is not updated). Then add HR accounts from "HR team".
"@ | Set-Content -Encoding utf8 $adminLoginFile
}

# 3. Website -------------------------------------------------------------------------------------------------
Write-Step 'Starting the website'
# Use the newest web app: a fresh Flutter build if there is one, otherwise the ready-made copy in release\web.
$webDirs = @((Join-Path $appDir 'build\web'), (Join-Path $root 'release\web')) |
  Where-Object { Test-Path (Join-Path $_ 'main.dart.js') } |
  Sort-Object { (Get-Item (Join-Path $_ 'main.dart.js')).LastWriteTime } -Descending
$webDir = $webDirs | Select-Object -First 1
if (-not $webDir) {
  if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'The web app files are missing (release\web) and Flutter is not installed to build them.' }
  Write-Host 'No web build found: building it now (takes a few minutes)...'
  Push-Location $appDir
  try { flutter build web --release --dart-define=API_SAME_ORIGIN=true } finally { Pop-Location }
  $webDir = Join-Path $appDir 'build\web'
}
if (Test-Port $webPort) {
  Write-Warn "Port $webPort is already in use: assuming the website server is already running."
} else {
  Start-Process cmd -WorkingDirectory $root -ArgumentList '/k', "title HR Hiring - Website && node tools\serve.js `"$webDir`" $webPort http://127.0.0.1:$apiPort"
}

# 4. Public link ---------------------------------------------------------------------------------------------
Write-Step 'Opening the public link (Cloudflare quick tunnel)'
$log = Join-Path $dataDir 'tunnel.log'
Get-CimInstance Win32_Process -Filter "Name='cloudflared.exe'" -ErrorAction SilentlyContinue |
  Where-Object { $_.CommandLine -like "*127.0.0.1:$webPort*" } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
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
# A brand-new link takes a little while to answer worldwide.
if ($url) {
  for ($i = 0; $i -lt 30; $i++) {
    try { if ((Invoke-WebRequest "$url/health" -UseBasicParsing -TimeoutSec 5).StatusCode -eq 200) { break } } catch { Start-Sleep 2 }
  }
}

# Summary ----------------------------------------------------------------------------------------------------
$apk = Test-Path (Join-Path $root 'release\HR-Hiring.apk')
Write-Host ''
Write-Host '==================================================================' -ForegroundColor Green
Write-Host "  On this PC:          http://localhost:$webPort" -ForegroundColor Green
if ($url) {
  Write-Host "  Website (any device): $url" -ForegroundColor Green
  if ($apk) { Write-Host "  Android app (APK):   $url/HR-Hiring.apk" -ForegroundColor Green }
  Write-Host "  In the phone app, tap 'Connect to server' and paste: $url" -ForegroundColor Green
} else {
  Write-Warn '  Could not read the public link yet. Check the "HR Hiring - Public link" window.'
}
if ($adminWorks) { Write-Host "  Admin login:          see ADMIN_LOGIN.txt  ($($firstAdmin.email))" -ForegroundColor Green }
else { Write-Host '  Admin login:          this database already had an Admin; use that account.' -ForegroundColor Green }
Write-Host '==================================================================' -ForegroundColor Green

if ($url) {
  $lines = @("Website: $url")
  if ($apk) { $lines += "Android app (APK): $url/HR-Hiring.apk" }
  $lines += "Phone app server link: $url", '(The link changes every time START_HR_HIRING.cmd runs.)'
  Set-Content -Encoding utf8 (Join-Path $root 'PUBLIC_LINK.txt') $lines
  try { Set-Clipboard $url } catch {}
  Write-Host '(The website link is copied to the clipboard and saved in PUBLIC_LINK.txt. It changes on every start.)'
  Start-Process $url
} else {
  Start-Process "http://localhost:$webPort"
}
if ($adminWorks -and $adminIsNew) { Start-Process notepad $adminLoginFile }
Write-Host "`nTo stop everything, close the three 'HR Hiring' windows."
