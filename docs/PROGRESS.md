# Development progress

## Completed foundations
- FastAPI backend, SQLAlchemy models, Alembic migrations, authentication, RBAC, violation review and manual assessment/correction, payments, audit log.
- Idempotent offline operation endpoint with request-hash binding.
- Per-user in-app notifications API and transactional notifications for key violation/payment events.
- Subscriber catalog and geographic meter marker APIs.
- Reports and Excel export APIs.
- Flutter authentication, subscribers, violations, tasks, local outbox, subscriber cache, sync status, and Arabic notifications inbox UI.

## Explicit exclusions
- Attachments and all file-upload workflows.
- Automatic energy-loss or fine calculations; authorized users enter values manually.

## Not yet verified / incomplete
- Flutter/Dart analyzer and Android APK build (SDK unavailable in current build environment).
- Interactive map renderer and approved licensed map datasets/styles.
- Background sync scheduling, complete conflict resolution UI, FCM push delivery.
- Arabic PDF export and mobile report screens.
- PostgreSQL concurrency and production deployment validation.

## 2026-12-04 — Offline sync review
- Added local operation detail inspection in the Android sync screen.
- Added confirmed retry for failed operations while preserving the idempotency key.
- Kept HTTP 409 conflict items locked from blind retry/key rotation to avoid duplicate writes; these require server-side reconciliation.
- Prevented overlapping sync and subscriber-catalog actions from the screen.
- Backend regression suite: 20 passed; Python compileall passed. Flutter toolchain unavailable, so mobile compile/build remains unverified.

## 2026-12-04 — Automatic foreground synchronization
- Added app-wide synchronization triggers after successful login, when network connectivity returns, and whenever the app resumes from the background.
- Added a short debounce, a 30-second cooldown, and an in-process overlap guard to avoid request storms and duplicate concurrent runs.
- Reuses the existing durable SQLite outbox and original idempotency keys; it does not alter conflict handling or retry policy.
- This is automatic foreground/resume synchronization, **not** an Android OS background job: synchronization is not guaranteed while the app process is terminated or force-stopped. WorkManager scheduling remains pending until token lifecycle, Android background execution behavior, and device integration tests are implemented.
- Flutter/Dart toolchain is unavailable in this environment; Dart analysis and Android build were not run.

## Android background synchronization (WorkManager)
- Added Android WorkManager scheduling: a connected-network periodic task (15-minute minimum interval) and a unique one-off task scheduled after successful authentication.
- The background worker reads the access token from Android secure storage and exits without network activity when the user is logged out.
- Added SQLite outbox leases (`processing` state with a five-minute expiry) using a transaction to prevent foreground and background isolates from claiming the same operation concurrently. Expired leases recover after worker/process termination; original idempotency keys remain unchanged.
- Added processing count to the synchronization screen. Logout cancels the immediate task; the periodic task remains registered and safely no-ops without an access token, allowing a later login to reuse the schedule.
- Android WorkManager is best-effort: periodic execution is OS-scheduled, not exact-time delivery. Force-stop, battery restrictions, OEM policies, and device shutdown can defer work until Android permits execution. Foreground sync remains enabled.
- Verification limitation: Flutter/Dart/Android SDK are unavailable in this workspace; plugin resolution, Dart analysis, Android manifest merge, Gradle build, and device background execution have not been verified. Do not treat this feature as device-tested.

## Latest update — field-task state integrity
- Completed tasks cannot be reopened through the assignee status endpoint; HTTP 409 is returned.
- Same-status retries are idempotent and do not create extra audit entries.
- Actual transitions are row-locked where supported and audited with previous/new state and note.
- Task ownership remains isolated to the assigned user.
- Verification: 23 backend tests pass; Flutter toolchain is not available here.

## 2026-12-04 — Serialized violation review decisions
- Review now locks the violation row with `SELECT ... FOR UPDATE` on databases supporting row-level locks.
- Status change, audit event, and reporter notification are committed atomically; failures roll back the transaction.
- Repeated review attempts return HTTP 409 and cannot overwrite the first decision or duplicate its audit/notification.
- Regression test verifies sequential duplicate-review behavior. SQLite test coverage does not prove PostgreSQL concurrent locking; run a PostgreSQL concurrency test before production rollout.
- Backend suite: 25 passed; Python compileall passed. Flutter/Android checks remain unavailable.

