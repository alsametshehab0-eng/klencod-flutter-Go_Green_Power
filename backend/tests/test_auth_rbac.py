from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool
from app.main import app
from app.core.database import Base, get_db
from app.core.security import hash_password
from app.models.entities import User, Role, Permission

engine=create_engine('sqlite://',connect_args={'check_same_thread':False},poolclass=StaticPool)
TestingSession=sessionmaker(bind=engine,autoflush=False,autocommit=False)
Base.metadata.create_all(engine)

def override_db():
    db=TestingSession()
    try: yield db
    finally: db.close()
app.dependency_overrides[get_db]=override_db
with TestingSession() as db:
    if not db.query(User).filter_by(username='qa_user').first():
        read=Permission(code='subscribers.read',description='read')
        role=Role(name='qa_reader',permissions=[read])
        db.add(User(username='qa_user',full_name='QA User',password_hash=hash_password('test-password-12345'),roles=[role]))
        db.commit()

def test_login_and_me():
    with TestClient(app) as client:
        login=client.post('/api/v1/auth/login',json={'username':'qa_user','password':'test-password-12345'})
        assert login.status_code==200
        token=login.json()['access_token']
        me=client.get('/api/v1/auth/me',headers={'Authorization':f'Bearer {token}'})
        assert me.status_code==200
        assert 'subscribers.read' in me.json()['permissions']

def test_missing_permission_is_forbidden():
    with TestClient(app) as client:
        login=client.post('/api/v1/auth/login',json={'username':'qa_user','password':'test-password-12345'})
        token=login.json()['access_token']
        response=client.get('/api/v1/tasks',headers={'Authorization':f'Bearer {token}'})
        assert response.status_code==403


def test_payment_is_recorded_atomically_and_updates_balance():
    from decimal import Decimal
    from app.models.entities import Subscriber, Meter, Violation, Payment, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        permission = db.query(Permission).filter_by(code='payments.record').first()
        if permission is None:
            permission = Permission(code='payments.record', description='record payments')
            db.add(permission)
            db.flush()
        role = db.query(Role).filter_by(name='qa_reader').one()
        if permission not in role.permissions:
            role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='PAY-QA-1', full_name='Payment QA')
        db.add(subscriber)
        db.flush()
        meter = Meter(meter_no='PAY-M-1', subscriber_id=subscriber.id)
        db.add(meter)
        db.flush()
        violation = Violation(meter_id=meter.id, reported_by=user.id, description='QA violation', status='approved', assessed_amount=Decimal('10.00'))
        db.add(violation)
        db.commit()
        violation_id = violation.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        response = client.post(f'/api/v1/violations/{violation_id}/payments', headers={'Authorization':f'Bearer {token}'}, json={'amount':'4.25','reference':'QA-PAY-0001'})
        assert response.status_code == 200, response.text
        assert response.json()['paid_total'] == '4.25'
        assert response.json()['balance'] == '5.75'
        assert response.json()['payment_status'] == 'partial'
    with TestingSession() as db:
        violation = db.get(Violation, violation_id)
        assert violation.payment_status == 'partial'
        assert sum((Decimal(str(p.amount)) for p in violation.payments), Decimal('0.00')) == Decimal('4.25')
        assert db.query(AuditLog).filter_by(entity_type='payment', entity_id=violation.payments[0].id).count() == 1


def test_assessment_requires_permission_and_records_manual_basis():
    from decimal import Decimal
    from app.models.entities import Subscriber, Meter, Violation, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='violations.assess').first()
        if permission is None:
            permission = Permission(code='violations.assess', description='assess')
            db.add(permission)
            db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='ASSESS-QA-1', full_name='Assessment QA')
        db.add(subscriber); db.flush()
        meter = Meter(meter_no='ASSESS-M-1', subscriber_id=subscriber.id)
        db.add(meter); db.flush()
        violation = Violation(meter_id=meter.id, reported_by=user.id, description='Assessment QA', status='approved')
        db.add(violation); db.commit(); violation_id = violation.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        response = client.post(f'/api/v1/violations/{violation_id}/assessment', headers={'Authorization':f'Bearer {token}'}, json={'assessed_amount':'125.50','basis_note':'Approved amount per authorized assessment record'})
        assert response.status_code == 200, response.text
        assert response.json()['assessed_amount'] == '125.50'
        duplicate = client.post(f'/api/v1/violations/{violation_id}/assessment', headers={'Authorization':f'Bearer {token}'}, json={'assessed_amount':'130.00','basis_note':'Attempt to overwrite existing assessment'})
        assert duplicate.status_code == 409
    with TestingSession() as db:
        violation = db.get(Violation, violation_id)
        assert Decimal(str(violation.assessed_amount)) == Decimal('125.50')
        assert db.query(AuditLog).filter_by(entity_type='violation', entity_id=violation_id, action='violation.assessed').count() == 1


