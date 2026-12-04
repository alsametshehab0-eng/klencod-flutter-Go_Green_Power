# Security notes

- Passwords are Argon2id hashes; plaintext passwords are never persisted.
- Access/refresh token types are distinguished and checked.
- All operational endpoints require authentication and server-side permission checks.
- The initial administrator is created only by `python -m app.core.bootstrap`; no credentials are shipped.
- Set `JWT_SECRET_KEY` to a unique random secret of at least 32 characters and `ENVIRONMENT=production` in production.
- Never ship `.env`, Neon credentials, Fly tokens, or signing keys.
- Configure exact CORS origins; an empty list disables CORS middleware rather than allowing all origins.
- File uploads are not implemented; do not accept untrusted attachments until content sniffing, size limits, malware scanning, and private storage policies are implemented.
- Rate limiting, refresh-token revocation/rotation storage, device/session management, and field-level response filtering remain outstanding.