## 2026-12-04 — Subscriber and meter administration
- Added `subscribers.manage` permission and audited subscriber/meter create/update APIs.
- Added distinct reference-data endpoint for existing neighborhood and transformer labels.
- Added Flutter RTL subscriber administration screen and permission-guarded route.
- Backend suite: 29 passed. Flutter and PostgreSQL runtime verification remain pending.

## 2026-12-04 — Violation register and workflow UI
- Added the `violations.read` permission and a paginated/searchable/status-filtered violations register API.
- Register payload includes subscriber, meter, reporter, assessment, paid total, and outstanding balance.
- Added Arabic RTL Flutter register with review, manual assessment, assessment correction, attendance, and payment actions gated by permissions and current state.
- Offline report creation remains available in its own tab.
- Backend suite: 30 passed; Python compileall passed. Flutter/Dart analyzer and Android build unavailable. SQLite tests do not establish PostgreSQL concurrency behavior.

## 2026-12-04 — Complete meter editing in Flutter
- Added meter editing UI wired to the existing audited `PATCH /api/v1/admin/meters/{meter_id}` endpoint.
- Meter create/edit forms now capture transformer, meter type, subscription date, and optional geographic coordinates; latitude/longitude must be supplied together and are range-validated before submission.
- Existing meter cards now expose an edit action and show whether coordinates are available. The meter number and subscriber association remain immutable from this screen, matching the backend contract.
- No delete operation was added: the current backend has no delete endpoint and retaining meter history avoids breaking violation references.
- Backend regression suite: 30 passed; Python compileall passed. Flutter/Dart analyzer, widget tests, Android build, and device validation remain unrun because the SDK toolchain is unavailable.

## 2026-12-04 — Flutter verification workflow prepared
- Added `scripts/verify_mobile.ps1` to run Flutter SDK inspection, `flutter doctor -v`, dependency resolution, `flutter analyze`, Flutter tests, and a debug APK build in a fail-fast sequence.
- Added `docs/MOBILE_VERIFICATION.md` with Windows 11 setup steps, Android SDK/JDK prerequisites, commands, expected APK path, optional ArcGIS key handling, and release-signing cautions.
- This execution environment does not contain Flutter, Dart, Android SDK tools, or PowerShell; therefore the Flutter workflow was not executed here and no APK is claimed.
- Backend regression suite was rerun: 30 passed. Python compile check passed. No production services or databases were changed.

### 2026-12-04 — معالجة نتائج Flutter Analyze الواردة من جهاز Windows
- استُخدم سجل `flutter analyze` الذي أرسله المستخدم كمرجع للأخطاء الفعلية.
- أُصلح تركيب شاشة تسجيل الدخول بإعادة تنظيم الشجرة الواجهية وإغلاق الأقواس بصورة صحيحة.
- أضيف استيراد `auth_state.dart` إلى الشاشات التي تستخدم `apiClientProvider` دون استيراده.
- عولج نوع `Future.wait` في التقارير بإعلان `Response<dynamic>` صراحةً.
- أزيل وسيط `onCircleTapped` غير المدعوم من `MapLibreMap` في إصدار الاعتمادية المقيد، وأزيلت دالة المعالجة غير الموصولة.
- أزيل وسيط اتجاه PDF الذي أبلغ المحلل عن عدم توافقه مع إصدار `pdf` الحالي؛ يلزم اختبار العرض العربي بصرياً قبل اعتماد PDF.
- استُبدل `withOpacity` بـ `withValues`، وأزيلت بعض الاستيرادات غير المستخدمة.
- لم يُنفذ `flutter analyze` أو `flutter test` أو بناء APK في بيئة إعداد هذه الحزمة؛ يجب إعادة تشغيلها على Windows لتأكيد النتائج. لم تُجرَ تغييرات على خدمات الإنتاج.
