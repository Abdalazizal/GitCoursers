param([switch]$FullTests)
$ErrorActionPreference = 'Stop'
Set-Location (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter SDK غير متوفر في PATH. شغّل السكربت بعد تثبيت Flutter.'
}
Write-Host '=== V6.19.1 Programs visual palette ===' -ForegroundColor Cyan
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed' }
flutter test test/academy_program_visual_identity_test.dart
if ($LASTEXITCODE -ne 0) { throw 'Program palette widget tests failed' }
if ($FullTests) {
  flutter test
  if ($LASTEXITCODE -ne 0) { throw 'Flutter test suite failed' }
  if (Get-Command node -ErrorAction SilentlyContinue) {
    Push-Location backend
    try {
      npm run check
      if ($LASTEXITCODE -ne 0) { throw 'Backend syntax failed' }
      npm test
      if ($LASTEXITCODE -ne 0) { throw 'Backend tests failed' }
    } finally { Pop-Location }
  }
}
Write-Host 'تم تنفيذ فحوص Flutter المطلوبة بنجاح.' -ForegroundColor Green
