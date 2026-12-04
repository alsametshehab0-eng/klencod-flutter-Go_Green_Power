# Go Green Power — Engineering Update

Date: 2026-12-04

## Delivered in this update: Flutter in-app notifications UI
- Added an Arabic RTL notifications screen at `apps/mobile/lib/features/notifications/presentation/notifications_screen.dart`.
- Connected the screen to the existing authenticated notifications API.
- Added all/unread filtering, pagination, pull-to-refresh, unread count, mark-one-read, and mark-all-read actions.
- Added a notifications route and navigation entry in the application shell, including an app-bar shortcut.
- The screen displays API/network failures explicitly and does not fabricate notification content.

## Backend verification
- Backend tests: 20 passed (`PYTHONPATH=. pytest -q`).
- Python `compileall`: passed.
- Alembic offline SQL generation reaches `8d2f6a1c9b40`.
- Existing notification privacy and transactional event-notification tests remain passing.

## Mobile verification limitation
- Flutter and Dart executables are not installed in this execution environment.
- Therefore Dart analyzer, Flutter widget tests, Android Gradle build, and APK generation were not run. The new UI source is implemented but must not be described as compile-verified.

## Existing scope constraints
- Attachments are explicitly out of scope; no attachment tables, endpoints, or upload workflows are included.
- Loss and fine assessments remain manually entered by authorized users. No automatic calculation formulas were introduced.
- Existing subscriber catalog, map data endpoint, reports API, in-app notification backend, and offline idempotency work are retained.

## Remaining work
- Flutter analysis, widget/integration tests, and APK build.
- Interactive map renderer, approved map tile/style source, official Al Mokha boundary dataset, and licensed satellite/road hybrid.
- Android background sync scheduling and full conflict-resolution UI.
- PDF Arabic export and reporting UI.
- Push delivery (FCM) and Android background delivery.
- PostgreSQL concurrency validation, Neon migration, Fly deployment, and Vercel deployment.
- No production `.riv` asset has been supplied or validated.

## Production safety
No Neon, Fly.io, or Vercel resource was modified. No production database migration or deployment was performed. This repository is not production-ready until PostgreSQL validation, mobile analysis/build, UI integration, and end-to-end acceptance are complete.


## Delivered in this update: Satellite map foundation
- Added `maplibre_gl` as the mobile map renderer and an Arabic RTL satellite map screen.
- Configured a raster-only Esri World Imagery style; no street-map fallback is shown.
- Added authenticated meter-marker loading from `/api/v1/map/meters`, transformer/text filters, and a selectable meter detail card.
- Added map route and permission-aware navigation entry.
- Added visible imagery attribution and `docs/MAP_SATELLITE.md` covering ArcGIS key injection, licensing, attribution, and offline restrictions.
- Satellite imagery requires an ArcGIS Location Platform API key at build time (`--dart-define=ARCGIS_API_KEY=...`). No key was available in this workspace, so live imagery retrieval could not be verified.
- No imagery tiles are bulk-downloaded or redistributed. Offline satellite maps remain disabled pending an explicit licensed offline dataset.

## Verification limitation
- Flutter/Dart/Android SDK are not installed in this execution environment; `flutter pub get`, Dart analysis, widget tests, Gradle build, and APK generation were not run.
- Backend behavior was not changed in this update.

## Delivered in this update: Mobile operational reports
- Added an Arabic RTL reports screen for violations and field tasks.
- Added date-range selection and status filters matching the backend's actual status values (`submitted/approved/rejected` for violations; `assigned/in_progress/completed/blocked` for tasks).
- Connected the screen to the existing protected reports APIs and operations summary endpoint.
- Displays totals for violations, tasks, payment count and recorded payment amount, plus row-level report details.
- Handles invalid date ranges, permission denial, network errors, and the backend's 10,000-row truncation indicator.
- Added `/reports` route and permission-aware navigation; route access is gated by `reports.read`.
- Added `reports.read` and `reports.export` to the interactive initial-admin permission catalog. Existing users are not automatically granted these permissions; access must be assigned through the dedicated roles/permissions workflow.
- No PDF export was added. Existing backend export remains XLSX and requires `reports.export`; mobile file download/share is a separate pending implementation.

