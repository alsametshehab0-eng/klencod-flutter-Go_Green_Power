[CmdletBinding()]
param(
    [switch]$SkipPubGet,
    [switch]$SkipTests,
    [switch]$BuildRelease,
    [string]$ArcGisApiKey
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = Split-Path -Parent $PSScriptRoot
$MobileRoot = Join-Path $ProjectRoot 'apps/mobile'

function Invoke-Checked {
    param([string]$Label, [scriptblock]$Command)
    Write-Host "`n=== $Label ===" -ForegroundColor Cyan
    & $Command
    if ($LASTEXITCODE -ne 0) {
        throw "$Label failed with exit code $LASTEXITCODE. Fix the reported issue before continuing."
    }
}

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    throw 'Flutter SDK is not on PATH. Install Flutter, add <flutter-sdk>\bin to PATH, reopen PowerShell, then rerun this script.'
}
if (-not (Get-Command java -ErrorAction SilentlyContinue)) {
    throw 'Java was not found. Install a supported JDK (17 or newer) and add it to PATH.'
}

Push-Location $MobileRoot
try {
    Invoke-Checked 'Flutter SDK information' { flutter --version }
    Invoke-Checked 'Flutter doctor' { flutter doctor -v }

    if (-not $SkipPubGet) {
        Invoke-Checked 'Resolve Flutter dependencies' { flutter pub get }
    }

    Invoke-Checked 'Dart static analysis' { flutter analyze }

    if (-not $SkipTests) {
        Invoke-Checked 'Flutter tests' { flutter test }
    }

    $BuildArgs = @('build', 'apk')
    if ($BuildRelease) { $BuildArgs += '--release' } else { $BuildArgs += '--debug' }
    if ($ArcGisApiKey) { $BuildArgs += "--dart-define=ARCGIS_API_KEY=$ArcGisApiKey" }
    Invoke-Checked 'Android APK build' { flutter @BuildArgs }

    $Variant = if ($BuildRelease) { 'release' } else { 'debug' }
    $ApkPath = Join-Path $MobileRoot "build/app/outputs/flutter-apk/app-$Variant.apk"
    if (-not (Test-Path $ApkPath)) { throw "Build command succeeded but APK was not found at: $ApkPath" }

    Write-Host "`nVerification completed. APK: $ApkPath" -ForegroundColor Green
    Get-Item $ApkPath | Select-Object FullName, Length, LastWriteTime
} finally {
    Pop-Location
}
