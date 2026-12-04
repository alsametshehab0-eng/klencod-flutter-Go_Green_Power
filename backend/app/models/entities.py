import uuid
from decimal import Decimal
from datetime import datetime, timezone
from sqlalchemy import String, Boolean, DateTime, ForeignKey, Text, Float, Integer, Numeric, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship
from app.core.database import Base

def uid(): return str(uuid.uuid4())
def now(): return datetime.now(timezone.utc)

class User(Base):
    __tablename__ = 'users'
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    username: Mapped[str] = mapped_column(String(80), unique=True, index=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    full_name: Mapped[str] = mapped_column(String(180))
    is_active: Mapped[bool] = mapped_column(Boolean, default=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=now)
    roles: Mapped[list['Role']] = relationship(secondary='user_roles', back_populates='users')

class Role(Base):
    __tablename__ = 'roles'
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    name: Mapped[str] = mapped_column(String(80), unique=True)
    users: Mapped[list[User]] = relationship(secondary='user_roles', back_populates='roles')
    permissions: Mapped[list['Permission']] = relationship(secondary='role_permissions', back_populates='roles')

class Permission(Base):
    __tablename__ = 'permissions'
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    code: Mapped[str] = mapped_column(String(120), unique=True)
    description: Mapped[str] = mapped_column(String(240), default='')
    roles: Mapped[list[Role]] = relationship(secondary='role_permissions', back_populates='permissions')

class UserRole(Base):
    __tablename__='user_roles'
    user_id: Mapped[str]=mapped_column(ForeignKey('users.id',ondelete='CASCADE'),primary_key=True)
    role_id: Mapped[str]=mapped_column(ForeignKey('roles.id',ondelete='CASCADE'),primary_key=True)
class RolePermission(Base):
    __tablename__='role_permissions'
    role_id: Mapped[str]=mapped_column(ForeignKey('roles.id',ondelete='CASCADE'),primary_key=True)
    permission_id: Mapped[str]=mapped_column(ForeignKey('permissions.id',ondelete='CASCADE'),primary_key=True)

class Subscriber(Base):
    __tablename__='subscribers'
    id: Mapped[str]=mapped_column(String(36),primary_key=True,default=uid)
    subscriber_no: Mapped[str]=mapped_column(String(80),unique=True,index=True)
    full_name: Mapped[str]=mapped_column(String(180),index=True)
    phone: Mapped[str|None]=mapped_column(String(40),index=True,nullable=True)
    neighborhood: Mapped[str|None]=mapped_column(String(120),nullable=True)
    meters: Mapped[list['Meter']]=relationship(back_populates='subscriber')
class Meter(Base):
    __tablename__='meters'
    id: Mapped[str]=mapped_column(String(36),primary_key=True,default=uid)
    meter_no: Mapped[str]=mapped_column(String(80),unique=True,index=True)
    subscriber_id: Mapped[str]=mapped_column(ForeignKey('subscribers.id'),index=True)
    transformer: Mapped[str|None]=mapped_column(String(100),nullable=True)
    meter_type: Mapped[str|None]=mapped_column(String(80),nullable=True)
    subscribed_at: Mapped[str|None]=mapped_column(String(20),nullable=True)
    latitude: Mapped[float|None]=mapped_column(Float,nullable=True)
    longitude: Mapped[float|None]=mapped_column(Float,nullable=True)
    subscriber: Mapped[Subscriber]=relationship(back_populates='meters')

class FieldTask(Base):
    __tablename__='field_tasks'
    id: Mapped[str]=mapped_column(String(36),primary_key=True,default=uid)
    title: Mapped[str]=mapped_column(String(180))
    description: Mapped[str]=mapped_column(Text,default='')
    assigned_user_id: Mapped[str|None]=mapped_column(ForeignKey('users.id'),nullable=True,index=True)
    status: Mapped[str]=mapped_column(String(30),default='assigned')
    latitude: Mapped[float|None]=mapped_column(Float,nullable=True)
    longitude: Mapped[float|None]=mapped_column(Float,nullable=True)
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True),default=now)