## Verification — reports update
- Backend tests: 20 passed.
- Python `compileall`: passed.
- Flutter/Dart analysis and Android build remain unverified because the SDK toolchain is not installed in this environment.


## Delivered in this update: Mobile Excel export
- Added an Android report export action for both violations and field tasks.
- Uses the existing authenticated backend XLSX endpoints; no duplicate report-generation logic was added to the mobile client.
- Reuses the selected date range and status filters for export.
- Saves the returned workbook in the app documents directory and opens the native share sheet.
- Handles permission denial, invalid date range, empty response, network failure, and file/share errors.
- Added `share_plus` as the platform share integration.
- Export remains protected by the backend `reports.export` permission; the UI does not grant or bypass permissions.

## Verification — mobile Excel export
- Backend tests: 20 passed.
- Python `compileall`: passed.
- Flutter/Dart analysis, dependency resolution, Android build, and device share-sheet validation were not run because Flutter/Dart/Android SDK are unavailable in this environment.

## Delivered in this update: Offline sync review and safe retry controls
- Expanded the Arabic sync screen with a per-operation detail view showing local payload, operation state, creation time, attempt count, last error, and any stored server result.
- Added an explicit confirmation before retrying terminal `failed` operations. Retry preserves the original payload and idempotency key.
- Conflict records remain read-only and are not automatically retried or assigned a new idempotency key. The backend defines HTTP 409 as reuse of an idempotency key with a different request body; blindly changing the key could create a duplicate violation if the original request was already committed. The UI now explains that server-side verification is required.
- Added a busy guard to prevent overlapping manual sync/catalog downloads.

## Verification — offline sync review update
- Backend tests: 20 passed.
- Python `compileall`: passed.
- Flutter/Dart analysis, widget tests, Android build, and device validation remain unrun because Flutter/Dart/Android SDK are unavailable in this environment.

## Delivered in this update: Arabic PDF report export
- Added client-side PDF generation for the currently loaded violations or field-task report rows.
- Bundled Amiri regular and bold Arabic fonts with the mobile app so PDF output does not depend on network font downloads.
- PDF output uses A4 landscape layout, RTL document direction, Arabic headings, selected date range/status, row count, tabular data, page numbering, and a truncation warning when the API reports the 10,000-row limit.
- Generated files are saved in the app documents directory and shared through Android's native share sheet.
- PDF export reuses the report rows already loaded under `reports.read`; it does not introduce a new permission or bypass backend access control. XLSX export continues to require `reports.export`.
- PDF includes only fields returned by the existing reports API. It does not invent missing subscriber or task information.

## Verification — Arabic PDF export
- Source-level changes and bundled font assets were inspected.
- Flutter dependency resolution, Dart analysis, PDF rendering on Android, Arabic glyph shaping/RTL visual QA, and device share-sheet validation could not be run because Flutter/Dart/Android SDK are not installed in this environment.
- Backend was unchanged in this update; prior backend test result remains 20 passing tests, not a fresh test of PDF behavior.

## Delivered in this update: Automatic foreground synchronization
- Added application-level triggers to process the existing offline outbox after authentication, on connectivity restoration, and when the app returns to the foreground.
- Added a 2-second debounce, 30-second cooldown, and in-process guard against overlapping automatic runs.
- Existing idempotency keys, server API, retry schedule, and conflict protections are reused unchanged.
- This does not claim guaranteed synchronization while the app is terminated/force-stopped. Android WorkManager background scheduling remains pending and requires device-level validation.

## Verification limitation
- Flutter/Dart/Android SDK are unavailable in this environment; no `flutter analyze`, widget tests, Gradle build, or APK build was run for this change.
- Backend was not modified in this update; previously recorded backend test results are not a fresh test of the mobile lifecycle integration.

