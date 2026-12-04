# API

Base path: `/api/v1`; interactive OpenAPI UI at `/docs`.

## Authentication and operations
- `POST /auth/login` — username/password, returns access and refresh JWT.
- `POST /auth/refresh` — obtain a new token pair using a refresh JWT.
- `GET /auth/me` — current user, roles, and permission codes.
- `GET /subscribers?q=...` — subscriber/meter search; `subscribers.read`.
- `GET /tasks` — tasks assigned to current user; `tasks.read`.
- `PATCH /tasks/{id}/status` — update own assigned task; `tasks.update`.
- `POST /violations` — submit violation; `violations.create`.
- `POST /violations/{id}/review` — approve/reject/return; `violations.review`; self-approval forbidden.
- `POST /violations/{id}/assessment` — enter the assessment amount manually; `violations.assess`. `assessed_amount` and `basis_note` are supplied by an authorized user. The server does not calculate energy loss, fines, or penalties. Re-assessment is blocked; corrections require a future audited correction workflow.
- `PATCH /violations/{id}/attendance` — record subscriber attendance after review; `violations.attendance.update`.
- `POST /violations/{id}/payments` — record partial/full payment; `payments.record`; requires approved manually assessed violation and prevents overpayment.
- `POST /sync/operations` — supported offline `violation.create`, requires `Idempotency-Key` header.

## Dedicated roles and permissions module
All access-policy administration is isolated under `/admin/access`; other user/department screens must not mutate roles or permissions.
- `GET /admin/access/permissions` — permission catalogue; `admin.access.manage`.
- `GET /admin/access/roles` — roles and their permission codes.
- `POST /admin/access/roles` — create a role.
- `PUT /admin/access/roles/{role_id}/permissions` — replace the role's permission set; unknown permission codes are rejected.
- `GET /admin/access/users?q=...` — list users and their assigned roles (maximum 100 results).
- `PUT /admin/access/users/{user_id}/roles` — replace a user's role assignments; unknown role IDs are rejected.

Every access-policy mutation is audited. The API prevents the acting user from removing their own final active access-management grant. This is an initial RBAC administration API; field-level and per-screen visibility policies are not yet implemented.

- `GET /health` — health check.

This API is an evolving vertical slice, not a complete production API catalogue.

### Manual assessment correction
`POST /api/v1/violations/{violation_id}/assessment/corrections`

Requires `violations.assessment.correct`. Body: `corrected_amount` (positive decimal) and `reason` (10–2000 characters). The endpoint preserves each prior amount in `assessment_corrections`, records the actor and timestamp, writes an audit event atomically, and refuses a corrected amount below the sum of payments already recorded. It does not calculate energy loss or fines; authorized staff enter amounts manually.

## Geographic meter markers

`GET /api/v1/map/meters` returns a paginated set of meters with valid latitude/longitude only. It requires `subscribers.read` and supports `min_lat`, `max_lat`, `min_lon`, `max_lon`, `transformer`, `neighborhood`, `q`, `limit` (1–2000), and `offset`. Coordinates outside WGS84 ranges and null coordinates are excluded. The endpoint does not infer or generate coordinates. The response contains meter/subscriber identifiers, meter number, subscriber name/number, optional phone, neighborhood, transformer, and coordinates. Apply client-side privacy and role-specific field policy before displaying any optional personal fields.

### Offline subscriber reference catalog
`GET /api/v1/subscribers/catalog` requires `subscribers.read` and returns a paginated reference-data snapshot for authorized field devices. Parameters: `limit` (1–500, default 200) and `offset` (default 0). Response: `items`, `total`, `limit`, `offset`, and `has_more`. Each subscriber includes its meters and their available metadata/coordinates. The mobile client downloads pages and replaces its previous subscriber cache only after the full download count matches the server-reported total. This endpoint is a full paginated snapshot, not an incremental change feed; large deployments should add a server-maintained dataset revision/change cursor before relying on frequent delta sync.

## Reporting APIs
- `GET /api/v1/reports/violations` — filtered violation register with manual assessment, paid total, outstanding balance, payment state, neighborhood, and transformer. Requires `reports.read`.
- `GET /api/v1/reports/violations/export` — RTL Excel workbook for the same filters. Requires `reports.export`.
- `GET /api/v1/reports/tasks` — field-task register with date/status filters. Requires `reports.read`.
- `GET /api/v1/reports/tasks/export` — RTL Excel workbook for field tasks. Requires `reports.export`.
- `GET /api/v1/reports/operations/summary` — aggregate counts by violation/task status and payment totals. Requires `reports.read`.

Date filters use inclusive `date_from` and `date_to` calendar days. Report queries are capped at 10,000 rows; responses indicate truncation where applicable. Exports currently use XLSX. Arabic PDF export is intentionally not claimed until a proper Arabic shaping/bidi rendering dependency and font packaging are available and validated.

## Payment ledger

`GET /api/v1/payments/ledger` is a read-only financial ledger endpoint. It requires the dedicated `payments.read` permission and supports `date_from`, `date_to`, `reference`, `recorded_by`, `violation_id`, `limit` (1–500), and `offset`. Date filters apply to the payment creation date, not the parent violation date. The response includes the filtered row count, aggregate amount across the full filtered result set, pagination metadata, and payment/subscriber/meter/recorder details. It does not mutate payment records or grant access to payment creation.

### Daily payment collection summary
`GET /api/v1/payments/collections/summary` requires `payments.reconcile`. Optional query parameters: `date_from`, `date_to`, and `recorded_by`. The response groups recorded payments by date and recorder and returns count and decimal totals. This endpoint is read-only and explicitly does not represent an approved financial close or settlement.
