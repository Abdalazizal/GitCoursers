$ErrorActionPreference = 'Stop'
Write-Host 'Smart Horizons V6.51.0+257 — verification (no silent skipped stages)'
Push-Location "$PSScriptRoot\backend"
try {
  npm ci
  if ($LASTEXITCODE -ne 0) { throw 'npm ci failed' }
  npm run check
  if ($LASTEXITCODE -ne 0) { throw 'npm check failed' }
  npm run postcheck
  if ($LASTEXITCODE -ne 0) { throw 'npm postcheck failed' }
  npm test
  if ($LASTEXITCODE -ne 0) { throw 'Node tests failed' }
} finally { Pop-Location }
flutter --version
if ($LASTEXITCODE -ne 0) { throw 'Flutter SDK not found' }
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'Flutter dependencies failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { throw 'Flutter analyze failed' }
flutter test
if ($LASTEXITCODE -ne 0) { throw 'Flutter tests failed' }
flutter build web --release
if ($LASTEXITCODE -ne 0) { throw 'Web build failed' }
flutter build apk --release
if ($LASTEXITCODE -ne 0) { throw 'Android build failed' }
Write-Host 'V6.51 local verification passed; Firebase deployment/Emulator NOT included.'
