param(
    [switch]$RunFlutter,
    [switch]$BuildAndroid,
    [switch]$BuildWeb,
    [switch]$TestFirebaseRules
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
Write-Host 'V6.44 — Unified Smart Horizons Source / Verification' -ForegroundColor Cyan
$version=(Select-String -Path '.\pubspec.yaml' -Pattern '^version:').Line
if ($version -notmatch '6\.44\.0\+250') { throw "Unexpected version: $version" }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { throw 'Node.js is required' }
Push-Location '.\backend'
try {
    npm run check
    if($LASTEXITCODE -ne 0) { throw 'Node check failed' }
    npm run postcheck
    if($LASTEXITCODE -ne 0) { throw 'Node postcheck failed' }
    npm test
    if($LASTEXITCODE -ne 0) { throw 'Node test failed' }
} finally { Pop-Location }
if($RunFlutter -or $BuildAndroid -or $BuildWeb) {
    if(-not(Get-Command flutter -ErrorAction SilentlyContinue)) { throw 'Flutter SDK not found' }
    flutter pub get
    if($LASTEXITCODE -ne 0) { throw 'Flutter pub get failed' }
    flutter analyze
    if($LASTEXITCODE -ne 0) { throw 'Flutter analyze failed' }
    flutter test
    if($LASTEXITCODE -ne 0) { throw 'Flutter test failed' }
    if($BuildAndroid) {
        flutter build apk
        if($LASTEXITCODE -ne 0) { throw 'Android APK build failed' }
    }
    if($BuildWeb) {
        flutter build web
        if($LASTEXITCODE -ne 0) { throw 'Web build failed' }
    }
} else { Write-Warning 'Flutter tests and Android/Web builds were NOT performed' }
if($TestFirebaseRules) {
    if(-not(Get-Command firebase -ErrorAction SilentlyContinue)) { throw 'Firebase CLI not found' }
    if(-not(Get-Command java -ErrorAction SilentlyContinue)) { throw 'Java required for emulator' }
    Push-Location '.\backend'
    try {
        npm run test:rules
        if($LASTEXITCODE -ne 0) { throw 'Firebase Emulator rules failed' }
    } finally { Pop-Location }
} else { Write-Warning 'Firebase Emulator rules tests were NOT performed' }
Write-Host 'Verification finished. Live OAuth, Cloud Scheduler, FCM and device QA require manual integration tests.'