def test_attendance_update_requires_reviewed_violation():
    from app.models.entities import Subscriber, Meter, Violation
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='violations.attendance.update').first()
        if permission is None:
            permission = Permission(code='violations.attendance.update', description='attendance')
            db.add(permission); db.flush()
        if permission not in role.permissions: role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='ATT-QA-1', full_name='Attendance QA')
        db.add(subscriber); db.flush()
        meter = Meter(meter_no='ATT-M-1', subscriber_id=subscriber.id)
        db.add(meter); db.flush()
        violation = Violation(meter_id=meter.id, reported_by=user.id, description='Attendance QA', status='submitted')
        db.add(violation); db.commit(); violation_id=violation.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers={'Authorization':f'Bearer {token}'}
        response=client.patch(f'/api/v1/violations/{violation_id}/attendance',headers=headers,json={'attendance_status':'present','note':'QA attendance'})
        assert response.status_code == 409


def test_dedicated_access_control_api_requires_permission_and_manages_roles():
    from app.models.entities import Permission, Role, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='admin.access.manage').first()
        if permission is None:
            permission = Permission(code='admin.access.manage', description='manage access')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        for code in ('violations.review','violations.attendance.update'):
            if not db.query(Permission).filter_by(code=code).first():
                db.add(Permission(code=code, description=code))
        db.commit()
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers={'Authorization':f'Bearer {token}'}
        created=client.post('/api/v1/admin/access/roles',headers=headers,json={'name':'field_inspector'})
        assert created.status_code==201, created.text
        role_id=created.json()['id']
        replaced=client.put(f'/api/v1/admin/access/roles/{role_id}/permissions',headers=headers,json={'permission_codes':['violations.review','violations.attendance.update']})
        assert replaced.status_code==200, replaced.text
        assert replaced.json()['permissions']==['violations.attendance.update','violations.review']
        unknown=client.put(f'/api/v1/admin/access/roles/{role_id}/permissions',headers=headers,json={'permission_codes':['does.not.exist']})
        assert unknown.status_code==422
        listed=client.get('/api/v1/admin/access/roles',headers=headers)
        assert any(item['id']==role_id for item in listed.json())
    with TestingSession() as db:
        assert db.query(AuditLog).filter_by(action='access.role_created').count()==1
        assert db.query(AuditLog).filter_by(action='access.role_permissions_replaced').count()==1


def test_access_admin_can_create_and_deactivate_users():
    from app.models.entities import Permission, Role, User, AuditLog
    with TestingSession() as db:
        actor = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='admin.access.manage').first()
        if permission is None:
            permission = Permission(code='admin.access.manage', description='manage access')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        db.commit()
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        created = client.post('/api/v1/admin/access/users', headers=headers, json={
            'username':'qa_new_user', 'full_name':'QA New User', 'password':'Very-Strong-Test-Password-2026'
        })
        assert created.status_code == 201, created.text
        user_id = created.json()['id']
        disabled = client.patch(f'/api/v1/admin/access/users/{user_id}/active', headers=headers, json={'is_active':False})
        assert disabled.status_code == 200, disabled.text
        assert disabled.json()['is_active'] is False
        duplicate = client.post('/api/v1/admin/access/users', headers=headers, json={
            'username':'qa_new_user', 'full_name':'Duplicate User', 'password':'Very-Strong-Test-Password-2026'
        })
        assert duplicate.status_code == 409
    with TestingSession() as db:
        assert db.query(User).filter_by(username='qa_new_user').one().is_active is False
        assert db.query(AuditLog).filter_by(action='access.user_created').count() == 1
        assert db.query(AuditLog).filter_by(action='access.user_deactivated').count() == 1


def test_assessment_correction_is_audited_and_cannot_reduce_below_paid_amount():
    from decimal import Decimal
    from app.models.entities import Subscriber, Meter, Violation, Payment, AssessmentCorrection, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='violations.assessment.correct').first()
        if permission is None:
            permission = Permission(code='violations.assessment.correct', description='correct assessments')
            db.add(permission); db.flush()
        if permission not in role.permissions: role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='CORR-QA-1', full_name='Correction QA')
        db.add(subscriber); db.flush()
        meter = Meter(meter_no='CORR-M-1', subscriber_id=subscriber.id)
        db.add(meter); db.flush()
        violation = Violation(meter_id=meter.id, reported_by=user.id, description='Correction QA', status='approved', assessed_amount=Decimal('100.00'))
        db.add(violation); db.flush()
        db.add(Payment(violation_id=violation.id, amount=Decimal('30.00'), reference='CORR-PAY-001', recorded_by=user.id))
        db.commit(); violation_id = violation.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        denied = client.post(f'/api/v1/violations/{violation_id}/assessment/corrections', headers=headers, json={'corrected_amount':'25.00','reason':'Incorrect manual entry in original record'})
        assert denied.status_code == 409
        corrected = client.post(f'/api/v1/violations/{violation_id}/assessment/corrections', headers=headers, json={'corrected_amount':'120.00','reason':'Corrected using approved supporting field document'})
        assert corrected.status_code == 201, corrected.text
        assert corrected.json()['balance'] == '90.00'
        assert corrected.json()['payment_status'] == 'partial'
    with TestingSession() as db:
        saved = db.get(Violation, violation_id)
        assert Decimal(str(saved.assessed_amount)) == Decimal('120.00')
        history = db.query(AssessmentCorrection).filter_by(violation_id=violation_id).one()
        assert Decimal(str(history.previous_amount)) == Decimal('100.00')
        assert Decimal(str(history.corrected_amount)) == Decimal('120.00')
        assert db.query(AuditLog).filter_by(action='violation.assessment_corrected', entity_id=violation_id).count() == 1


