import json, uuid, hashlib
from io import BytesIO
from datetime import date, datetime, time, timedelta
from fastapi.responses import StreamingResponse
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
from decimal import Decimal
from fastapi import APIRouter, Depends, HTTPException, Query, Header
from sqlalchemy import or_, select, func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, joinedload
from app.core.database import get_db
from app.core.security import current_user, require_permission, verify_password, create_token, hash_password
from app.models.entities import User, Role, Permission, Subscriber, Meter, Violation, Payment, FieldTask, AuditLog, SyncReceipt, AssessmentCorrection, Notification
from app.schemas.contracts import LoginIn, TokenOut, RefreshIn, ViolationCreate, ReviewIn, PaymentIn, TaskStatusIn, ViolationAssessmentIn, ViolationAttendanceIn, RoleCreateIn, RolePermissionsIn, UserRolesIn, AdminUserCreateIn, AdminUserActiveIn, ViolationAssessmentCorrectionIn, TaskCorrectionIn, SubscriberCreateIn, SubscriberUpdateIn, MeterCreateIn, MeterUpdateIn
import jwt
from app.core.config import settings

router=APIRouter()
def audit(db,user,action,kind,eid,details=''):
    db.add(AuditLog(actor_id=user.id,action=action,entity_type=kind,entity_id=eid,details=details))

def notify(db, recipient_id, category, title, body, entity_type=None, entity_id=None):
    if recipient_id:
        db.add(Notification(recipient_id=recipient_id, category=category, title=title, body=body, entity_type=entity_type, entity_id=entity_id))

@router.post('/auth/login',response_model=TokenOut)
def login(data:LoginIn,db:Session=Depends(get_db)):
    user=db.scalar(select(User).where(User.username==data.username))
    if not user or not user.is_active or not verify_password(data.password,user.password_hash): raise HTTPException(401,'Invalid credentials')
    return TokenOut(access_token=create_token(user),refresh_token=create_token(user,'refresh'))

@router.post('/auth/refresh',response_model=TokenOut)
def refresh(data:RefreshIn,db:Session=Depends(get_db)):
    try:
        p=jwt.decode(data.refresh_token,settings.jwt_secret_key,algorithms=[settings.jwt_algorithm])
        if p.get('type')!='refresh': raise ValueError()
        user=db.get(User,p['sub'])
        if not user or not user.is_active: raise ValueError()
    except Exception: raise HTTPException(401,'Invalid refresh token')
    return TokenOut(access_token=create_token(user),refresh_token=create_token(user,'refresh'))

@router.get('/auth/me')
def me(user:User=Depends(current_user)):
    return {'id':user.id,'username':user.username,'full_name':user.full_name,'roles':[r.name for r in user.roles],'permissions':sorted({p.code for r in user.roles for p in r.permissions})}

@router.get('/subscribers')
def search_subscribers(q:str=Query(min_length=1,max_length=100),db:Session=Depends(get_db),user:User=Depends(require_permission('subscribers.read'))):
    stmt=select(Subscriber).outerjoin(Meter).where(or_(Subscriber.subscriber_no.ilike(f'%{q}%'),Subscriber.full_name.ilike(f'%{q}%'),Subscriber.phone.ilike(f'%{q}%'),Meter.meter_no.ilike(f'%{q}%'))).options(joinedload(Subscriber.meters)).limit(50)
    rows=db.scalars(stmt).unique().all()
    return [{'id':s.id,'subscriber_no':s.subscriber_no,'full_name':s.full_name,'phone':s.phone,'neighborhood':s.neighborhood,'meters':[{'id':m.id,'meter_no':m.meter_no,'transformer':m.transformer,'meter_type':m.meter_type,'subscribed_at':m.subscribed_at,'latitude':m.latitude,'longitude':m.longitude,'has_valid_coordinates':bool(m.latitude and m.longitude and -90<=m.latitude<=90 and -180<=m.longitude<=180)} for m in s.meters]} for s in rows]

@router.get('/admin/reference-data')
def admin_reference_data(db: Session = Depends(get_db), user: User = Depends(require_permission('subscribers.manage'))):
    """Distinct neighborhoods and transformer labels; these remain reference values, not invented entities."""
    neighborhoods = db.scalars(select(Subscriber.neighborhood).where(Subscriber.neighborhood.is_not(None)).distinct().order_by(Subscriber.neighborhood)).all()
    transformers = db.scalars(select(Meter.transformer).where(Meter.transformer.is_not(None)).distinct().order_by(Meter.transformer)).all()
    return {'neighborhoods': neighborhoods, 'transformers': transformers,
            'subscriber_count': db.scalar(select(func.count(Subscriber.id))) or 0,
            'meter_count': db.scalar(select(func.count(Meter.id))) or 0}


@router.post('/admin/subscribers', status_code=201)
def admin_create_subscriber(data: SubscriberCreateIn, db: Session = Depends(get_db), user: User = Depends(require_permission('subscribers.manage'))):
    if db.scalar(select(Subscriber).where(Subscriber.subscriber_no == data.subscriber_no.strip())):
        raise HTTPException(409, 'Subscriber number already exists')
    subscriber = Subscriber(subscriber_no=data.subscriber_no.strip(), full_name=data.full_name.strip(),
                            phone=data.phone.strip() if data.phone else None,
                            neighborhood=data.neighborhood.strip() if data.neighborhood else None)
    try:
        db.add(subscriber); db.flush()
        audit(db, user, 'subscriber.created', 'subscriber', subscriber.id, subscriber.subscriber_no)
        db.commit()
        return {'id': subscriber.id, 'subscriber_no': subscriber.subscriber_no, 'full_name': subscriber.full_name,
                'phone': subscriber.phone, 'neighborhood': subscriber.neighborhood, 'meters': []}
    except IntegrityError:
        db.rollback(); raise HTTPException(409, 'Subscriber number already exists')
    except Exception:
        db.rollback(); raise


