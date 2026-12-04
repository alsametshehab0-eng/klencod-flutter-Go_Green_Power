import os
import sqlite3
import subprocess
import sys
from pathlib import Path


def test_fresh_database_migration_creates_schema_and_downgrades(tmp_path):
    backend = Path(__file__).resolve().parents[1]
    database = tmp_path / 'fresh.sqlite3'
    env = os.environ.copy()
    env['PYTHONPATH'] = str(backend)
    env['DATABASE_URL'] = f'sqlite:///{database.as_posix()}'
    subprocess.run([sys.executable, '-m', 'alembic', 'upgrade', 'head'], cwd=backend, env=env, check=True, capture_output=True, text=True)
    with sqlite3.connect(database) as connection:
        tables = {row[0] for row in connection.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        assert {'users','roles','permissions','user_roles','role_permissions','subscribers','meters','field_tasks','violations','payments','audit_logs','sync_receipts','assessment_corrections','notifications','alembic_version'} <= tables
        assert connection.execute('SELECT version_num FROM alembic_version').fetchone()[0] == '8d2f6a1c9b40'
        columns = {row[1] for row in connection.execute('PRAGMA table_info(sync_receipts)')}
        assert 'request_hash' in columns
    subprocess.run([sys.executable, '-m', 'alembic', 'downgrade', 'base'], cwd=backend, env=env, check=True, capture_output=True, text=True)
    with sqlite3.connect(database) as connection:
        tables = {row[0] for row in connection.execute("SELECT name FROM sqlite_master WHERE type='table'")}
        assert not ({'users','subscribers','meters','violations','payments','assessment_corrections'} & tables)
