# Database model

Tables: `users`, `roles`, `permissions`, `user_roles`, `role_permissions`, `subscribers`, `meters`, `field_tasks`, `violations`, `payments`, `audit_logs`, `sync_receipts`.

Relationships: users↔roles is many-to-many; roles↔permissions is many-to-many; subscribers→meters is one-to-many; violations→payments is one-to-many. Meters carry nullable coordinates. Coordinates are only treated as valid when both are non-null, non-zero, and within latitude/longitude bounds.

Apply migrations from `backend/`: `alembic upgrade head`. PostgreSQL connection strings should use `postgresql+psycopg://...?...sslmode=require` for Neon. Do not run destructive migrations against production without a separately approved change plan.