@router.patch('/admin/subscribers/{subscriber_id}')
def admin_update_subscriber(subscriber_id: str, data: SubscriberUpdateIn, db: Session = Depends(get_db), user: User = Depends(require_permission('subscribers.manage'))):
    subscriber = db.scalar(select(Subscriber).where(Subscriber.id == subscriber_id).with_for_update())
    if not subscriber: raise HTTPException(404, 'Subscriber not found')
    previous = f'name={subscriber.full_name};phone={subscriber.phone};neighborhood={subscriber.neighborhood}'
    subscriber.full_name = data.full_name.strip()
    subscriber.phone = data.phone.strip() if data.phone else None
    subscriber.neighborhood = data.neighborhood.strip() if data.neighborhood else None
    try:
        audit(db, user, 'subscriber.updated', 'subscriber', subscriber.id, f'{previous} -> name={subscriber.full_name};phone={subscriber.phone};neighborhood={subscriber.neighborhood}')
        db.commit()
        return {'id': subscriber.id, 'subscriber_no': subscriber.subscriber_no, 'full_name': subscriber.full_name,
                'phone': subscriber.phone, 'neighborhood': subscriber.neighborhood}
    except Exception:
        db.rollback(); raise


@router.post('/admin/meters', status_code=201)
def admin_create_meter(data: MeterCreateIn, db: Session = Depends(get_db), user: User = Depends(require_permission('subscribers.manage'))):
    if not db.get(Subscriber, data.subscriber_id): raise HTTPException(404, 'Subscriber not found')
    if db.scalar(select(Meter).where(Meter.meter_no == data.meter_no.strip())):
        raise HTTPException(409, 'Meter number already exists')
    if (data.latitude is None) != (data.longitude is None):
        raise HTTPException(422, 'Latitude and longitude must be provided together')
    meter = Meter(meter_no=data.meter_no.strip(), subscriber_id=data.subscriber_id,
                  transformer=data.transformer.strip() if data.transformer else None,
                  meter_type=data.meter_type.strip() if data.meter_type else None,
                  subscribed_at=data.subscribed_at, latitude=data.latitude, longitude=data.longitude)
    try:
        db.add(meter); db.flush()
        audit(db, user, 'meter.created', 'meter', meter.id, f'meter_no={meter.meter_no};subscriber_id={meter.subscriber_id}')
        db.commit()
        return {'id': meter.id, 'meter_no': meter.meter_no, 'subscriber_id': meter.subscriber_id,
                'transformer': meter.transformer, 'meter_type': meter.meter_type,
                'subscribed_at': meter.subscribed_at, 'latitude': meter.latitude, 'longitude': meter.longitude}
    except IntegrityError:
        db.rollback(); raise HTTPException(409, 'Meter number already exists')
    except Exception:
        db.rollback(); raise


@router.patch('/admin/meters/{meter_id}')
def admin_update_meter(meter_id: str, data: MeterUpdateIn, db: Session = Depends(get_db), user: User = Depends(require_permission('subscribers.manage'))):
    meter = db.scalar(select(Meter).where(Meter.id == meter_id).with_for_update())
    if not meter: raise HTTPException(404, 'Meter not found')
    if (data.latitude is None) != (data.longitude is None):
        raise HTTPException(422, 'Latitude and longitude must be provided together')
    previous = f'transformer={meter.transformer};type={meter.meter_type};lat={meter.latitude};lon={meter.longitude}'
    meter.transformer = data.transformer.strip() if data.transformer else None
    meter.meter_type = data.meter_type.strip() if data.meter_type else None
    meter.subscribed_at = data.subscribed_at
    meter.latitude, meter.longitude = data.latitude, data.longitude
    try:
        audit(db, user, 'meter.updated', 'meter', meter.id, f'{previous} -> transformer={meter.transformer};type={meter.meter_type};lat={meter.latitude};lon={meter.longitude}')
        db.commit()
        return {'id': meter.id, 'meter_no': meter.meter_no, 'subscriber_id': meter.subscriber_id,
                'transformer': meter.transformer, 'meter_type': meter.meter_type,
                'subscribed_at': meter.subscribed_at, 'latitude': meter.latitude, 'longitude': meter.longitude}
    except Exception:
        db.rollback(); raise


@router.get('/subscribers/catalog')
def subscribers_catalog(
    limit: int = Query(200, ge=1, le=500),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db),
    user: User = Depends(require_permission('subscribers.read')),
):
    """Paginated reference-data snapshot for authorized offline field-device caching."""
    total = db.query(Subscriber).count()
    rows = db.scalars(
        select(Subscriber).options(joinedload(Subscriber.meters))
        .order_by(Subscriber.id).offset(offset).limit(limit)
    ).unique().all()
    items = [{
        'id': subscriber.id,
        'subscriber_no': subscriber.subscriber_no,
        'full_name': subscriber.full_name,
        'phone': subscriber.phone,
        'neighborhood': subscriber.neighborhood,
        'meters': [{
            'id': meter.id, 'meter_no': meter.meter_no,
            'transformer': meter.transformer, 'meter_type': meter.meter_type,
            'subscribed_at': meter.subscribed_at,
            'latitude': meter.latitude, 'longitude': meter.longitude,
            'has_valid_coordinates': meter.latitude is not None and meter.longitude is not None
                and -90 <= meter.latitude <= 90 and -180 <= meter.longitude <= 180,
        } for meter in subscriber.meters],
    } for subscriber in rows]
    return {'items': items, 'total': total, 'limit': limit, 'offset': offset,
            'has_more': offset + len(items) < total}


@router.get('/map/meters')
def map_meter_markers(
    min_lat: float = Query(-90, ge=-90, le=90),
    max_lat: float = Query(90, ge=-90, le=90),
    min_lon: float = Query(-180, ge=-180, le=180),
    max_lon: float = Query(180, ge=-180, le=180),
    transformer: str | None = Query(default=None, max_length=100),
    neighborhood: str | None = Query(default=None, max_length=120),
    q: str | None = Query(default=None, min_length=1, max_length=100),
    limit: int = Query(500, ge=1, le=2000),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db),
    user: User = Depends(require_permission('subscribers.read')),
):
    """Return only geographically valid meter markers; never invent missing coordinates."""
    if min_lat > max_lat or min_lon > max_lon:
        raise HTTPException(422, 'Invalid geographic bounding box')
    stmt = select(Meter, Subscriber).join(Subscriber, Meter.subscriber_id == Subscriber.id).where(
        Meter.latitude.is_not(None), Meter.longitude.is_not(None),
        Meter.latitude >= min_lat, Meter.latitude <= max_lat,
        Meter.longitude >= min_lon, Meter.longitude <= max_lon,
        Meter.latitude >= -90, Meter.latitude <= 90,
        Meter.longitude >= -180, Meter.longitude <= 180,
    )
    if transformer:
        stmt = stmt.where(Meter.transformer == transformer)
    if neighborhood:
        stmt = stmt.where(Subscriber.neighborhood == neighborhood)
    if q:
        term = f'%{q}%'
        stmt = stmt.where(or_(Meter.meter_no.ilike(term), Subscriber.subscriber_no.ilike(term), Subscriber.full_name.ilike(term)))
    rows = db.execute(stmt.order_by(Meter.meter_no).offset(offset).limit(limit + 1)).all()
    has_more = len(rows) > limit
    rows = rows[:limit]
    return {
        'items': [{
            'meter_id': meter.id, 'meter_no': meter.meter_no,
            'subscriber_id': subscriber.id, 'subscriber_no': subscriber.subscriber_no,
            'subscriber_name': subscriber.full_name, 'phone': subscriber.phone,
            'neighborhood': subscriber.neighborhood, 'transformer': meter.transformer,
            'latitude': meter.latitude, 'longitude': meter.longitude,
        } for meter, subscriber in rows],
        'limit': limit, 'offset': offset, 'has_more': has_more,
    }