class Violation(Base):
    __tablename__='violations'
    id: Mapped[str]=mapped_column(String(36),primary_key=True,default=uid)
    meter_id: Mapped[str]=mapped_column(ForeignKey('meters.id'),index=True)
    reported_by: Mapped[str]=mapped_column(ForeignKey('users.id'))
    description: Mapped[str]=mapped_column(Text)
    status: Mapped[str]=mapped_column(String(30),default='submitted')
    attendance_status: Mapped[str]=mapped_column(String(30),default='unknown')
    payment_status: Mapped[str]=mapped_column(String(30),default='unassessed')
    assessed_amount: Mapped[Decimal|None]=mapped_column(Numeric(14,2),nullable=True)
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True),default=now)
    payments: Mapped[list['Payment']]=relationship(back_populates='violation')
    reporter: Mapped['User']=relationship(foreign_keys=[reported_by])
    meter: Mapped['Meter']=relationship(foreign_keys=[meter_id])
class Payment(Base):
    __tablename__='payments'
    id: Mapped[str]=mapped_column(String(36),primary_key=True,default=uid)
    violation_id: Mapped[str]=mapped_column(ForeignKey('violations.id'),index=True)
    amount: Mapped[Decimal]=mapped_column(Numeric(14,2))
    reference: Mapped[str]=mapped_column(String(120),unique=True)
    recorded_by: Mapped[str]=mapped_column(ForeignKey('users.id'))
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True),default=now)
    violation: Mapped[Violation]=relationship(back_populates='payments')
class AuditLog(Base):
    __tablename__='audit_logs'
    id: Mapped[str]=mapped_column(String(36),primary_key=True,default=uid)
    actor_id: Mapped[str]=mapped_column(ForeignKey('users.id'),index=True)
    action: Mapped[str]=mapped_column(String(120))
    entity_type: Mapped[str]=mapped_column(String(80))
    entity_id: Mapped[str]=mapped_column(String(36))
    details: Mapped[str]=mapped_column(Text,default='')
    created_at: Mapped[datetime]=mapped_column(DateTime(timezone=True),default=now)
class SyncReceipt(Base):
    __tablename__='sync_receipts'
    id: Mapped[str]=mapped_column(String(36),primary_key=True,default=uid)
    user_id: Mapped[str]=mapped_column(ForeignKey('users.id'),index=True)
    idempotency_key: Mapped[str]=mapped_column(String(100))
    request_hash: Mapped[str]=mapped_column(String(64), nullable=False, default='')
    result_json: Mapped[str]=mapped_column(Text)
    __table_args__=(UniqueConstraint('user_id','idempotency_key'),)


class AssessmentCorrection(Base):
    __tablename__ = 'assessment_corrections'
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    violation_id: Mapped[str] = mapped_column(ForeignKey('violations.id'), index=True)
    previous_amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    corrected_amount: Mapped[Decimal] = mapped_column(Numeric(14, 2), nullable=False)
    reason: Mapped[str] = mapped_column(Text, nullable=False)
    corrected_by: Mapped[str] = mapped_column(ForeignKey('users.id'), nullable=False)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=now, nullable=False)


class Notification(Base):
    __tablename__ = 'notifications'
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    recipient_id: Mapped[str] = mapped_column(ForeignKey('users.id', ondelete='CASCADE'), index=True, nullable=False)
    category: Mapped[str] = mapped_column(String(60), nullable=False)
    title: Mapped[str] = mapped_column(String(180), nullable=False)
    body: Mapped[str] = mapped_column(Text, default='', nullable=False)
    entity_type: Mapped[str | None] = mapped_column(String(60), nullable=True)
    entity_id: Mapped[str | None] = mapped_column(String(36), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=now, nullable=False)
    read_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
