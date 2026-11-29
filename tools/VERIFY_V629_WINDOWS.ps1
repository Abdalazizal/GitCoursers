param(
  [switch]$BuildWeb,
  [switch]$BuildAndroid,
  [switch]$EmulatorRules
)
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
Write-Host 'SHCA V6.29 — independent lesson and course completion verification' -ForegroundColor Cyan
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter SDK غير متوفر. ثبت Flutter وشغّل flutter doctor ثم أعد الفحص.'
}
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'flutter test failed' }
Push-Location backend
try {
  npm run check
  if ($LASTEXITCODE -ne 0) { throw 'npm check failed' }
  npm test
  if ($LASTEXITCODE -ne 0) { throw 'npm test failed' }
  if ($EmulatorRules) {
    npm run test:rules
    if ($LASTEXITCODE -ne 0) { throw 'Firebase rules test failed' }
  }
} finally { Pop-Location }
if ($BuildWeb) {
  flutter build web --release
  if ($LASTEXITCODE -ne 0) { throw 'Web build failed' }
}
if ($BuildAndroid) {
  flutter build apk --release
  if ($LASTEXITCODE -ne 0) { throw 'Android build failed' }
}
Write-Host 'Requested checks passed on your machine; production deployment is separate.' -ForegroundColor Green