@router.get('/violations')
def list_violations(
    status: str | None = Query(default=None, pattern='^(submitted|approved|rejected|returned)$'),
    q: str | None = Query(default=None, min_length=1, max_length=100),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    user: User = Depends(require_permission('violations.read')),
):
    """Paginated violations register with subscriber, meter, reporter and payment totals."""
    stmt = select(Violation).options(
        joinedload(Violation.payments), joinedload(Violation.reporter),
        joinedload(Violation.meter).joinedload(Meter.subscriber)
    )
    if status: stmt = stmt.where(Violation.status == status)
    if q:
        term = f'%{q}%'
        stmt = stmt.where(or_(Violation.description.ilike(term),
            Violation.meter.has(Meter.meter_no.ilike(term)),
            Violation.meter.has(Meter.subscriber.has(or_(Subscriber.subscriber_no.ilike(term), Subscriber.full_name.ilike(term))))))
    count_stmt = select(func.count(Violation.id))
    if status: count_stmt = count_stmt.where(Violation.status == status)
    if q:
        term = f'%{q}%'
        count_stmt = count_stmt.where(or_(Violation.description.ilike(term), Violation.meter.has(Meter.meter_no.ilike(term)), Violation.meter.has(Meter.subscriber.has(or_(Subscriber.subscriber_no.ilike(term), Subscriber.full_name.ilike(term))))))
    total = db.scalar(count_stmt) or 0
    rows = db.scalars(stmt.order_by(Violation.created_at.desc(), Violation.id).offset(offset).limit(limit)).unique().all()
    items = []
    for v in rows:
        meter, sub = v.meter, v.meter.subscriber
        paid = sum((Decimal(str(p.amount)) for p in v.payments), Decimal('0.00'))
        items.append({'id': v.id, 'description': v.description, 'status': v.status,
            'attendance_status': v.attendance_status, 'payment_status': v.payment_status,
            'assessed_amount': str(v.assessed_amount) if v.assessed_amount is not None else None,
            'paid_total': str(paid), 'balance': str(Decimal(str(v.assessed_amount))-paid) if v.assessed_amount is not None else None,
            'created_at': v.created_at.isoformat() if v.created_at else None,
            'meter': {'id': meter.id, 'meter_no': meter.meter_no, 'transformer': meter.transformer},
            'subscriber': {'id': sub.id, 'subscriber_no': sub.subscriber_no, 'full_name': sub.full_name, 'phone': sub.phone, 'neighborhood': sub.neighborhood},
            'reporter': {'id': v.reporter.id, 'full_name': v.reporter.full_name}})
    return {'items': items, 'total': total, 'limit': limit, 'offset': offset, 'has_more': offset + len(items) < total}


@router.post('/violations')
def create_violation(data:ViolationCreate,db:Session=Depends(get_db),user:User=Depends(require_permission('violations.create'))):
    if not db.get(Meter,data.meter_id): raise HTTPException(404,'Meter not found')
    v=Violation(meter_id=data.meter_id,reported_by=user.id,description=data.description)
    db.add(v); db.flush(); audit(db,user,'violation.submitted','violation',v.id); db.commit()
    return {'id':v.id,'status':v.status}

@router.post('/violations/{violation_id}/review')
def review_violation(violation_id:str,data:ReviewIn,db:Session=Depends(get_db),user:User=Depends(require_permission('violations.review'))):
    # Serialize reviewers on PostgreSQL so two concurrent decisions cannot both
    # observe the same submitted state and write competing audit/notification rows.
    v=db.scalar(select(Violation).where(Violation.id==violation_id).with_for_update())
    if not v: raise HTTPException(404,'Violation not found')
    if v.reported_by==user.id: raise HTTPException(409,'Self-approval is forbidden')
    if v.status!='submitted': raise HTTPException(409,'Only submitted violations can be reviewed')
    try:
        v.status=data.decision
        audit(db,user,f'violation.{data.decision}','violation',v.id,data.note)
        notify(db, v.reported_by, 'violation.review', 'تمت مراجعة البلاغ', f'حالة البلاغ: {data.decision}', 'violation', v.id)
        db.commit()
        return {'id':v.id,'status':v.status}
    except Exception:
        db.rollback()
        raise

@router.post('/violations/{violation_id}/assessment')
def assess_violation(violation_id:str,data:ViolationAssessmentIn,db:Session=Depends(get_db),user:User=Depends(require_permission('violations.assess'))):
    v=db.scalar(select(Violation).where(Violation.id==violation_id).with_for_update())
    if not v: raise HTTPException(404,'Violation not found')
    if v.status!='approved': raise HTTPException(409,'Only approved violations can be assessed')
    if v.assessed_amount is not None or v.payments:
        raise HTTPException(409,'Assessment is already set or payments exist; use the formal correction workflow')
    try:
        v.assessed_amount=data.assessed_amount
        v.payment_status='unpaid'
        audit(db,user,'violation.assessed','violation',v.id,f'amount={data.assessed_amount};basis={data.basis_note}')
        notify(db, v.reported_by, 'violation.assessment', 'تم تسجيل تقييم المخالفة', 'تم إدخال مبلغ التقييم يدوياً من مستخدم مخوّل.', 'violation', v.id)
        db.commit()
        return {'id':v.id,'assessed_amount':str(v.assessed_amount),'payment_status':v.payment_status}
    except Exception:
        db.rollback()
        raise