def test_offline_sync_retries_are_idempotent_and_key_is_payload_bound():
    from app.models.entities import Subscriber, Meter, Violation, SyncReceipt, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='violations.create').first()
        if permission is None:
            permission = Permission(code='violations.create', description='create violations')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='SYNC-QA-1', full_name='Sync QA')
        db.add(subscriber); db.flush()
        meter = Meter(meter_no='SYNC-M-1', subscriber_id=subscriber.id)
        db.add(meter); db.commit(); meter_id = meter.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization': f'Bearer {token}', 'Idempotency-Key': 'sync-test-key-0001'}
        payload = {'type':'violation.create','data':{'meter_id':meter_id,'description':'Offline field violation report'}}
        first = client.post('/api/v1/sync/operations', headers=headers, json=payload)
        retry = client.post('/api/v1/sync/operations', headers=headers, json=payload)
        assert first.status_code == 200, first.text
        assert retry.status_code == 200, retry.text
        assert retry.json() == first.json()
        resolved = client.post('/api/v1/sync/operations/resolve', headers=headers, json=payload)
        assert resolved.status_code == 200
        assert resolved.json() == {'status': 'confirmed', 'executed': True, 'result': first.json()}
        absent = client.post('/api/v1/sync/operations/resolve', headers={**headers, 'Idempotency-Key': 'sync-absent-key-0001'}, json=payload)
        assert absent.status_code == 200 and absent.json()['status'] == 'not_found'
        changed = {'type':'violation.create','data':{'meter_id':meter_id,'description':'Different payload using same key'}}
        conflict = client.post('/api/v1/sync/operations', headers=headers, json=changed)
        assert conflict.status_code == 409
        mismatch = client.post('/api/v1/sync/operations/resolve', headers=headers, json=changed)
        assert mismatch.status_code == 200 and mismatch.json()['status'] == 'key_mismatch'
    with TestingSession() as db:
        assert db.query(Violation).filter_by(meter_id=meter_id).count() == 1
        assert db.query(SyncReceipt).filter_by(idempotency_key='sync-test-key-0001').count() == 1
        assert db.query(AuditLog).filter_by(action='offline.violation_synced').count() == 1


def test_offline_sync_rejects_unsupported_commands_without_receipt():
    from app.models.entities import SyncReceipt
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        response = client.post('/api/v1/sync/operations', headers={'Authorization':f'Bearer {token}','Idempotency-Key':'sync-invalid-key-0001'}, json={'type':'arbitrary.delete','data':{}})
        assert response.status_code == 422
    with TestingSession() as db:
        assert db.query(SyncReceipt).filter_by(idempotency_key='sync-invalid-key-0001').count() == 0


def test_map_markers_returns_only_valid_coordinates_and_supports_filters():
    from app.models.entities import Subscriber, Meter
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='subscribers.read').first()
        if permission not in role.permissions:
            role.permissions.append(permission)
        s1 = Subscriber(subscriber_no='MAP-S-1', full_name='Map Subscriber One', neighborhood='حي الاختبار')
        s2 = Subscriber(subscriber_no='MAP-S-2', full_name='Map Subscriber Two', neighborhood='حي الاختبار')
        db.add_all([s1, s2]); db.flush()
        db.add_all([
            Meter(meter_no='MAP-M-1', subscriber_id=s1.id, transformer='T-01', latitude=13.5, longitude=43.2),
            Meter(meter_no='MAP-M-2', subscriber_id=s2.id, transformer='T-02', latitude=0, longitude=0),
            Meter(meter_no='MAP-M-3', subscriber_id=s2.id, transformer='T-01', latitude=95, longitude=43.2),
        ])
        db.commit()
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        response = client.get('/api/v1/map/meters', headers=headers, params={
            'min_lat':13, 'max_lat':14, 'min_lon':43, 'max_lon':44,
            'transformer':'T-01', 'neighborhood':'حي الاختبار',
        })
        assert response.status_code == 200, response.text
        payload = response.json()
        assert len(payload['items']) == 1
        assert payload['items'][0]['meter_no'] == 'MAP-M-1'
        assert payload['items'][0]['latitude'] == 13.5
        assert payload['has_more'] is False
        invalid_box = client.get('/api/v1/map/meters', headers=headers, params={'min_lat':20,'max_lat':10})
        assert invalid_box.status_code == 422


