# Test record

Backend tests executed in the provided container with Python 3.13:

- Argon2id password hashing and verification.
- Health endpoint.
- Login and `/auth/me`.
- Permission-denied response for a role without `tasks.read`.

Flutter tests, Dart format/analyze, Android APK/AAB builds, and device integration tests were not executable because Flutter/Dart/Android SDK were not installed in the execution environment. No success is claimed for those checks.