@router.post('/violations/{violation_id}/assessment/corrections', status_code=201)
def correct_violation_assessment(violation_id: str, data: ViolationAssessmentCorrectionIn, db: Session = Depends(get_db), user: User = Depends(require_permission('violations.assessment.correct'))):
    v = db.scalar(select(Violation).where(Violation.id == violation_id).with_for_update())
    if not v:
        raise HTTPException(404, 'Violation not found')
    if v.status != 'approved' or v.assessed_amount is None:
        raise HTTPException(409, 'Only an assessed and approved violation can be corrected')
    try:
        previous = Decimal(str(v.assessed_amount))
        paid = sum((Decimal(str(payment.amount)) for payment in v.payments), start=Decimal('0.00'))
        corrected = data.corrected_amount
        if corrected < paid:
            raise HTTPException(409, 'Corrected amount cannot be lower than payments already recorded')
        correction = AssessmentCorrection(violation_id=v.id, previous_amount=previous, corrected_amount=corrected, reason=data.reason.strip(), corrected_by=user.id)
        db.add(correction)
        db.flush()
        v.assessed_amount = corrected
        v.payment_status = 'paid' if paid == corrected else ('partial' if paid > 0 else 'unpaid')
        audit(db, user, 'violation.assessment_corrected', 'violation', v.id, f'correction_id={correction.id};previous={previous};corrected={corrected};paid={paid};reason={data.reason.strip()}')
        notify(db, v.reported_by, 'violation.assessment_correction', 'تم تصحيح تقييم المخالفة', 'تم تعديل التقييم وفق إجراء تصحيح موثق.', 'violation', v.id)
        db.commit()
        return {'id': v.id, 'correction_id': correction.id, 'previous_amount': str(previous), 'assessed_amount': str(corrected), 'paid_total': str(paid), 'balance': str(corrected-paid), 'payment_status': v.payment_status}
    except Exception:
        db.rollback()
        raise


@router.patch('/violations/{violation_id}/attendance')
def update_violation_attendance(violation_id:str,data:ViolationAttendanceIn,db:Session=Depends(get_db),user:User=Depends(require_permission('violations.attendance.update'))):
    v=db.get(Violation,violation_id)
    if not v: raise HTTPException(404,'Violation not found')
    if v.status not in ('approved','rejected'):
        raise HTTPException(409,'Attendance can only be recorded after review')
    try:
        v.attendance_status=data.attendance_status
        audit(db,user,'violation.attendance_updated','violation',v.id,data.note)
        db.commit()
        return {'id':v.id,'attendance_status':v.attendance_status}
    except Exception:
        db.rollback()
        raise

@router.post('/violations/{violation_id}/payments')
def record_payment(violation_id:str,data:PaymentIn,db:Session=Depends(get_db),user:User=Depends(require_permission('payments.record'))):
    v=db.scalar(select(Violation).where(Violation.id==violation_id).with_for_update())
    if not v: raise HTTPException(404,'Violation not found')
    if v.status!='approved' or v.assessed_amount is None: raise HTTPException(409,'Violation must be approved and assessed first')
    # Payment references are globally unique. Check early for a useful 409,
    # while retaining the database UNIQUE constraint as the concurrency authority.
    # The violation row lock serializes balance calculations for this violation on PostgreSQL.
    if db.scalar(select(Payment.id).where(Payment.reference == data.reference)):
        raise HTTPException(409, 'Payment reference has already been used')
    try:
        paid = sum((Decimal(str(payment.amount)) for payment in v.payments), start=Decimal('0.00'))
        assessed = Decimal(str(v.assessed_amount))
        total = paid + data.amount
        if total > assessed:
            raise HTTPException(409, 'Payment exceeds outstanding balance')
        payment = Payment(violation_id=v.id, amount=data.amount, reference=data.reference, recorded_by=user.id)
        db.add(payment)
        db.flush()
        v.payment_status = 'paid' if total == assessed else 'partial'
        audit(db, user, 'payment.recorded', 'payment', payment.id, f'amount={data.amount};total={total}')
        notify(db, v.reported_by, 'payment.recorded', 'تم تسجيل دفعة', f'قيمة الدفعة: {data.amount}', 'violation', v.id)
        db.commit()
        return {'payment_id': payment.id, 'paid_total': str(total), 'balance': str(assessed-total), 'payment_status': v.payment_status}
    except IntegrityError:
        db.rollback()
        # A concurrent request may have claimed the globally unique reference
        # after the pre-check. Do not expose database details to the caller.
        raise HTTPException(409, 'Payment reference has already been used')
    except Exception:
        db.rollback()
        raise


@router.get('/payments/ledger')
def payments_ledger(
    date_from: date | None = None,
    date_to: date | None = None,
    reference: str | None = Query(default=None, min_length=1, max_length=120),
    recorded_by: str | None = Query(default=None, max_length=36),
    violation_id: str | None = Query(default=None, max_length=36),
    limit: int = Query(default=100, ge=1, le=500),
    offset: int = Query(default=0, ge=0),
    db: Session = Depends(get_db),
    user: User = Depends(require_permission('payments.read')),
):
    """Read-only, permission-protected payment ledger with payment-date filters."""
    if date_from and date_to and date_from > date_to:
        raise HTTPException(422, 'date_from must not be after date_to')
    stmt = select(Payment, Violation, Meter, Subscriber, User).join(
        Violation, Payment.violation_id == Violation.id
    ).join(Meter, Violation.meter_id == Meter.id).join(
        Subscriber, Meter.subscriber_id == Subscriber.id
    ).join(User, Payment.recorded_by == User.id)
    stmt = _report_date_filter(stmt, Payment.created_at, date_from, date_to)
    if reference:
        stmt = stmt.where(Payment.reference.ilike(f'%{reference}%'))
    if recorded_by:
        stmt = stmt.where(Payment.recorded_by == recorded_by)
    if violation_id:
        stmt = stmt.where(Payment.violation_id == violation_id)

    count_stmt = select(func.count()).select_from(stmt.subquery())
    total_count = db.scalar(count_stmt) or 0
    total_amount = db.scalar(select(func.coalesce(func.sum(Payment.amount), 0)).select_from(Payment).where(
        *([Payment.created_at >= datetime.combine(date_from, time.min)] if date_from else []),
        *([Payment.created_at < datetime.combine(date_to + timedelta(days=1), time.min)] if date_to else []),
        *([Payment.reference.ilike(f'%{reference}%')] if reference else []),
        *([Payment.recorded_by == recorded_by] if recorded_by else []),
        *([Payment.violation_id == violation_id] if violation_id else []),
    )) or Decimal('0.00')
    rows = db.execute(stmt.order_by(Payment.created_at.desc(), Payment.id.desc()).offset(offset).limit(limit)).all()
    return {
        'count': total_count,
        'total_amount': str(Decimal(str(total_amount))),
        'limit': limit,
        'offset': offset,
        'has_more': offset + len(rows) < total_count,
        'items': [{
            'payment_id': payment.id,
            'created_at': payment.created_at.isoformat(),
            'reference': payment.reference,
            'amount': str(payment.amount),
            'violation_id': violation.id,
            'subscriber_no': subscriber.subscriber_no,
            'subscriber_name': subscriber.full_name,
            'meter_no': meter.meter_no,
            'neighborhood': subscriber.neighborhood,
            'transformer': meter.transformer,
            'recorded_by': recorder.id,
            'recorder_name': recorder.full_name,
        } for payment, violation, meter, subscriber, recorder in rows],
    }


