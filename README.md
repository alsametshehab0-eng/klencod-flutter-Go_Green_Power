# Go Green Power

Arabic-first Flutter Android field operations client and FastAPI backend. This repository is an isolated initial implementation created in the ChatGPT execution workspace. See `docs/ARCHITECTURE.md` and `docs/FINAL_REPORT.md` for scope and verified limitations.

## Quick start

- Backend: see `docs/USER_GUIDE.md`; install `backend/requirements.txt`, apply Alembic migrations, create the first admin explicitly, then run Uvicorn.
- Android: install Flutter stable and Android SDK, run `flutter pub get` in `apps/mobile`, then `flutter run` with `--dart-define=API_BASE_URL=...`.

No production secrets, customer data, fake subscribers, tariff rules, official boundary data, or signing keys are included.