def test_map_markers_requires_subscriber_read_permission():
    with TestingSession() as db:
        role = db.query(Role).filter_by(name='qa_reader').one()
        role.permissions = [p for p in role.permissions if p.code != 'subscribers.read']
        db.commit()
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        response = client.get('/api/v1/map/meters', headers={'Authorization': f'Bearer {token}'})
        assert response.status_code == 403


def test_subscriber_catalog_is_paginated_and_permission_protected():
    from app.models.entities import Subscriber, Meter
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='subscribers.read').first()
        if permission is None:
            permission = Permission(code='subscribers.read', description='read subscribers')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='CATALOG-QA-1', full_name='Catalog QA', phone='12345', neighborhood='Al Mokha')
        db.add(subscriber); db.flush()
        db.add(Meter(meter_no='CATALOG-M-1', subscriber_id=subscriber.id, latitude=13.32, longitude=43.24))
        db.commit()
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        response = client.get('/api/v1/subscribers/catalog?limit=1&offset=0', headers={'Authorization':f'Bearer {token}'})
        assert response.status_code == 200, response.text
        payload = response.json()
        assert payload['limit'] == 1
        assert len(payload['items']) <= 1
        assert 'total' in payload and 'has_more' in payload
        assert client.get('/api/v1/subscribers/catalog').status_code == 401


def test_reports_require_explicit_permission_and_filter_violations():
    from decimal import Decimal
    from app.models.entities import Subscriber, Meter, Violation, Payment, Permission, Role
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='reports.read').first()
        if permission is None:
            permission = Permission(code='reports.read', description='read reports')
            db.add(permission); db.flush()
        if permission not in role.permissions: role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='RPT-QA-1', full_name='Report QA', neighborhood='North')
        db.add(subscriber); db.flush()
        meter = Meter(meter_no='RPT-M-1', subscriber_id=subscriber.id, transformer='TR-1')
        db.add(meter); db.flush()
        violation = Violation(meter_id=meter.id, reported_by=user.id, description='Report QA violation', status='approved', assessed_amount=Decimal('50.00'))
        db.add(violation); db.flush()
        db.add(Payment(violation_id=violation.id, amount=Decimal('10.00'), reference='RPT-PAY-1', recorded_by=user.id))
        db.commit()
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        response = client.get('/api/v1/reports/violations?neighborhood=North&transformer=TR-1', headers=headers)
        assert response.status_code == 200, response.text
        payload = response.json()
        assert payload['count'] >= 1
        item = next(x for x in payload['items'] if x['meter_no'] == 'RPT-M-1')
        assert item['paid_amount'] == '10.00'
        assert item['balance'] == '40.00'


def test_violation_excel_export_requires_export_permission_and_returns_xlsx():
    from app.models.entities import Permission, Role
    with TestingSession() as db:
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='reports.export').first()
        if permission is None:
            permission = Permission(code='reports.export', description='export reports')
            db.add(permission); db.flush()
        if permission not in role.permissions: role.permissions.append(permission)
        db.commit()
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        response = client.get('/api/v1/reports/violations/export', headers={'Authorization': f'Bearer {token}'})
        assert response.status_code == 200, response.text
        assert response.headers['content-type'].startswith('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')
        assert response.content[:2] == b'PK'


def test_notifications_are_personal_and_can_be_marked_read():
    from app.models.entities import Notification, User
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        other = User(username='qa_other_notify', full_name='Other User', password_hash=hash_password('test-password-12345'))
        db.add(other); db.flush()
        own = Notification(recipient_id=user.id, category='task', title='مهمة جديدة', body='تم إسناد مهمة إليك')
        private = Notification(recipient_id=other.id, category='task', title='خاصة', body='لا تظهر للمستخدم الحالي')
        db.add_all([own, private]); db.commit(); own_id = own.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        listed = client.get('/api/v1/notifications', headers=headers)
        assert listed.status_code == 200
        assert listed.json()['unread_count'] >= 1
        assert any(item['id'] == own_id for item in listed.json()['items'])
        assert all(item['title'] != 'خاصة' for item in listed.json()['items'])
        marked = client.patch(f'/api/v1/notifications/{own_id}/read', headers=headers)
        assert marked.status_code == 200 and marked.json()['is_read'] is True
        again = client.patch(f'/api/v1/notifications/{own_id}/read', headers=headers)
        assert again.status_code == 200

