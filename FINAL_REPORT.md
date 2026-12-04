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

## Delivered in this update: read-only daily payment collection summary
- Added `GET /api/v1/payments/collections/summary`, protected by the dedicated `payments.reconcile` permission.
- Groups recorded payments by calendar date and recorder, with payment counts and decimal-safe totals; supports date-range and recorder filters.
- Explicitly labels the response as a monitoring summary, not a financial close or approved settlement. It performs no writes and does not modify payment records.
- Added the permission to the first-administrator bootstrap catalog; permissions remain managed only through the dedicated access-control module.
- Added regression coverage for authorization, aggregation, invalid date ranges, and read-only behavior.

## Verification — daily collection summary
- Backend tests: 28 passed (`PYTHONPATH=. pytest -q`).
- Python compile check: passed.
- Flutter/Dart analysis and Android build remain unverified because the SDK toolchain is unavailable.
- No production database or hosting service was modified.


## Delivered in this update: mobile sync recovery and local database lifecycle
- Fixed a foreground SQLite connection leak: the local store is now closed in a `finally` block after each foreground synchronization attempt.
- Changed HTTP 401 handling for queued offline operations: expired authentication now schedules a retry and preserves the original operation/idempotency key instead of moving it to terminal `failed`. After the user signs in again, a subsequent sync can resume the queued operation without a manual retry action.
- HTTP 409 remains a terminal conflict requiring server-side reconciliation; permission and other non-retryable 4xx responses remain terminal failures.

## Verification — mobile sync recovery update
- Backend tests rerun: 28 passed (`PYTHONPATH=. pytest -q`).
- Python `compileall`: passed.
- Flutter/Dart/Android SDK are not installed in this execution environment; Dart analysis, widget tests, Gradle build, and APK generation were not run.
- No production database or hosting service was modified.

## Delivered in this update: Flutter finance and access-administration screens
- Added an Arabic RTL finance screen connected to the existing read-only payment ledger (`payments.read`) and daily collection monitoring endpoint (`payments.reconcile`). It supports date filters, reference search, pagination, totals, and per-recorder/day summaries.
- The finance UI explicitly labels collection summaries as monitoring only. It does not claim to perform settlement, financial close, payment reversal, or ledger mutation because those write workflows are not available in the current backend API contract.
- Added an Arabic RTL access-administration screen connected to the existing dedicated access APIs: list/create users, activate/deactivate users, list/create roles, assign roles to users, and replace role permissions. All mutations are guarded by `admin.access.manage` on both route/UI and backend.
- Role and permission management remains isolated in the dedicated access-control screen. User management only assigns existing roles and does not create or modify permission definitions elsewhere.
- Added `/finance` and `/access` routes with permission-aware navigation and route redirects.

## Verification — finance and access UI update
- Backend tests rerun: 28 passed (`PYTHONPATH=. pytest -q`).
- Python `compileall`: passed.
- ZIP integrity checked after packaging.
- Flutter/Dart executables, Android SDK, PostgreSQL client, and Docker are unavailable in this environment. Therefore `flutter pub get`, `flutter analyze`, Flutter widget/integration tests, Android Gradle/APK build, and live PostgreSQL concurrency tests were not run.

## Remaining scope and API gaps
- Subscriber/meter/neighborhood/transformer management currently has authenticated subscriber search/catalog and meter map reads, but no create/update/delete API contract. No fake edit controls were added; CRUD requires backend schemas, permissions, validation, audit behavior, and migrations before UI implementation.
- Violation creation, review, manual assessment, assessment correction, attendance, and payment recording APIs exist. The current Flutter violation screen is still primarily an offline report-entry screen; review/assessment/payment-management UI integration remains pending.
- Payment ledger and monitoring UI are implemented, but a formal settlement/financial close and payment reversal UI must wait for a verified backend reversal/settlement API and accounting rules. No such API is claimed by this update.
- PostgreSQL concurrency and production migration validation remain pending; SQLite test results are not evidence of PostgreSQL row-lock behavior.
- This is a development package, not a production release. No Neon, Fly.io, or Vercel resource was modified.

## Delivered in this update: subscriber and meter master-data management
- Added a dedicated `subscribers.manage` permission; it is included in the first-administrator permission catalog and remains assignable only through the dedicated access-control module.
- Added authenticated master-data APIs: `GET /admin/reference-data`, `POST /admin/subscribers`, `PATCH /admin/subscribers/{id}`, `POST /admin/meters`, and `PATCH /admin/meters/{id}`.
- Subscriber and meter writes validate required identifiers, lengths, duplicate subscriber/meter numbers, coordinate ranges, and paired latitude/longitude values. They write audit events in the same transaction.
- Added a Flutter Arabic RTL management screen with subscriber search, subscriber creation/editing, and meter creation. The screen calls the real APIs and maps 403/409/422 responses to user-facing errors. The route and navigation entry require `subscribers.manage`.
- Neighborhoods and transformers remain text reference values stored on subscriber/meter records; the new reference endpoint returns distinct existing values. No unsupported independent neighborhood/transformer entities or deletion workflow were invented. Delete is intentionally absent to preserve referential integrity with violations and historical records.

## Verification — subscriber/meter master-data update
- Backend tests: 29 passed (`PYTHONPATH=. pytest -q`).
- Python `compileall`: passed.
- Added integration coverage for permission-protected create/update, duplicate meter rejection, invalid coordinate-pair rejection, reference-data values, and audit records.
- Dart delimiter sanity check passed, but this is not a Dart parser. Flutter/Dart SDK and Android SDK are unavailable here; `flutter pub get`, `dart analyze`, widget tests, Gradle build, and APK generation were not run.
- PostgreSQL concurrency/migration tests remain pending; tests use SQLite and do not validate PostgreSQL row-lock semantics.
- No Neon, Fly.io, or Vercel production resource was modified.

## Delivered in this update: violation register and operational workflow UI
- Added `violations.read` to the permission catalog and a paginated `GET /api/v1/violations` endpoint with status filtering and search across violation description, meter number, subscriber number, and subscriber name.
- The register returns linked subscriber/meter/reporter details and calculated paid total/balance from recorded payments. It does not invent data or expose attachment fields.
- Reworked the Flutter violations screen into two permission-aware tabs: violation register and offline field reporting. The register supports search, status filtering, refresh, and pagination.
- Integrated existing backend actions into the Flutter register: approve/reject/return review, manual assessment, documented assessment correction, attendance recording, and payment recording. Each action appears only when its permission and the violation's current state allow it; the backend remains authoritative for validation and self-review prohibition.
- Updated route access and side-navigation visibility to include read-only reviewers and users whose only violation-related permission is an operational action.
- No payment reversal, settlement, deletion, attachment workflow, or automated penalty/energy-loss calculation was added.

## Verification — violation workflow update
- Backend suite: 30 passed (`PYTHONPATH=. pytest -q`), including a new authenticated register test covering joined subscriber/meter data and payment balance calculation.
- Python `compileall`: passed.
- Flutter/Dart SDK is unavailable; Dart analyzer, widget tests, Android build/APK, and device verification were not run. UI source was reviewed but not compiler-validated.
- Tests use SQLite; PostgreSQL query-plan/locking and production migration validation remain pending.
- No Neon, Fly.io, or Vercel resource was modified; this package has not been deployed.
