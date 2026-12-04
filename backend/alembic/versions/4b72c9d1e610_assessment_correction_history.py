"""Persist immutable history for manually corrected violation assessments."""
from alembic import op
import sqlalchemy as sa

revision = '4b72c9d1e610'
down_revision = '170a59a95d9a'
branch_labels = None
depends_on = None

def upgrade():
    op.create_table(
        'assessment_corrections',
        sa.Column('id', sa.String(36), nullable=False),
        sa.Column('violation_id', sa.String(36), nullable=False),
        sa.Column('previous_amount', sa.Numeric(14, 2), nullable=False),
        sa.Column('corrected_amount', sa.Numeric(14, 2), nullable=False),
        sa.Column('reason', sa.Text(), nullable=False),
        sa.Column('corrected_by', sa.String(36), nullable=False),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.ForeignKeyConstraint(['violation_id'], ['violations.id']),
        sa.ForeignKeyConstraint(['corrected_by'], ['users.id']),
        sa.PrimaryKeyConstraint('id'),
    )
    op.create_index('ix_assessment_corrections_violation_id', 'assessment_corrections', ['violation_id'])

def downgrade():
    op.drop_index('ix_assessment_corrections_violation_id', table_name='assessment_corrections')
    op.drop_table('assessment_corrections')