def test_violation_review_creates_notification_for_reporter():
    from app.models.entities import Subscriber, Meter, Violation, Notification, Permission, Role, AuditLog
    with TestingSession() as db:
        reporter = db.query(User).filter_by(username='qa_user').one()
        reporter_id = reporter.id
        reviewer_role = Role(name='qa_reviewer_notify')
        permission = db.query(Permission).filter_by(code='violations.review').first()
        if permission is None:
            permission = Permission(code='violations.review', description='review violations')
            db.add(permission)
            db.flush()
        reviewer_role.permissions.append(permission)
        reviewer = User(username='qa_reviewer_notify', full_name='Reviewer', password_hash=hash_password('test-password-12345'), roles=[reviewer_role])
        subscriber = Subscriber(subscriber_no='NOTIFY-QA-1', full_name='Notification QA')
        db.add_all([reviewer, subscriber]); db.flush()
        meter = Meter(meter_no='NOTIFY-M-1', subscriber_id=subscriber.id)
        db.add(meter); db.flush()
        violation = Violation(meter_id=meter.id, reported_by=reporter.id, description='Review notification QA')
        db.add(violation); db.commit(); violation_id=violation.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_reviewer_notify','password':'test-password-12345'}).json()['access_token']
        response = client.post(f'/api/v1/violations/{violation_id}/review', headers={'Authorization':f'Bearer {token}'}, json={'decision':'approved','note':'Reviewed'})
        assert response.status_code == 200, response.text
    with TestingSession() as db:
        rows = db.query(Notification).filter_by(recipient_id=reporter_id, entity_id=violation_id).all()
        assert len(rows) == 1
        assert rows[0].category == 'violation.review'
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_reviewer_notify','password':'test-password-12345'}).json()['access_token']
        duplicate = client.post(f'/api/v1/violations/{violation_id}/review', headers={'Authorization':f'Bearer {token}'}, json={'decision':'rejected','note':'Second reviewer attempt'})
        assert duplicate.status_code == 409
    with TestingSession() as db:
        saved = db.get(Violation, violation_id)
        assert saved.status == 'approved'
        assert db.query(AuditLog).filter_by(entity_type='violation', entity_id=violation_id).count() == 1
        assert db.query(Notification).filter_by(recipient_id=reporter_id, entity_id=violation_id).count() == 1


def test_offline_sync_is_idempotent_and_reconciles_without_reexecution():
    """A repeated offline command must replay one receipt, never create a second violation."""
    from app.models.entities import Subscriber, Meter, Violation, Permission, Role, SyncReceipt
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='violations.create').first()
        if permission is None:
            permission = Permission(code='violations.create', description='create violations')
            db.add(permission)
            db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='SYNC-IDEMP-QA-1', full_name='Sync Idempotency QA')
        db.add(subscriber)
        db.flush()
        meter = Meter(meter_no='SYNC-IDEMP-M-1', subscriber_id=subscriber.id)
        db.add(meter)
        db.commit()
        meter_id = meter.id

    payload = {'type': 'violation.create', 'data': {'meter_id': meter_id, 'description': 'Offline idempotency QA'}}
    headers = {'Idempotency-Key': 'sync-idempotency-qa-0001'}
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        auth_headers = {'Authorization': f'Bearer {token}', **headers}

        first = client.post('/api/v1/sync/operations', headers=auth_headers, json=payload)
        assert first.status_code == 200, first.text
        replay = client.post('/api/v1/sync/operations', headers=auth_headers, json=payload)
        assert replay.status_code == 200, replay.text
        assert replay.json() == first.json()

        confirmed = client.post('/api/v1/sync/operations/resolve', headers=auth_headers, json=payload)
        assert confirmed.status_code == 200, confirmed.text
        assert confirmed.json()['status'] == 'confirmed'
        assert confirmed.json()['result'] == first.json()

        changed_payload = {'type': 'violation.create', 'data': {'meter_id': meter_id, 'description': 'Different payload'}}
        mismatch = client.post('/api/v1/sync/operations', headers=auth_headers, json=changed_payload)
        assert mismatch.status_code == 409
        mismatch_resolution = client.post('/api/v1/sync/operations/resolve', headers=auth_headers, json=changed_payload)
        assert mismatch_resolution.status_code == 200
        assert mismatch_resolution.json()['status'] == 'key_mismatch'

        absent = client.post('/api/v1/sync/operations/resolve', headers={
            'Authorization': f'Bearer {token}', 'Idempotency-Key': 'sync-idempotency-qa-absent'
        }, json=payload)
        assert absent.status_code == 200
        assert absent.json()['status'] == 'not_found'

    with TestingSession() as db:
        assert db.query(Violation).filter_by(description='Offline idempotency QA').count() == 1
        assert db.query(SyncReceipt).filter_by(idempotency_key=headers['Idempotency-Key']).count() == 1


