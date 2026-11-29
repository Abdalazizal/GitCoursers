$ErrorActionPreference = 'Stop'
flutter pub get
flutter analyze
flutter test
flutter build web --release
Write-Host 'تمت أوامر الفحص. راجع الأخطاء أو التحذيرات إن وجدت قبل الاعتماد.' -ForegroundColor Cyan