@router.get('/payments/collections/summary')
def payment_collections_summary(
    date_from: date | None = None,
    date_to: date | None = None,
    recorded_by: str | None = Query(default=None, max_length=36),
    db: Session = Depends(get_db),
    user: User = Depends(require_permission('payments.reconcile')),
):
    """Read-only daily collection totals by recorder; this is not a financial close."""
    if date_from and date_to and date_from > date_to:
        raise HTTPException(422, 'date_from must not be after date_to')

    filters = []
    if date_from:
        filters.append(Payment.created_at >= datetime.combine(date_from, time.min))
    if date_to:
        filters.append(Payment.created_at < datetime.combine(date_to + timedelta(days=1), time.min))
    if recorded_by:
        filters.append(Payment.recorded_by == recorded_by)

    day_expr = func.date(Payment.created_at).label('collection_date')
    rows = db.execute(
        select(
            day_expr,
            User.id,
            User.full_name,
            func.count(Payment.id),
            func.coalesce(func.sum(Payment.amount), 0),
        )
        .join(User, Payment.recorded_by == User.id)
        .where(*filters)
        .group_by(day_expr, User.id, User.full_name)
        .order_by(day_expr.desc(), User.full_name.asc())
    ).all()

    total_count = sum(int(row[3]) for row in rows)
    total_amount = sum((Decimal(str(row[4])) for row in rows), Decimal('0.00'))
    return {
        'date_from': date_from.isoformat() if date_from else None,
        'date_to': date_to.isoformat() if date_to else None,
        'recorded_by': recorded_by,
        'count': total_count,
        'total_amount': str(total_amount),
        'items': [{
            'date': str(row[0]),
            'recorder_id': row[1],
            'recorder_name': row[2],
            'payment_count': int(row[3]),
            'total_amount': str(Decimal(str(row[4]))),
        } for row in rows],
        'is_financially_closed': False,
        'note': 'ملخص تحصيلات للمتابعة فقط؛ لا يمثل إقفالاً أو تسوية مالية معتمدة.',
    }


# Dedicated access-control API. Role and permission mutations are intentionally
# isolated here; user/department screens must not mutate access policy.
@router.get('/admin/access/permissions')
def list_permissions(db:Session=Depends(get_db), user:User=Depends(require_permission('admin.access.manage'))):
    rows=db.scalars(select(Permission).order_by(Permission.code)).all()
    return [{'id':p.id,'code':p.code,'description':p.description} for p in rows]

@router.post('/admin/access/users',status_code=201)
def create_access_user(data:AdminUserCreateIn,db:Session=Depends(get_db),user:User=Depends(require_permission('admin.access.manage'))):
    if db.scalar(select(User).where(User.username==data.username)):
        raise HTTPException(409,'Username already exists')
    target=User(username=data.username,full_name=data.full_name.strip(),password_hash=hash_password(data.password),is_active=True)
    try:
        db.add(target); db.flush()
        audit(db,user,'access.user_created','user',target.id,data.username)
        db.commit()
        return {'id':target.id,'username':target.username,'full_name':target.full_name,'is_active':target.is_active,'roles':[]}
    except Exception:
        db.rollback()
        raise

@router.patch('/admin/access/users/{user_id}/active')
def set_access_user_active(user_id:str,data:AdminUserActiveIn,db:Session=Depends(get_db),user:User=Depends(require_permission('admin.access.manage'))):
    target=db.scalar(select(User).where(User.id==user_id).with_for_update())
    if not target: raise HTTPException(404,'User not found')
    if target.id==user.id and not data.is_active:
        raise HTTPException(409,'You cannot deactivate your own account')
    if target.is_active and not data.is_active and any(p.code=='admin.access.manage' for r in target.roles for p in r.permissions):
        admins=db.scalars(select(User).options(joinedload(User.roles).joinedload(Role.permissions))).all()
        remaining=sum(1 for candidate in admins if candidate.id!=target.id and candidate.is_active and any(p.code=='admin.access.manage' for role in candidate.roles for p in role.permissions))
        if remaining==0: raise HTTPException(409,'Cannot deactivate the last active access administrator')
    try:
        target.is_active=data.is_active
        audit(db,user,'access.user_activated' if data.is_active else 'access.user_deactivated','user',target.id)
        db.commit()
        return {'id':target.id,'is_active':target.is_active}
    except Exception:
        db.rollback()
        raise

@router.get('/admin/access/users')
def list_access_users(q:str=Query(default='',max_length=100),db:Session=Depends(get_db),user:User=Depends(require_permission('admin.access.manage'))):
    stmt=select(User).options(joinedload(User.roles)).order_by(User.full_name).limit(100)
    if q:
        stmt=stmt.where(or_(User.username.ilike(f'%{q}%'),User.full_name.ilike(f'%{q}%')))
    rows=db.scalars(stmt).unique().all()
    return [{'id':u.id,'username':u.username,'full_name':u.full_name,'is_active':u.is_active,'roles':[r.name for r in u.roles]} for u in rows]

@router.get('/admin/access/roles')
def list_roles(db:Session=Depends(get_db), user:User=Depends(require_permission('admin.access.manage'))):
    rows=db.scalars(select(Role).options(joinedload(Role.permissions)).order_by(Role.name)).unique().all()
    return [{'id':r.id,'name':r.name,'permissions':[p.code for p in r.permissions]} for r in rows]