def test_completed_field_task_cannot_be_reopened_by_assignee():
    from app.models.entities import FieldTask, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='tasks.update').first()
        if permission is None:
            permission = Permission(code='tasks.update', description='update tasks')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        task = FieldTask(title='Terminal task QA', assigned_user_id=user.id, status='completed')
        db.add(task); db.commit(); task_id = task.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        response = client.patch(f'/api/v1/tasks/{task_id}/status', headers={'Authorization':f'Bearer {token}'}, json={'status':'in_progress','note':'attempt reopen'})
        assert response.status_code == 409, response.text
    with TestingSession() as db:
        assert db.get(FieldTask, task_id).status == 'completed'
        assert db.query(AuditLog).filter_by(action='task.status_updated', entity_id=task_id).count() == 0


def test_task_update_is_idempotent_for_same_status_and_audits_real_transition_once():
    from app.models.entities import FieldTask, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='tasks.update').first()
        if permission is None:
            permission = Permission(code='tasks.update', description='update tasks')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        task = FieldTask(title='Transition task QA', assigned_user_id=user.id, status='assigned')
        db.add(task); db.commit(); task_id = task.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization':f'Bearer {token}'}
        first = client.patch(f'/api/v1/tasks/{task_id}/status', headers=headers, json={'status':'in_progress','note':'started'})
        replay = client.patch(f'/api/v1/tasks/{task_id}/status', headers=headers, json={'status':'in_progress','note':'retry'})
        assert first.status_code == 200, first.text
        assert replay.status_code == 200, replay.text
        assert replay.json()['unchanged'] is True
    with TestingSession() as db:
        assert db.get(FieldTask, task_id).status == 'in_progress'
        assert db.query(AuditLog).filter_by(action='task.status_updated', entity_id=task_id).count() == 1


def test_supervisor_task_correction_requires_permission_and_reason():
    from app.models.entities import FieldTask, Permission, Role, AuditLog
    with TestingSession() as db:
        actor = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        correction_permission = db.query(Permission).filter_by(code='tasks.correct').first()
        if correction_permission is None:
            correction_permission = Permission(code='tasks.correct', description='correct completed tasks')
            db.add(correction_permission)
            db.flush()
        if correction_permission not in role.permissions:
            role.permissions.append(correction_permission)
        task = FieldTask(title='Completed QA task', description='Supervisor correction test',
                         assigned_user_id=actor.id, status='completed')
        db.add(task)
        db.commit()
        task_id = task.id

    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={
            'username': 'qa_user', 'password': 'test-password-12345'
        }).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        invalid_reason = client.post(f'/api/v1/admin/tasks/{task_id}/correction', headers=headers,
                                     json={'status': 'in_progress', 'reason': 'short'})
        assert invalid_reason.status_code == 422
        corrected = client.post(f'/api/v1/admin/tasks/{task_id}/correction', headers=headers,
                                json={'status': 'in_progress', 'reason': 'Supervisor verified that field work was not actually completed'})
        assert corrected.status_code == 200, corrected.text
        assert corrected.json()['previous_status'] == 'completed'
        assert corrected.json()['status'] == 'in_progress'
        duplicate = client.post(f'/api/v1/admin/tasks/{task_id}/correction', headers=headers,
                                json={'status': 'assigned', 'reason': 'Second correction attempt after state already changed'})
        assert duplicate.status_code == 409

    with TestingSession() as db:
        task = db.get(FieldTask, task_id)
        assert task.status == 'in_progress'
        audit = db.query(AuditLog).filter_by(action='task.status_corrected', entity_id=task_id).one()
        assert 'completed->in_progress' in audit.details
        assert 'Supervisor verified' in audit.details


def test_task_correction_endpoint_is_forbidden_without_dedicated_permission():
    from app.models.entities import FieldTask
    with TestingSession() as db:
        actor = db.query(User).filter_by(username='qa_user').one()
        task = FieldTask(title='No permission task', assigned_user_id=actor.id, status='completed')
        db.add(task)
        db.commit()
        task_id = task.id
        role = db.query(Role).filter_by(name='qa_reader').one()
        role.permissions = [p for p in role.permissions if p.code != 'tasks.correct']
        db.commit()
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={
            'username': 'qa_user', 'password': 'test-password-12345'
        }).json()['access_token']
        response = client.post(f'/api/v1/admin/tasks/{task_id}/correction',
                               headers={'Authorization': f'Bearer {token}'},
                               json={'status': 'assigned', 'reason': 'Unauthorized correction attempt test'})
        assert response.status_code == 403