## Delivered in this update: Android WorkManager foundation and cross-isolate outbox lease
- Added `workmanager` integration with a connected-network periodic task (15-minute minimum) and a unique immediate task after authentication.
- Background execution reads the current access token from secure storage and does not run requests when logged out.
- Added a SQLite `processing` lease state with five-minute expiry, claimed transactionally, to reduce duplicate concurrent processing between foreground and background isolates. Expired leases are reclaimable after process termination.
- Added a visible processing counter to the sync screen. Logout cancels the immediate task while retaining the periodic schedule for later sessions.
- Android WorkManager is best-effort and subject to OS scheduling, force-stop, battery optimization, and OEM policies; it is not guaranteed exact-time execution.

## Verification — WorkManager update
- Backend source is unchanged in this update; previous backend test results are not a test of mobile behavior.
- Flutter/Dart/Android SDK are not installed in this environment. Workmanager dependency resolution, Dart analysis, Gradle build, manifest merge, and on-device background execution remain unverified.


## Delivered in this update: Offline idempotency and reconciliation regression tests
- Added an end-to-end backend regression test for the authenticated offline operation endpoint.
- Verified that replaying the same user-scoped idempotency key and canonical payload returns the original result and creates exactly one violation and one receipt.
- Verified that reusing the key with a different payload is rejected with HTTP 409.
- Verified reconciliation returns `confirmed` for an exact receipt, `key_mismatch` for a different payload, and `not_found` for an unknown key without executing an operation.

## Verification — idempotency update
- Backend tests: 21 passed.
- Python `compileall`: passed.
- Flutter/Dart/Android build remains unverified because the SDK toolchain is not installed.
- This update changes backend tests only; it does not modify production services or database state.

## Delivered in this update: Field-task state integrity
- Field-task updates now lock the task row on databases that support `SELECT ... FOR UPDATE` before applying a status transition.
- A completed task is terminal through the technician endpoint; reopening it returns HTTP 409 and requires a separately authorized supervisor correction workflow (not yet implemented).
- Repeating the current status is treated as an idempotent no-op and does not create duplicate audit events.
- Real transitions record the previous and new status plus the supplied note in the audit log, within the same transaction.
- Task ownership remains enforced with a non-disclosing 404 for tasks not assigned to the current user.

## Verification — field-task state integrity
- Backend tests: 23 passed.
- Python compile check: passed.
- Flutter/Dart analysis and Android build remain unverified because the SDK toolchain is unavailable in this environment.
- No production database or hosting service was modified.

## Delivered in this update: Supervisor correction workflow for completed field tasks
- Added a dedicated `POST /api/v1/admin/tasks/{task_id}/correction` endpoint protected by the separate `tasks.correct` permission.
- The correction endpoint only accepts completed tasks and requires a reason of at least 10 characters; it can transition the task to `assigned`, `in_progress`, or `blocked`.
- The task row is locked with `SELECT ... FOR UPDATE` where supported, and the state change plus audit event are committed in the same transaction.
- The technician status endpoint remains unable to reopen completed tasks. The correction workflow does not grant or modify roles; `tasks.correct` must be assigned through the dedicated roles/permissions administration screen.
- Added tests for successful supervisor correction, reason validation, repeated correction rejection, audit history, and denial without the dedicated permission.

## Verification — supervisor task correction update
- Backend tests: 25 passed.
- Python `compileall`: passed.
- Application route registration check: passed.
- Flutter/Dart analysis, Android Gradle build, and APK generation remain unverified because the required SDK toolchain is unavailable.
- No Neon, Fly.io, or Vercel production resources were modified.

## Delivered in this update: serialized violation review decisions
- Changed the violation review path to select the target violation with `SELECT ... FOR UPDATE` on databases that support row-level locking.
- The status transition, audit event, and reporter notification now commit in one transaction with rollback on unexpected failure.
- A second review attempt after the first decision receives HTTP 409 and cannot overwrite the first decision or create another audit/notification record.
- Existing self-review prohibition and `violations.review` permission requirement remain enforced.