@router.post('/admin/access/roles',status_code=201)
def create_role(data:RoleCreateIn,db:Session=Depends(get_db),user:User=Depends(require_permission('admin.access.manage'))):
    if db.scalar(select(Role).where(Role.name==data.name)):
        raise HTTPException(409,'Role name already exists')
    role=Role(name=data.name)
    db.add(role); db.flush()
    audit(db,user,'access.role_created','role',role.id,data.name)
    db.commit()
    return {'id':role.id,'name':role.name,'permissions':[]}

@router.put('/admin/access/roles/{role_id}/permissions')
def replace_role_permissions(role_id:str,data:RolePermissionsIn,db:Session=Depends(get_db),user:User=Depends(require_permission('admin.access.manage'))):
    role=db.scalar(select(Role).where(Role.id==role_id).with_for_update())
    if not role: raise HTTPException(404,'Role not found')
    codes=list(dict.fromkeys(data.permission_codes))
    permissions=db.scalars(select(Permission).where(Permission.code.in_(codes))).all() if codes else []
    found={p.code for p in permissions}
    missing=sorted(set(codes)-found)
    if missing: raise HTTPException(422,detail={'unknown_permissions':missing})
    # Prevent the acting administrator from removing their own last access-management grant.
    if user.id in {u.id for u in role.users} and 'admin.access.manage' not in found:
        admins=db.scalars(select(User).options(joinedload(User.roles).joinedload(Role.permissions))).all()
        other_admin=any(u.id!=user.id and u.is_active and any(p.code=='admin.access.manage' for r in u.roles for p in r.permissions) for u in admins)
        if not other_admin: raise HTTPException(409,'Cannot remove the last active access administrator')
    role.permissions=permissions
    audit(db,user,'access.role_permissions_replaced','role',role.id,','.join(sorted(found)))
    db.commit()
    return {'id':role.id,'name':role.name,'permissions':sorted(found)}

@router.put('/admin/access/users/{user_id}/roles')
def replace_user_roles(user_id:str,data:UserRolesIn,db:Session=Depends(get_db),user:User=Depends(require_permission('admin.access.manage'))):
    target=db.scalar(select(User).where(User.id==user_id).with_for_update())
    if not target: raise HTTPException(404,'User not found')
    ids=list(dict.fromkeys(data.role_ids))
    roles=db.scalars(select(Role).where(Role.id.in_(ids)).options(joinedload(Role.permissions))).unique().all() if ids else []
    missing=sorted(set(ids)-{r.id for r in roles})
    if missing: raise HTTPException(422,detail={'unknown_roles':missing})
    grants=lambda role_list:any(p.code=='admin.access.manage' for r in role_list for p in r.permissions)
    if target.id==user.id and grants(target.roles) and not grants(roles):
        other_admin=db.scalars(select(User).options(joinedload(User.roles).joinedload(Role.permissions))).all()
        if not any(u.id!=user.id and u.is_active and grants(u.roles) for u in other_admin):
            raise HTTPException(409,'Cannot remove your own last access-management role')
    target.roles=roles
    audit(db,user,'access.user_roles_replaced','user',target.id,','.join(sorted(r.name for r in roles)))
    db.commit()
    return {'user_id':target.id,'roles':sorted(r.name for r in roles)}

@router.get('/tasks')
def tasks(db:Session=Depends(get_db),user:User=Depends(require_permission('tasks.read'))):
    rows=db.scalars(select(FieldTask).where(FieldTask.assigned_user_id==user.id).order_by(FieldTask.created_at.desc())).all()
    return [{'id':t.id,'title':t.title,'description':t.description,'status':t.status,'latitude':t.latitude,'longitude':t.longitude} for t in rows]

@router.patch('/tasks/{task_id}/status')
def update_task(task_id:str,data:TaskStatusIn,db:Session=Depends(get_db),user:User=Depends(require_permission('tasks.update'))):
    # Lock the task row so concurrent mobile retries cannot race a terminal transition.
    t=db.scalar(select(FieldTask).where(FieldTask.id==task_id).with_for_update())
    # Do not reveal whether another employee's task exists.
    if not t or t.assigned_user_id!=user.id: raise HTTPException(404,'Task not found')
    if t.status == 'completed' and data.status != 'completed':
        raise HTTPException(409,'Completed tasks are terminal; an authorized supervisor correction is required')
    if t.status == data.status:
        return {'id':t.id,'status':t.status,'unchanged':True}
    try:
        previous_status=t.status
        t.status=data.status
        audit(db,user,'task.status_updated','task',t.id,f'{previous_status}->{data.status};note={data.note}')
        db.commit()
        return {'id':t.id,'status':t.status,'unchanged':False}
    except Exception:
        db.rollback()
        raise


@router.post('/admin/tasks/{task_id}/correction')
def correct_completed_task(task_id: str, data: TaskCorrectionIn, db: Session = Depends(get_db), user: User = Depends(require_permission('tasks.correct'))):
    """Supervisor-only, reasoned correction for a completed field task."""
    task = db.scalar(select(FieldTask).where(FieldTask.id == task_id).with_for_update())
    if not task:
        raise HTTPException(404, 'Task not found')
    if task.status != 'completed':
        raise HTTPException(409, 'Only completed tasks can use the correction workflow')
    if task.status == data.status:
        raise HTTPException(409, 'Correction must change the task status')
    try:
        previous_status = task.status
        task.status = data.status
        audit(db, user, 'task.status_corrected', 'task', task.id,
              f'{previous_status}->{data.status};reason={data.reason}')
        db.commit()
        return {'id': task.id, 'status': task.status, 'previous_status': previous_status, 'corrected': True}
    except Exception:
        db.rollback()
        raise

def _report_date_filter(stmt, column, date_from: date | None, date_to: date | None):
    if date_from:
        stmt = stmt.where(column >= datetime.combine(date_from, time.min))
    if date_to:
        stmt = stmt.where(column < datetime.combine(date_to + timedelta(days=1), time.min))
    return stmt


def _xlsx_response(title: str, headers: list[str], rows: list[list], filename: str):
    workbook = Workbook()
    sheet = workbook.active
    sheet.title = title[:31]
    sheet.sheet_view.rightToLeft = True
    sheet.append(headers)
    for cell in sheet[1]:
        cell.font = Font(bold=True, color='FFFFFF')
        cell.fill = PatternFill('solid', fgColor='176B55')
        cell.alignment = Alignment(horizontal='center', vertical='center')
    for row in rows:
        sheet.append([str(value) if value is not None else '' for value in row])
    sheet.freeze_panes = 'A2'
    sheet.auto_filter.ref = sheet.dimensions
    for column in sheet.columns:
        letter = column[0].column_letter
        width = min(max(max((len(str(cell.value or '')) for cell in column), default=10) + 2, 12), 42)
        sheet.column_dimensions[letter].width = width
    output = BytesIO()
    workbook.save(output)
    output.seek(0)
    return StreamingResponse(output, media_type='application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', headers={'Content-Disposition': f'attachment; filename="{filename}"'})


