# Android / Flutter verification

This procedure runs dependency resolution, static analysis, Flutter tests, and an Android APK build. It does not deploy the application or change Neon, Fly.io, or Vercel.

## Prerequisites on Windows 11

1. Install the Flutter stable SDK and extract it to a permanent path, for example `C:\src\flutter`.
2. Add `C:\src\flutter\bin` to the user or system `PATH`, then close and reopen PowerShell.
3. Install Android Studio and, from SDK Manager, install Android SDK Platform, Android SDK Build-Tools, Android SDK Command-line Tools, and Platform-Tools.
4. Install JDK 17 or newer and ensure `java` is available on `PATH`.
5. Accept Android SDK licenses by running `flutter doctor --android-licenses`.
6. Run `flutter doctor -v` and resolve the Android toolchain errors before building.

## Run the project checks

From the repository root in PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\scripts\verify_mobile.ps1
```

The script runs, in order:

1. `flutter --version`
2. `flutter doctor -v`
3. `flutter pub get`
4. `flutter analyze`
5. `flutter test`
6. `flutter build apk --debug`

The debug APK should be generated at:

```text
apps/mobile/build/app/outputs/flutter-apk/app-debug.apk
```

## Optional satellite imagery key

The map uses the `ARCGIS_API_KEY` Dart define. Supply it at build time only if an authorized key has been issued:

```powershell
.\scripts\verify_mobile.ps1 -ArcGisApiKey $env:ARCGIS_API_KEY
```

Do not commit the key, place it in source code, or paste it into chat. The key is not required to verify the rest of the app; live satellite imagery cannot be validated without an authorized key and network access.

## Release build

A release build is optional and requires the organization's Android signing configuration before distribution:

```powershell
.\scripts\verify_mobile.ps1 -BuildRelease
```

Do not distribute an unsigned or locally signed release as a production build. The default debug APK is for internal testing only.

## Failure handling

The script stops at the first failed command and displays the command output. Fix that failure, then rerun the script. It intentionally does not create log files or modify production services. Flutter tests and APK builds require the actual Flutter/Android toolchain; source inspection alone is not a substitute for these checks.

## معالجة نتائج الفحص على Windows
إذا أظهر `flutter analyze` أخطاء، لا تنتقل إلى APK. أرسل سجل الفحص كاملاً. في تحديث 2026-12-04 عولجت أخطاء تركيب شاشة الدخول واستيرادات مزود API وتحديد نوع Future.wait، وأزيلت واجهة حدث خريطة غير متوافقة مع نسخة MapLibre المقيدة. يجب إعادة تشغيل السكربت للتأكد من الحالة الفعلية، ثم معالجة أي أخطاء متبقية.