## Verification — serialized violation review
- Backend tests: 25 passed.
- Python `compileall`: passed.
- Added regression coverage for a repeated review decision and verified that the original status, single audit record, and single notification remain unchanged.
- The test database is SQLite; it verifies sequential state integrity, not PostgreSQL concurrent-lock behavior. PostgreSQL concurrency validation remains required before production deployment.
- Flutter/Dart analysis and Android build remain unverified because the SDK toolchain is unavailable.
- No Neon, Fly.io, or Vercel production resources were modified.

## Delivered in this update: payment reference uniqueness protection
- The payment endpoint now checks whether a payment reference has already been used and returns HTTP 409 with a domain-level message instead of exposing a database integrity error.
- The database unique constraint on `payments.reference` remains the final concurrency safeguard; the application pre-check is not treated as a substitute for that constraint.
- An `IntegrityError` during insert is rolled back and translated to HTTP 409, covering a concurrent request that wins the unique-reference race after the pre-check.
- Added regression coverage proving that replaying a used reference does not create a second payment.

## Verification — payment reference update
- Backend tests: 26 passed (`PYTHONPATH=. pytest -q`).
- Python `compileall`: passed.
- ZIP integrity: verified after packaging.
- Test database is SQLite; PostgreSQL concurrent payment validation remains required. Flutter/Dart analysis and Android build remain unverified because the toolchain is unavailable.
- No Neon, Fly.io, or Vercel production resources were modified.

## Delivered in this update: permission-protected payment ledger
- Added read-only `GET /api/v1/payments/ledger`, protected by the dedicated `payments.read` permission.
- Supports payment-date range, partial reference, recorder, and violation filters, plus bounded pagination (maximum 500 rows).
- Returns the count and aggregate amount for the complete filtered result set, while returning only the requested page of detailed payment, subscriber, meter, neighborhood, transformer, and recorder data.
- Date filters are explicitly applied to `payments.created_at`, avoiding confusion with the parent violation's report date.
- Added regression coverage for denied access without `payments.read`, successful filtered lookup, aggregate totals, invalid date ranges, and read-only behavior.

## Verification — payment ledger update
- Backend tests: 27 passed (`PYTHONPATH=. pytest -q`).
- Python `compileall`: passed.
- Flutter/Dart analysis and Android build remain unverified because the toolchain is unavailable in this environment.
- No production database or hosting service was modified.

## Delivered in this update: Flutter meter administration completion
- Added edit action for each meter in the subscriber administration screen, using the existing audited backend PATCH endpoint.
- Added subscription date and optional latitude/longitude fields to meter creation and editing. The UI rejects incomplete coordinate pairs, non-numeric coordinates, and values outside geographic ranges before making a request.
- Displays coordinate availability on each meter row. Meter number and subscriber ownership remain immutable through this UI because the backend update contract does not permit changing them.
- No meter deletion was added because no delete API exists and deletion could compromise historical violation references.

## Verification — Flutter meter administration
- Backend tests: 30 passed (`PYTHONPATH=. pytest -q`).
- Python `compileall`: passed.
- Flutter/Dart analyzer, widget tests, Android Gradle build, APK generation, and device validation were not run because Flutter/Dart/Android SDK are unavailable in this environment.
- No Neon, Fly.io, or Vercel production resources were modified.

## Delivered in this update: reproducible Windows Flutter verification workflow
- Added `scripts/verify_mobile.ps1`, a fail-fast PowerShell script that checks Flutter and Java availability, runs `flutter doctor -v`, resolves dependencies, executes `flutter analyze` and `flutter test`, then builds a debug APK (or optional release APK).
- Added `docs/MOBILE_VERIFICATION.md` with Windows 11, Android SDK, JDK, SDK license, command, APK location, optional ArcGIS key, and release signing instructions.
- The script does not write log files and does not access or modify Neon, Fly.io, or Vercel.
- Environment limitation: Flutter, Dart, Android SDK tools, and PowerShell are not installed in this execution environment. Consequently the Flutter script, analyzer, widget tests, and APK build were not run. The debug APK has not been generated or compile-verified here.
- Fresh backend verification for this update: 30 tests passed; Python compileall passed.