@router.get('/reports/violations')
def violations_report(
    date_from: date | None = None, date_to: date | None = None,
    status: str | None = Query(default=None, max_length=30),
    neighborhood: str | None = Query(default=None, max_length=120),
    transformer: str | None = Query(default=None, max_length=100),
    db: Session = Depends(get_db), user: User = Depends(require_permission('reports.read')),
):
    if date_from and date_to and date_from > date_to:
        raise HTTPException(422, 'date_from must not be after date_to')
    stmt = select(Violation, Meter, Subscriber).join(Meter, Violation.meter_id == Meter.id).join(Subscriber, Meter.subscriber_id == Subscriber.id)
    stmt = _report_date_filter(stmt, Violation.created_at, date_from, date_to)
    if status:
        stmt = stmt.where(Violation.status == status)
    if neighborhood:
        stmt = stmt.where(Subscriber.neighborhood == neighborhood)
    if transformer:
        stmt = stmt.where(Meter.transformer == transformer)
    rows = db.execute(stmt.order_by(Violation.created_at.desc()).limit(10000)).all()
    items = []
    for violation, meter, subscriber in rows:
        paid = sum((Decimal(str(payment.amount)) for payment in violation.payments), Decimal('0.00'))
        assessed = Decimal(str(violation.assessed_amount)) if violation.assessed_amount is not None else None
        items.append({'violation_id': violation.id, 'created_at': violation.created_at.isoformat(),
            'subscriber_no': subscriber.subscriber_no, 'subscriber_name': subscriber.full_name,
            'meter_no': meter.meter_no, 'neighborhood': subscriber.neighborhood,
            'transformer': meter.transformer, 'status': violation.status,
            'attendance_status': violation.attendance_status, 'assessed_amount': str(assessed) if assessed is not None else None,
            'paid_amount': str(paid), 'balance': str(max(assessed-paid, Decimal('0.00'))) if assessed is not None else None,
            'payment_status': violation.payment_status})
    return {'count': len(items), 'items': items, 'truncated': len(rows) == 10000}


@router.get('/reports/violations/export')
def export_violations_report(
    date_from: date | None = None, date_to: date | None = None,
    status: str | None = Query(default=None, max_length=30),
    neighborhood: str | None = Query(default=None, max_length=120),
    transformer: str | None = Query(default=None, max_length=100),
    db: Session = Depends(get_db), user: User = Depends(require_permission('reports.export')),
):
    if date_from and date_to and date_from > date_to:
        raise HTTPException(422, 'date_from must not be after date_to')
    stmt = select(Violation, Meter, Subscriber).join(Meter, Violation.meter_id == Meter.id).join(Subscriber, Meter.subscriber_id == Subscriber.id)
    stmt = _report_date_filter(stmt, Violation.created_at, date_from, date_to)
    if status: stmt = stmt.where(Violation.status == status)
    if neighborhood: stmt = stmt.where(Subscriber.neighborhood == neighborhood)
    if transformer: stmt = stmt.where(Meter.transformer == transformer)
    rows = db.execute(stmt.order_by(Violation.created_at.desc()).limit(10000)).all()
    output_rows = []
    for violation, meter, subscriber in rows:
        paid = sum((Decimal(str(payment.amount)) for payment in violation.payments), Decimal('0.00'))
        assessed = Decimal(str(violation.assessed_amount)) if violation.assessed_amount is not None else None
        output_rows.append([violation.id, violation.created_at.isoformat(), subscriber.subscriber_no, subscriber.full_name,
            meter.meter_no, subscriber.neighborhood, meter.transformer, violation.status, violation.attendance_status,
            assessed, paid, max(assessed-paid, Decimal('0.00')) if assessed is not None else None, violation.payment_status])
    headers = ['معرف المخالفة','تاريخ البلاغ','رقم المشترك','اسم المشترك','رقم العداد','المنطقة','المحول','حالة المخالفة','الحضور','التقييم اليدوي','المسدد','المتبقي','حالة السداد']
    return _xlsx_response('المخالفات', headers, output_rows, 'violations-report.xlsx')


@router.get('/reports/tasks')
def tasks_report(date_from: date | None = None, date_to: date | None = None,
    status: str | None = Query(default=None, max_length=30),
    db: Session = Depends(get_db), user: User = Depends(require_permission('reports.read'))):
    if date_from and date_to and date_from > date_to:
        raise HTTPException(422, 'date_from must not be after date_to')
    stmt = _report_date_filter(select(FieldTask), FieldTask.created_at, date_from, date_to)
    if status:
        stmt = stmt.where(FieldTask.status == status)
    rows = db.scalars(stmt.order_by(FieldTask.created_at.desc()).limit(10000)).all()
    return {'count': len(rows), 'items': [{'task_id': row.id, 'title': row.title,
        'description': row.description, 'assigned_user_id': row.assigned_user_id,
        'status': row.status, 'created_at': row.created_at.isoformat(),
        'latitude': row.latitude, 'longitude': row.longitude} for row in rows],
        'truncated': len(rows) == 10000}


@router.get('/reports/tasks/export')
def export_tasks_report(date_from: date | None = None, date_to: date | None = None,
    status: str | None = Query(default=None, max_length=30),
    db: Session = Depends(get_db), user: User = Depends(require_permission('reports.export'))):
    if date_from and date_to and date_from > date_to:
        raise HTTPException(422, 'date_from must not be after date_to')
    stmt = _report_date_filter(select(FieldTask), FieldTask.created_at, date_from, date_to)
    if status: stmt = stmt.where(FieldTask.status == status)
    rows = db.scalars(stmt.order_by(FieldTask.created_at.desc()).limit(10000)).all()
    data = [[row.id, row.title, row.description, row.assigned_user_id, row.status,
        row.created_at.isoformat(), row.latitude, row.longitude] for row in rows]
    return _xlsx_response('المهام', ['معرف المهمة','العنوان','الوصف','المستخدم المكلف','الحالة','تاريخ الإنشاء','خط العرض','خط الطول'], data, 'field-tasks-report.xlsx')