def test_payment_reference_cannot_be_reused():
    from decimal import Decimal
    from app.models.entities import Subscriber, Meter, Violation, Payment, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='payments.record').first()
        if permission is None:
            permission = Permission(code='payments.record', description='record payments')
            db.add(permission); db.flush()
        if permission not in role.permissions: role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='PAY-REF-QA-1', full_name='Payment Reference QA')
        db.add(subscriber); db.flush()
        meter = Meter(meter_no='PAY-REF-M-1', subscriber_id=subscriber.id)
        db.add(meter); db.flush()
        violation = Violation(meter_id=meter.id, reported_by=user.id, description='Payment reference QA', status='approved', assessed_amount=Decimal('50.00'))
        db.add(violation); db.commit(); violation_id = violation.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        first = client.post(f'/api/v1/violations/{violation_id}/payments', headers=headers, json={'amount':'10.00','reference':'GLOBAL-REF-QA-01'})
        assert first.status_code == 200, first.text
        duplicate = client.post(f'/api/v1/violations/{violation_id}/payments', headers=headers, json={'amount':'5.00','reference':'GLOBAL-REF-QA-01'})
        assert duplicate.status_code == 409, duplicate.text
    with TestingSession() as db:
        violation = db.get(Violation, violation_id)
        assert len(violation.payments) == 1
        assert Decimal(str(violation.payments[0].amount)) == Decimal('10.00')
        assert db.query(AuditLog).filter_by(action='payment.recorded', entity_type='payment').count() >= 1


def test_payment_ledger_is_permission_protected_filtered_and_read_only():
    from decimal import Decimal
    from app.models.entities import Subscriber, Meter, Violation, Payment, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        # Verify the ledger is denied before granting its dedicated permission.
        with TestClient(app) as client:
            token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
            denied = client.get('/api/v1/payments/ledger', headers={'Authorization': f'Bearer {token}'})
            assert denied.status_code == 403
        permission = db.query(Permission).filter_by(code='payments.read').first()
        if permission is None:
            permission = Permission(code='payments.read', description='read payment ledger')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='LEDGER-QA-1', full_name='Ledger QA', neighborhood='Al Mokha')
        db.add(subscriber); db.flush()
        meter = Meter(meter_no='LEDGER-M-1', subscriber_id=subscriber.id, transformer='TR-LEDGER')
        db.add(meter); db.flush()
        violation = Violation(meter_id=meter.id, reported_by=user.id, description='Ledger QA', status='approved', assessed_amount=Decimal('50.00'))
        db.add(violation); db.flush()
        payment = Payment(violation_id=violation.id, amount=Decimal('12.50'), reference='LEDGER-REF-001', recorded_by=user.id)
        db.add(payment); db.commit()
        violation_id, payment_id = violation.id, payment.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        result = client.get('/api/v1/payments/ledger?reference=LEDGER-REF', headers=headers)
        assert result.status_code == 200, result.text
        body = result.json()
        assert body['count'] == 1
        assert body['total_amount'] == '12.50'
        assert body['items'][0]['payment_id'] == payment_id
        assert body['items'][0]['violation_id'] == violation_id
        assert body['items'][0]['subscriber_no'] == 'LEDGER-QA-1'
        assert client.get('/api/v1/payments/ledger?date_from=2026-12-05&date_to=2026-12-01', headers=headers).status_code == 422
    with TestingSession() as db:
        assert db.get(Payment, payment_id) is not None
        assert db.query(AuditLog).filter_by(action='payment.recorded', entity_id=payment_id).count() == 0


def test_daily_payment_collection_summary_is_permission_protected_and_read_only():
    from decimal import Decimal
    from app.models.entities import Subscriber, Meter, Violation, Payment, AuditLog
    with TestingSession() as db:
        actor = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='payments.reconcile').first()
        if permission is None:
            permission = Permission(code='payments.reconcile', description='daily collection summaries')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='RECON-QA-1', full_name='Reconciliation QA')
        db.add(subscriber); db.flush()
        meter = Meter(meter_no='RECON-M-1', subscriber_id=subscriber.id)
        db.add(meter); db.flush()
        violation = Violation(meter_id=meter.id, reported_by=actor.id, description='Reconciliation QA',
                              status='approved', assessed_amount=Decimal('50.00'))
        db.add(violation); db.flush()
        payment = Payment(violation_id=violation.id, amount=Decimal('12.50'),
                          reference='RECON-PAY-0001', recorded_by=actor.id)
        db.add(payment); db.commit()
        payment_id = payment.id

    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={
            'username': 'qa_user', 'password': 'test-password-12345'
        }).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        response = client.get('/api/v1/payments/collections/summary', headers=headers)
        assert response.status_code == 200, response.text
        payload = response.json()
        assert payload['count'] >= 1
        assert Decimal(payload['total_amount']) >= Decimal('12.50')
        assert any(item['recorder_name'] == 'QA User' and item['payment_count'] >= 1
                   for item in payload['items'])
        assert payload['is_financially_closed'] is False
        invalid = client.get('/api/v1/payments/collections/summary?date_from=2026-12-31&date_to=2026-01-01',
                             headers=headers)
        assert invalid.status_code == 422

    with TestingSession() as db:
        assert db.get(Payment, payment_id) is not None
        assert db.query(AuditLog).filter_by(entity_type='payment', entity_id=payment_id).count() == 0


