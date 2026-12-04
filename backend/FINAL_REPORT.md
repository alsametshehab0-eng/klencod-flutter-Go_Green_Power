# Go Green Power — Engineering Update

Date: 2026-12-04

## Delivered in this update: In-app notifications inbox
- Added a per-user `notifications` table with recipient, category, title, body, related entity, creation time, and read timestamp.
- Added a forward-only Alembic migration `8d2f6a1c9b40` after `6c81a4e2b907`.
- Added authenticated endpoints to list personal notifications, filter unread notifications, paginate results, mark one notification as read, and mark all as read.
- Notification queries are strictly scoped to the authenticated recipient; users cannot inspect or mark another user's notifications.
- Added transactional notifications when a violation is reviewed, manually assessed, corrected, or a payment is recorded. These events notify the original violation reporter.
- Notifications are stored in the same database transaction as the business event, preventing a committed business action from silently losing its notification.
- This is an in-app inbox/API foundation. Push delivery (FCM), Android background delivery, and Flutter notification UI are not implemented yet.

## Verification
- Backend tests: 20 passed (`PYTHONPATH=. pytest -q`).
- Python `compileall`: passed.
- Alembic offline SQL generation reaches `8d2f6a1c9b40`.
- Fresh-database migration and full downgrade tests passed.
- Notification privacy, read-state idempotency, and violation-review notification creation are tested.

## Existing scope constraints
- Attachments are explicitly out of scope; no attachment tables, endpoints, or upload workflows are included.
- Loss and fine assessments remain manually entered by authorized users. No automatic calculation formulas were introduced.
- Existing reporting, subscriber catalog, map data endpoint, and offline idempotency work are retained.

## Remaining work
- Flutter/Dart analysis and APK build remain unverified because the SDKs are unavailable in this execution environment.
- Flutter notification inbox UI and FCM push delivery remain outstanding.
- Interactive map renderer, approved map tile/style source, official Al Mokha boundary dataset, and licensed satellite/road hybrid remain outstanding.
- Android background sync scheduling and full conflict-resolution UI remain outstanding.
- PDF Arabic export and reporting UI remain outstanding.
- PostgreSQL concurrency validation, Neon migration, Fly deployment, and Vercel deployment were not performed.
- No production `.riv` asset has been supplied or validated.

## Production safety
No Neon, Fly.io, or Vercel resource was modified. No production database migration or deployment was performed. This repository is not production-ready until PostgreSQL validation, mobile analysis/build, UI integration, and end-to-end acceptance are complete.
