param(
  [string]$ApiBaseUrl = "https://student-management-system-mern-mnmr.onrender.com/api/v1",
  [string]$UpdateManifestUrl = "",
  [string]$ReleaseBaseUrl = "",
  [string]$AllowedUpdateHosts = "",
  [switch]$Mandatory,
  [switch]$SecurityUpdate,
  [string]$MinSupportedVersion = "",
  [string[]]$ReleaseNotes = @("Production Windows release of OJD SMS ERP."),
  [string]$OutputDir = ""
)

$ErrorActionPreference = "Stop"

$RepoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$AppDir = Join-Path $RepoRoot "ojdsms_app"
$PubspecPath = Join-Path $AppDir "pubspec.yaml"
$IssPath = Join-Path $AppDir "windows\installer\OJD_SMS_ERP.iss"
if ([string]::IsNullOrWhiteSpace($OutputDir)) {
  $OutputDir = Join-Path $RepoRoot "applications\windows"
}

if (-not (Test-Path $PubspecPath)) {
  throw "pubspec.yaml not found at $PubspecPath"
}

# Read version+build from pubspec.yaml
$VersionLine = Select-String -Path $PubspecPath -Pattern '^version:\s*([^\s]+)' | Select-Object -First 1
if (-not $VersionLine) {
  throw "Could not find version in pubspec.yaml"
}
$FullVersion = $VersionLine.Matches[0].Groups[1].Value.Trim()
$VersionParts = $FullVersion -split '\+'
$AppVersion = $VersionParts[0]
$BuildNumber = if ($VersionParts.Count -gt 1) { [int]$VersionParts[1] } else { 1 }

Write-Host "==> Building OJD SMS ERP v$AppVersion+$BuildNumber" -ForegroundColor Cyan

# Locate Inno Setup Compiler
$IsccCandidates = @(
  "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe",
  "C:\Program Files (x86)\Inno Setup 6\ISCC.exe",
  "C:\Program Files\Inno Setup 6\ISCC.exe"
)
$IsccPath = $IsccCandidates | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $IsccPath) {
  $cmd = Get-Command iscc -ErrorAction SilentlyContinue
  if ($cmd) { $IsccPath = $cmd.Source }
}
if (-not $IsccPath) {
  throw "Inno Setup 6 (ISCC.exe) not found. Install via: winget install JRSoftware.InnoSetup --scope user"
}

# Build Flutter Windows Release
Push-Location $AppDir
try {
  flutter pub get
  if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed" }

  $DartDefines = @(
    "--dart-define=API_BASE_URL=$ApiBaseUrl",
    "--dart-define=APP_VERSION=$AppVersion",
    "--dart-define=APP_BUILD=$BuildNumber"
  )
  if (-not [string]::IsNullOrWhiteSpace($UpdateManifestUrl)) {
    $DartDefines += "--dart-define=UPDATE_MANIFEST_URL=$UpdateManifestUrl"
  }
  if (-not [string]::IsNullOrWhiteSpace($AllowedUpdateHosts)) {
    $DartDefines += "--dart-define=UPDATE_ALLOWED_HOSTS=$AllowedUpdateHosts"
  }

  Write-Host "==> Running flutter build windows --release" -ForegroundColor Cyan
  & flutter build windows --release @DartDefines
  if ($LASTEXITCODE -ne 0) { throw "flutter build windows --release failed" }
}
finally {
  Pop-Location
}

$ReleaseDir = Join-Path $AppDir "build\windows\x64\runner\Release"
if (-not (Test-Path (Join-Path $ReleaseDir "OJD_SMS_ERP.exe"))) {
  throw "Expected binary not found at $ReleaseDir\OJD_SMS_ERP.exe"
}

# Stage official Visual C++ CRT redistributable DLLs if available (prevents VCRUNTIME140.dll errors)
# Prefer standard desktop x64\Microsoft.VC*.CRT over onecore variants.
$VsRedistSearch = Get-ChildItem -Path "C:\Program Files (x86)\Microsoft Visual Studio", "C:\Program Files\Microsoft Visual Studio" -Filter "vcruntime140.dll" -Recurse -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName -match 'CRT' -and $_.FullName -match 'x64' -and $_.FullName -notmatch 'onecore' } |
  Select-Object -First 1
if ($VsRedistSearch) {
  $CrtDir = $VsRedistSearch.Directory.FullName
  Write-Host "==> Bundling VC++ CRT DLLs from $CrtDir" -ForegroundColor Cyan
  Copy-Item -Path (Join-Path $CrtDir "*.dll") -Destination $ReleaseDir -Force
}

# Ensure output directory exists
New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

# Compile Inno Setup installer
Write-Host "==> Compiling Windows installer via Inno Setup" -ForegroundColor Cyan
& $IsccPath "/DAppVersion=$AppVersion" "/DBuildDir=$ReleaseDir" "/DOutputDir=$OutputDir" $IssPath
if ($LASTEXITCODE -ne 0) { throw "Inno Setup compilation failed" }

$InstallerName = "OJD_SMS_ERP_Setup_$AppVersion.exe"
$InstallerPath = Join-Path $OutputDir $InstallerName
if (-not (Test-Path $InstallerPath)) {
  throw "Installer was not generated at $InstallerPath"
}

# Compute SHA-256 and file size
$Hash = (Get-FileHash -Path $InstallerPath -Algorithm SHA256).Hash.ToLower()
$FileSize = (Get-Item $InstallerPath).Length
$ShaFile = "$InstallerPath.sha256"
Set-Content -Path $ShaFile -Value "$Hash  $InstallerName" -Encoding ASCII

# Build update manifest (latest.json)
$DownloadUrl = if (-not [string]::IsNullOrWhiteSpace($ReleaseBaseUrl)) {
  "$($ReleaseBaseUrl.TrimEnd('/'))/$InstallerName"
} else {
  "https://github.com/OWNER/REPO/releases/download/v$AppVersion/$InstallerName"
}

$Manifest = [ordered]@{
  version = $AppVersion
  buildNumber = $BuildNumber
  mandatory = [bool]$Mandatory
  isSecurityUpdate = [bool]$SecurityUpdate
  minSupportedVersion = if ([string]::IsNullOrWhiteSpace($MinSupportedVersion)) { $AppVersion } else { $MinSupportedVersion }
  releaseDate = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
  title = "OJD SMS ERP v$AppVersion"
  releaseNotes = $ReleaseNotes
  downloadUrl = $DownloadUrl
  sha256 = $Hash
  fileSize = $FileSize
  platform = "windows-x64"
}

$ManifestPath = Join-Path $OutputDir "latest.json"
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($ManifestPath, ($Manifest | ConvertTo-Json -Depth 4), $Utf8NoBom)

Write-Host ""
Write-Host "Build completed successfully!" -ForegroundColor Green
Write-Host "  Installer : $InstallerPath ($([math]::Round($FileSize / 1MB, 2)) MB)"
Write-Host "  SHA-256   : $Hash"
Write-Host "  Checksum  : $ShaFile"
Write-Host "  Manifest  : $ManifestPath"

