# تشغيل نسخة التطوير

## Backend على Windows

1. ثبّت Python 3.12 أو 3.13.
2. افتح PowerShell داخل `backend` وأنشئ بيئة: `py -3.13 -m venv .venv` ثم فعّلها.
3. نفّذ `pip install -r requirements.txt`.
4. انسخ `.env.example` إلى `.env` وعدّل `DATABASE_URL` و`JWT_SECRET_KEY`.
5. نفّذ `alembic upgrade head`.
6. أنشئ أول مدير بأمر `python -m app.core.bootstrap`.
7. شغّل `uvicorn app.main:app --reload`.
8. افتح `/docs` للتحقق من OpenAPI.

## Flutter Android

ثبّت Flutter stable وAndroid Studio/Android SDK، ثم من `apps/mobile` نفّذ `flutter pub get` وبعدها `flutter run --dart-define=API_BASE_URL=https://YOUR_API_HOST/api/v1`.

لبناء APK: `flutter build apk --release --dart-define=API_BASE_URL=https://YOUR_API_HOST/api/v1`.
لبناء AAB: `flutter build appbundle --release --dart-define=API_BASE_URL=https://YOUR_API_HOST/api/v1`.

لا توجد مفاتيح توقيع إنتاجية مرفقة. لا تضع أسرار الخادم في تطبيق الهاتف.
