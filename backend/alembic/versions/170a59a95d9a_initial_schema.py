"""Create the initial Go Green Power relational schema."""
from alembic import op
import sqlalchemy as sa

revision = '170a59a95d9a'
down_revision = None
branch_labels = None
depends_on = None

def upgrade():
    op.create_table('permissions', sa.Column('id', sa.String(36), nullable=False), sa.Column('code', sa.String(120), nullable=False), sa.Column('description', sa.String(240), nullable=False), sa.PrimaryKeyConstraint('id'), sa.UniqueConstraint('code'))
    op.create_table('roles', sa.Column('id', sa.String(36), nullable=False), sa.Column('name', sa.String(80), nullable=False), sa.PrimaryKeyConstraint('id'), sa.UniqueConstraint('name'))
    op.create_table('subscribers', sa.Column('id', sa.String(36), nullable=False), sa.Column('subscriber_no', sa.String(80), nullable=False), sa.Column('full_name', sa.String(180), nullable=False), sa.Column('phone', sa.String(40), nullable=True), sa.Column('neighborhood', sa.String(120), nullable=True), sa.PrimaryKeyConstraint('id'))
    op.create_index('ix_subscribers_full_name', 'subscribers', ['full_name'])
    op.create_index('ix_subscribers_phone', 'subscribers', ['phone'])
    op.create_index('ix_subscribers_subscriber_no', 'subscribers', ['subscriber_no'], unique=True)
    op.create_table('users', sa.Column('id', sa.String(36), nullable=False), sa.Column('username', sa.String(80), nullable=False), sa.Column('password_hash', sa.String(255), nullable=False), sa.Column('full_name', sa.String(180), nullable=False), sa.Column('is_active', sa.Boolean(), nullable=False), sa.Column('created_at', sa.DateTime(timezone=True), nullable=False), sa.PrimaryKeyConstraint('id'))
    op.create_index('ix_users_username', 'users', ['username'], unique=True)
    op.create_table('audit_logs', sa.Column('id', sa.String(36), nullable=False), sa.Column('actor_id', sa.String(36), nullable=False), sa.Column('action', sa.String(120), nullable=False), sa.Column('entity_type', sa.String(80), nullable=False), sa.Column('entity_id', sa.String(36), nullable=False), sa.Column('details', sa.Text(), nullable=False), sa.Column('created_at', sa.DateTime(timezone=True), nullable=False), sa.ForeignKeyConstraint(['actor_id'], ['users.id']), sa.PrimaryKeyConstraint('id'))
    op.create_index('ix_audit_logs_actor_id', 'audit_logs', ['actor_id'])
    op.create_table('field_tasks', sa.Column('id', sa.String(36), nullable=False), sa.Column('title', sa.String(180), nullable=False), sa.Column('description', sa.Text(), nullable=False), sa.Column('assigned_user_id', sa.String(36), nullable=True), sa.Column('status', sa.String(30), nullable=False), sa.Column('latitude', sa.Float(), nullable=True), sa.Column('longitude', sa.Float(), nullable=True), sa.Column('created_at', sa.DateTime(timezone=True), nullable=False), sa.ForeignKeyConstraint(['assigned_user_id'], ['users.id']), sa.PrimaryKeyConstraint('id'))
    op.create_index('ix_field_tasks_assigned_user_id', 'field_tasks', ['assigned_user_id'])
    op.create_table('meters', sa.Column('id', sa.String(36), nullable=False), sa.Column('meter_no', sa.String(80), nullable=False), sa.Column('subscriber_id', sa.String(36), nullable=False), sa.Column('transformer', sa.String(100), nullable=True), sa.Column('meter_type', sa.String(80), nullable=True), sa.Column('subscribed_at', sa.String(20), nullable=True), sa.Column('latitude', sa.Float(), nullable=True), sa.Column('longitude', sa.Float(), nullable=True), sa.ForeignKeyConstraint(['subscriber_id'], ['subscribers.id']), sa.PrimaryKeyConstraint('id'))
    op.create_index('ix_meters_meter_no', 'meters', ['meter_no'], unique=True)
    op.create_index('ix_meters_subscriber_id', 'meters', ['subscriber_id'])
    op.create_table('role_permissions', sa.Column('role_id', sa.String(36), nullable=False), sa.Column('permission_id', sa.String(36), nullable=False), sa.ForeignKeyConstraint(['permission_id'], ['permissions.id'], ondelete='CASCADE'), sa.ForeignKeyConstraint(['role_id'], ['roles.id'], ondelete='CASCADE'), sa.PrimaryKeyConstraint('role_id', 'permission_id'))
    op.create_table('sync_receipts', sa.Column('id', sa.String(36), nullable=False), sa.Column('user_id', sa.String(36), nullable=False), sa.Column('idempotency_key', sa.String(100), nullable=False), sa.Column('result_json', sa.Text(), nullable=False), sa.ForeignKeyConstraint(['user_id'], ['users.id']), sa.PrimaryKeyConstraint('id'), sa.UniqueConstraint('user_id', 'idempotency_key'))
    op.create_index('ix_sync_receipts_user_id', 'sync_receipts', ['user_id'])
    op.create_table('user_roles', sa.Column('user_id', sa.String(36), nullable=False), sa.Column('role_id', sa.String(36), nullable=False), sa.ForeignKeyConstraint(['role_id'], ['roles.id'], ondelete='CASCADE'), sa.ForeignKeyConstraint(['user_id'], ['users.id'], ondelete='CASCADE'), sa.PrimaryKeyConstraint('user_id', 'role_id'))
    op.create_table('violations', sa.Column('id', sa.String(36), nullable=False), sa.Column('meter_id', sa.String(36), nullable=False), sa.Column('reported_by', sa.String(36), nullable=False), sa.Column('description', sa.Text(), nullable=False), sa.Column('status', sa.String(30), nullable=False), sa.Column('attendance_status', sa.String(30), nullable=False), sa.Column('payment_status', sa.String(30), nullable=False), sa.Column('assessed_amount', sa.Numeric(14, 2), nullable=True), sa.Column('created_at', sa.DateTime(timezone=True), nullable=False), sa.ForeignKeyConstraint(['meter_id'], ['meters.id']), sa.ForeignKeyConstraint(['reported_by'], ['users.id']), sa.PrimaryKeyConstraint('id'))
    op.create_index('ix_violations_meter_id', 'violations', ['meter_id'])
    op.create_table('payments', sa.Column('id', sa.String(36), nullable=False), sa.Column('violation_id', sa.String(36), nullable=False), sa.Column('amount', sa.Numeric(14, 2), nullable=False), sa.Column('reference', sa.String(120), nullable=False), sa.Column('recorded_by', sa.String(36), nullable=False), sa.Column('created_at', sa.DateTime(timezone=True), nullable=False), sa.ForeignKeyConstraint(['recorded_by'], ['users.id']), sa.ForeignKeyConstraint(['violation_id'], ['violations.id']), sa.PrimaryKeyConstraint('id'), sa.UniqueConstraint('reference'))
    op.create_index('ix_payments_violation_id', 'payments', ['violation_id'])

def downgrade():
    op.drop_index('ix_payments_violation_id', table_name='payments'); op.drop_table('payments')
    op.drop_index('ix_violations_meter_id', table_name='violations'); op.drop_table('violations')
    op.drop_table('user_roles'); op.drop_index('ix_sync_receipts_user_id', table_name='sync_receipts'); op.drop_table('sync_receipts')
    op.drop_table('role_permissions'); op.drop_index('ix_meters_subscriber_id', table_name='meters'); op.drop_index('ix_meters_meter_no', table_name='meters'); op.drop_table('meters')
    op.drop_index('ix_field_tasks_assigned_user_id', table_name='field_tasks'); op.drop_table('field_tasks')
    op.drop_index('ix_audit_logs_actor_id', table_name='audit_logs'); op.drop_table('audit_logs')
    op.drop_index('ix_users_username', table_name='users'); op.drop_table('users')
    op.drop_index('ix_subscribers_subscriber_no', table_name='subscribers'); op.drop_index('ix_subscribers_phone', table_name='subscribers'); op.drop_index('ix_subscribers_full_name', table_name='subscribers'); op.drop_table('subscribers')
    op.drop_table('roles'); op.drop_table('permissions')
