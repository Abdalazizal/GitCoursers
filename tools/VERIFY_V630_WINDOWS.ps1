param([string]$ProjectPath = '.')
$ErrorActionPreference = 'Stop'
Push-Location $ProjectPath
try {
  Write-Host 'Verifying Smart Horizons V6.30'
  if (-not (Select-String -Path pubspec.yaml -Pattern 'version: 6.30.0\+233' -Quiet)) { throw 'Incorrect version' }
  Push-Location backend
  try { npm test; if ($LASTEXITCODE -ne 0) { throw 'Node tests failed' }; npm run check; if ($LASTEXITCODE -ne 0) { throw 'Node syntax failed' } } finally { Pop-Location }
  python tools/verify_flutter_imports.py .
  if ($LASTEXITCODE -ne 0) { throw 'Dart imports failed' }
  flutter pub get; if ($LASTEXITCODE -ne 0) { throw 'Flutter pub get failed' }
  flutter analyze; if ($LASTEXITCODE -ne 0) { throw 'Flutter analyzer failed' }
  flutter test; if ($LASTEXITCODE -ne 0) { throw 'Flutter tests failed' }
  Write-Host 'Checks finished; test on Android, Web, and Firebase emulator before deployment.'
} finally { Pop-Location }
