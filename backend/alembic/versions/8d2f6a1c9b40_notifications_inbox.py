"""Add per-user in-app notifications inbox."""
from alembic import op
import sqlalchemy as sa

revision = '8d2f6a1c9b40'
down_revision = '6c81a4e2b907'
branch_labels = None
depends_on = None

def upgrade():
    op.create_table(
        'notifications',
        sa.Column('id', sa.String(length=36), primary_key=True),
        sa.Column('recipient_id', sa.String(length=36), sa.ForeignKey('users.id', ondelete='CASCADE'), nullable=False),
        sa.Column('category', sa.String(length=60), nullable=False),
        sa.Column('title', sa.String(length=180), nullable=False),
        sa.Column('body', sa.Text(), nullable=False, server_default=''),
        sa.Column('entity_type', sa.String(length=60), nullable=True),
        sa.Column('entity_id', sa.String(length=36), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('read_at', sa.DateTime(timezone=True), nullable=True),
    )
    op.create_index('ix_notifications_recipient_id', 'notifications', ['recipient_id'])
    op.create_index('ix_notifications_recipient_created', 'notifications', ['recipient_id', 'created_at'])
    op.create_index('ix_notifications_recipient_read', 'notifications', ['recipient_id', 'read_at'])

def downgrade():
    op.drop_index('ix_notifications_recipient_read', table_name='notifications')
    op.drop_index('ix_notifications_recipient_created', table_name='notifications')
    op.drop_index('ix_notifications_recipient_id', table_name='notifications')
    op.drop_table('notifications')