@router.get('/reports/operations/summary')
def operations_summary(date_from: date | None = None, date_to: date | None = None,
    db: Session = Depends(get_db), user: User = Depends(require_permission('reports.read'))):
    if date_from and date_to and date_from > date_to:
        raise HTTPException(422, 'date_from must not be after date_to')
    violation_stmt = _report_date_filter(select(Violation), Violation.created_at, date_from, date_to)
    task_stmt = _report_date_filter(select(FieldTask), FieldTask.created_at, date_from, date_to)
    violations = db.scalars(violation_stmt).all()
    tasks_rows = db.scalars(task_stmt).all()
    payments = db.scalars(select(Payment).join(Violation).where(*([Violation.created_at >= datetime.combine(date_from, time.min)] if date_from else []), *([Violation.created_at < datetime.combine(date_to + timedelta(days=1), time.min)] if date_to else []))).all()
    return {'violations': {'total': len(violations), 'by_status': {state: sum(1 for item in violations if item.status == state) for state in sorted({item.status for item in violations})}},
        'tasks': {'total': len(tasks_rows), 'by_status': {state: sum(1 for item in tasks_rows if item.status == state) for state in sorted({item.status for item in tasks_rows})}},
        'payments': {'count': len(payments), 'total_amount': str(sum((Decimal(str(item.amount)) for item in payments), Decimal('0.00')))}}


@router.get('/notifications')
def list_notifications(unread_only: bool = False, limit: int = Query(default=30, ge=1, le=100), offset: int = Query(default=0, ge=0), db: Session = Depends(get_db), user: User = Depends(current_user)):
    stmt = select(Notification).where(Notification.recipient_id == user.id)
    if unread_only:
        stmt = stmt.where(Notification.read_at.is_(None))
    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    unread = db.scalar(select(func.count()).select_from(Notification).where(Notification.recipient_id == user.id, Notification.read_at.is_(None))) or 0
    rows = db.scalars(stmt.order_by(Notification.created_at.desc(), Notification.id.desc()).offset(offset).limit(limit)).all()
    return {'total': total, 'unread_count': unread, 'items': [{'id': item.id, 'category': item.category, 'title': item.title, 'body': item.body, 'entity_type': item.entity_type, 'entity_id': item.entity_id, 'created_at': item.created_at.isoformat(), 'is_read': item.read_at is not None} for item in rows]}

@router.patch('/notifications/{notification_id}/read')
def mark_notification_read(notification_id: str, db: Session = Depends(get_db), user: User = Depends(current_user)):
    item = db.scalar(select(Notification).where(Notification.id == notification_id, Notification.recipient_id == user.id).with_for_update())
    if not item:
        raise HTTPException(404, 'Notification not found')
    if item.read_at is None:
        item.read_at = datetime.now().astimezone()
        db.commit()
    return {'id': item.id, 'is_read': True, 'read_at': item.read_at.isoformat()}

@router.post('/notifications/read-all')
def mark_all_notifications_read(db: Session = Depends(get_db), user: User = Depends(current_user)):
    rows = db.scalars(select(Notification).where(Notification.recipient_id == user.id, Notification.read_at.is_(None))).all()
    read_time = datetime.now().astimezone()
    for item in rows:
        item.read_at = read_time
    db.commit()
    return {'updated': len(rows)}


@router.post('/sync/operations/resolve')
def resolve_sync_operation(payload:dict, idempotency_key:str=Header(min_length=8,max_length=100), db:Session=Depends(get_db), user:User=Depends(current_user)):
    """Safely reconcile an uncertain offline operation without executing it."""
    canonical = json.dumps(payload, sort_keys=True, separators=(',', ':'), ensure_ascii=False)
    request_hash = hashlib.sha256(canonical.encode('utf-8')).hexdigest()
    prior = db.scalar(select(SyncReceipt).where(
        SyncReceipt.user_id == user.id,
        SyncReceipt.idempotency_key == idempotency_key,
    ))
    if prior is None:
        return {'status': 'not_found', 'executed': False}
    if prior.request_hash != request_hash:
        return {'status': 'key_mismatch', 'executed': True}
    return {'status': 'confirmed', 'executed': True, 'result': json.loads(prior.result_json)}


@router.post('/sync/operations')
def sync_operation(payload:dict, idempotency_key:str=Header(min_length=8,max_length=100),db:Session=Depends(get_db),user:User=Depends(current_user)):
    # Bind an idempotency key to the exact canonical request. Reusing a key for
    # another command must never silently replay a previous operation result.
    canonical = json.dumps(payload, sort_keys=True, separators=(',', ':'), ensure_ascii=False)
    request_hash = hashlib.sha256(canonical.encode('utf-8')).hexdigest()
    prior=db.scalar(select(SyncReceipt).where(SyncReceipt.user_id==user.id,SyncReceipt.idempotency_key==idempotency_key))
    if prior:
        if prior.request_hash != request_hash:
            raise HTTPException(409, 'Idempotency key was already used for a different request')
        return json.loads(prior.result_json)
    # Only explicitly supported commands are accepted; never allow arbitrary model mutation.
    kind=payload.get('type')
    if kind!='violation.create': raise HTTPException(422,'Unsupported offline operation')
    try:
        data=ViolationCreate.model_validate(payload.get('data',{}))
        if not any(p.code=='violations.create' for r in user.roles for p in r.permissions): raise HTTPException(403,'Insufficient permission')
        if not db.get(Meter,data.meter_id): raise HTTPException(404,'Meter not found')
        v=Violation(meter_id=data.meter_id,reported_by=user.id,description=data.description)
        db.add(v); db.flush()
        result={'id':v.id,'status':v.status,'sync_status':'synced'}
        db.add(SyncReceipt(user_id=user.id,idempotency_key=idempotency_key,request_hash=request_hash,result_json=json.dumps(result)))
        audit(db,user,'offline.violation_synced','violation',v.id)
        db.commit()
        return result
    except Exception:
        db.rollback()
        # A concurrent retry may have won the unique (user, key) insert race.
        # Return its result only if it represents the same canonical request.
        prior=db.scalar(select(SyncReceipt).where(SyncReceipt.user_id==user.id,SyncReceipt.idempotency_key==idempotency_key))
        if prior:
            if prior.request_hash != request_hash:
                raise HTTPException(409, 'Idempotency key was already used for a different request')
            return json.loads(prior.result_json)
        raise
