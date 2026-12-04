# Go Green Power — Architecture

## Delivery status and workspace inspection

The active execution container had no mounted repository or Windows `D:\go green` workspace. Prior project context identifies that Windows path and an existing Fly app `go-green-power-api`, but the source tree itself was not accessible here. No production database or service was contacted or modified. This delivery is therefore a new, isolated implementation scaffold and vertical slice, not a claim that the inaccessible existing application was audited or safely merged.

## Target architecture

- Android client: Flutter/Dart, Material 3, Riverpod, GoRouter, Dio, Secure Storage, SQLite (`sqflite`), Rive runtime.
- API: FastAPI, Pydantic v2, SQLAlchemy 2.x, Alembic, JWT access/refresh, Argon2id.
- Database: PostgreSQL (Neon in production); SQLite is only the local development/test default.
- Hosting target: Fly.io. No deployment has been executed.

## Modules

`apps/mobile/lib/core` contains API, authentication state, navigation, theme, local persistence, and animation fallback. `features` contains authentication, home, subscriber lookup, violations entry point, and field tasks. `backend/app` contains API routes, configuration, SQLAlchemy entities, schemas, and security helpers.

## Data flow

Flutter calls `/api/v1` over Dio. Access tokens are stored using platform secure storage. Backend routes resolve the user from a signed access token and enforce permission codes before returning or mutating data. Subscriber search joins subscribers to meters (one-to-many). Offline commands are sent through a restricted endpoint with a per-user idempotency key and a durable server receipt.

## Authentication

Access and refresh JWTs have separate token types and expirations. Refresh validates the refresh token before minting a new pair. Password hashes use Argon2id. Bootstrap of the first administrator is an explicit CLI action; there is no default account or password.

## Authorization

Roles are linked to permissions through relational tables. API endpoints enforce permissions server-side. The implemented permission codes are `subscribers.read`, `tasks.read`, `tasks.update`, `violations.create`, `violations.review`, and `payments.record`. Fine-grained field masking, role-management endpoints/UI, and full screen permission metadata remain incomplete.

## Offline behavior

The client contains a SQLite outbox and cached-record table schema. The API accepts the currently supported `violation.create` command with an idempotency key and records a unique receipt per user/key. Client-side background scheduling, exponential backoff orchestration, conflict resolution UI, and end-to-end queue draining are not yet integrated; local persistence is a foundation, not a completed offline-first workflow.

## Errors and observability

API uses HTTP status codes and safe error details. Audit rows are written for violation submission/review, payments, task status updates, and offline sync. Centralized structured logging, metrics, and alerting are not yet configured.

## Key decisions

- No fake subscriber data, tariff, fine, loss formula, or official boundary is seeded.
- PostgreSQL is the intended production database; SQLite is used only for local tests.
- Payments are records only; no payment gateway or real-money transfer exists.
- Violations require an assessment value before payments, but an authorized assessment endpoint and calculation policy are not yet implemented, so the payment route is not operational end-to-end.
- Map tiles and official Mokha boundary data are not bundled because no approved source/license was supplied.
- Rive runtime is integrated with a safe fallback, but a real `.riv` binary is not included because no licensed asset or authoring/export capability was available in the environment.
