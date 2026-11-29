param([switch]$BuildWeb,[switch]$BuildAndroid)
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
Write-Host 'V6.40 verified weekly governance: source and environment check'
$version=(Select-String -Path '.\pubspec.yaml' -Pattern '^version:').Line
if($version -notmatch '6\.40\.0\+243'){throw "Unexpected version: $version"}
if(-not (Get-Command node -ErrorAction SilentlyContinue)){throw 'Node.js is required'}
Push-Location '.\backend'
try { npm run check; if($LASTEXITCODE -ne 0){throw 'Node check failed'}
      npm run postcheck; if($LASTEXITCODE -ne 0){throw 'Node postcheck failed'}
      npm test; if($LASTEXITCODE -ne 0){throw 'Node test failed'} }
finally { Pop-Location }
if(Get-Command flutter -ErrorAction SilentlyContinue) {
  flutter pub get; if($LASTEXITCODE -ne 0){throw 'flutter pub get failed'}
  flutter analyze; if($LASTEXITCODE -ne 0){throw 'flutter analyze failed'}
  flutter test; if($LASTEXITCODE -ne 0){throw 'flutter test failed'}
  if($BuildWeb){flutter build web; if($LASTEXITCODE -ne 0){throw 'Web build failed'}}
  if($BuildAndroid){flutter build apk; if($LASTEXITCODE -ne 0){throw 'Android build failed'}}
} else {Write-Warning 'Flutter SDK not installed; static backend checks only (NOT production acceptance).'}
Write-Host 'Firebase rules Emulator and device integration tests must be run separately.'
