param([switch]$BuildAndroid,[switch]$BuildWeb,[switch]$TestFirebaseRules)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Push-Location $PSScriptRoot
try {
  if (!(Test-Path 'pubspec.yaml')) {throw 'Project root is not accessible.'}
  if (!(Get-Command npm -ErrorAction SilentlyContinue)) {throw 'Node and npm required.'}
  Push-Location backend
  try {
    npm ci
    if ($LASTEXITCODE -ne 0) {throw 'npm ci failed'}
    npm run check
    if ($LASTEXITCODE -ne 0) {throw 'npm run check failed'}
    npm run postcheck
    if ($LASTEXITCODE -ne 0) {throw 'npm postcheck failed'}
    npm test
    if ($LASTEXITCODE -ne 0) {throw 'Node tests failed'}
    npm run bench:calendar
    if ($LASTEXITCODE -ne 0) {throw 'CPU synthetic benchmark failed'}
    if ($TestFirebaseRules) {
      npm run test:rules
      if ($LASTEXITCODE -ne 0) {throw 'Firebase emulator rules tests failed'}
    }
  } finally {Pop-Location}
  if (!(Get-Command flutter -ErrorAction SilentlyContinue)) {
    Write-Warning 'Flutter SDK unavailable. Flutter code and release builds NOT verified.'
  } else {
    flutter pub get
    if ($LASTEXITCODE -ne 0) {throw 'flutter pub get failed'}
    flutter analyze
    if ($LASTEXITCODE -ne 0) {throw 'flutter analyze failed'}
    flutter test
    if ($LASTEXITCODE -ne 0) {throw 'flutter test failed'}
    if ($BuildWeb) {flutter build web; if ($LASTEXITCODE -ne 0) {throw 'Web build failed'}}
    if ($BuildAndroid) {flutter build apk; if ($LASTEXITCODE -ne 0) {throw 'APK build failed'}}
  }
  Write-Host 'Selected verification passed. Live OAuth, FCM delivery, real devices and cloud costs require separate QA.'
} finally {Pop-Location}
