"""Bind offline sync idempotency keys to canonical request hashes."""
from alembic import op
import sqlalchemy as sa

revision = '6c81a4e2b907'
down_revision = '4b72c9d1e610'
branch_labels = None
depends_on = None

def upgrade():
    op.add_column('sync_receipts', sa.Column('request_hash', sa.String(length=64), nullable=False, server_default=''))

def downgrade():
    op.drop_column('sync_receipts', 'request_hash')
