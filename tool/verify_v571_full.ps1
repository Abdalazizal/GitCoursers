# V5.71 verification on Windows with installed Flutter SDK + Android tooling.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw 'Flutter SDK غير متوفر؛ ثبت Flutter وأضف flutter/bin إلى PATH'
}
function RunFlutter([string[]]$Args) {
  Write-Host "flutter $($Args -join ' ')"
  & flutter @Args
  if ($LASTEXITCODE -ne 0) { throw "فشل: flutter $($Args -join ' ')" }
}
RunFlutter @('pub', 'get')
RunFlutter @('analyze')
RunFlutter @('test', 'test/v571_studio_enterprise_batch_test.dart')
RunFlutter @('test')
RunFlutter @('build', 'web')
RunFlutter @('build', 'apk', '--debug')
Write-Host 'نجحت أوامر Flutter المطلوبة. لا تزال اختبارات التفاعل على الأجهزة مطلوبة.'