def test_subscriber_and_meter_master_data_requires_manage_permission_and_audits_changes():
    from app.models.entities import Permission, Role, Subscriber, Meter, AuditLog
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='subscribers.manage').first()
        if permission is None:
            permission = Permission(code='subscribers.manage', description='manage subscriber master data')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        db.commit()
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        headers = {'Authorization': f'Bearer {token}'}
        created = client.post('/api/v1/admin/subscribers', headers=headers, json={
            'subscriber_no':'MASTER-QA-1','full_name':'Master Data QA','phone':'777123456','neighborhood':'Al Mokha'})
        assert created.status_code == 201, created.text
        subscriber_id = created.json()['id']
        meter = client.post('/api/v1/admin/meters', headers=headers, json={
            'meter_no':'MASTER-M-1','subscriber_id':subscriber_id,'transformer':'T-01',
            'meter_type':'prepaid','latitude':13.3,'longitude':43.2})
        assert meter.status_code == 201, meter.text
        meter_id = meter.json()['id']
        updated = client.patch(f'/api/v1/admin/subscribers/{subscriber_id}', headers=headers, json={
            'full_name':'Master Data QA Updated','phone':'777999111','neighborhood':'Al Mokha North'})
        assert updated.status_code == 200, updated.text
        meter_update = client.patch(f'/api/v1/admin/meters/{meter_id}', headers=headers, json={
            'transformer':'T-02','meter_type':'prepaid','subscribed_at':None,'latitude':None,'longitude':None})
        assert meter_update.status_code == 200, meter_update.text
        duplicate = client.post('/api/v1/admin/meters', headers=headers, json={
            'meter_no':'MASTER-M-1','subscriber_id':subscriber_id})
        assert duplicate.status_code == 409
        invalid_coords = client.post('/api/v1/admin/meters', headers=headers, json={
            'meter_no':'MASTER-M-2','subscriber_id':subscriber_id,'latitude':13.2})
        assert invalid_coords.status_code == 422
        refs = client.get('/api/v1/admin/reference-data', headers=headers)
        assert refs.status_code == 200 and 'T-02' in refs.json()['transformers']
    with TestingSession() as db:
        assert db.query(Subscriber).filter_by(subscriber_no='MASTER-QA-1').count() == 1
        assert db.query(Meter).filter_by(meter_no='MASTER-M-1').count() == 1
        assert db.query(AuditLog).filter(AuditLog.action.in_(['subscriber.created','subscriber.updated','meter.created','meter.updated'])).count() == 4


def test_violations_register_requires_read_permission_and_returns_joined_records():
    from decimal import Decimal
    from app.models.entities import Subscriber, Meter, Violation, Payment
    with TestingSession() as db:
        user = db.query(User).filter_by(username='qa_user').one()
        role = db.query(Role).filter_by(name='qa_reader').one()
        permission = db.query(Permission).filter_by(code='violations.read').first()
        if permission is None:
            permission = Permission(code='violations.read', description='read violations')
            db.add(permission); db.flush()
        if permission not in role.permissions:
            role.permissions.append(permission)
        subscriber = Subscriber(subscriber_no='VLIST-QA-1', full_name='Violation List QA', neighborhood='اختبار')
        db.add(subscriber); db.flush()
        meter = Meter(meter_no='VLIST-M-1', subscriber_id=subscriber.id)
        db.add(meter); db.flush()
        violation = Violation(meter_id=meter.id, reported_by=user.id, description='Register listing test', status='approved', assessed_amount=Decimal('20.00'))
        db.add(violation); db.flush()
        db.add(Payment(violation_id=violation.id, amount=Decimal('5.00'), reference='VLIST-PAY-1', recorded_by=user.id))
        db.commit(); violation_id = violation.id
    with TestClient(app) as client:
        token = client.post('/api/v1/auth/login', json={'username':'qa_user','password':'test-password-12345'}).json()['access_token']
        response = client.get('/api/v1/violations', headers={'Authorization':f'Bearer {token}'}, params={'q':'VLIST-M-1'})
        assert response.status_code == 200, response.text
        payload = response.json()
        assert payload['total'] == 1
        item = payload['items'][0]
        assert item['id'] == violation_id
        assert item['subscriber']['subscriber_no'] == 'VLIST-QA-1'
        assert item['meter']['meter_no'] == 'VLIST-M-1'
        assert item['paid_total'] == '5.00'
        assert item['balance'] == '15.00'
