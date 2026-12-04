# Field task correction workflow

Completed field tasks are terminal for the technician-facing `PATCH /api/v1/tasks/{task_id}/status` endpoint. A supervisor may correct a completed task through:

`POST /api/v1/admin/tasks/{task_id}/correction`

Required permission: `tasks.correct`.

Example request:

```json
{
  "status": "in_progress",
  "reason": "Supervisor verified that field work was not actually completed"
}
```

Allowed target statuses: `assigned`, `in_progress`, `blocked`.

Rules:
- Only a currently completed task can be corrected.
- A reason of at least 10 characters is mandatory.
- The task row is locked where the database supports row-level locking.
- The state transition and audit record are committed in one transaction.
- Reassigning permissions is not part of this endpoint. Grant `tasks.correct` only through the dedicated roles/permissions administration workflow.
- This endpoint does not send the task to a different employee; assignment changes remain a separate administrative operation.
