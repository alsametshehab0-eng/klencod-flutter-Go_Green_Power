"""Create the first privileged user interactively; never runs automatically."""
import getpass
from sqlalchemy import select
from app.core.database import SessionLocal
from app.core.security import hash_password
from app.models.entities import User, Role, Permission

PERMISSIONS={
 'subscribers.read':'Read subscriber and meter records','subscribers.manage':'Create and update subscriber and meter master data','tasks.read':'Read assigned field tasks','tasks.update':'Update assigned task status',
 'admin.access.manage':'Manage roles and permissions from the dedicated access-control module',
 'violations.read':'Read the violations register','violations.create':'Submit a field violation','violations.review':'Review violations','violations.assess':'Record an approved violation assessment amount','violations.assessment.correct':'Correct a recorded assessment with immutable history','violations.attendance.update':'Record subscriber attendance for a reviewed violation','payments.record':'Record approved violation payments',
 'reports.read':'View operational reports','reports.export':'Export operational reports',
 'payments.read':'Read the payment ledger','payments.reconcile':'View read-only daily collection summaries',
}
def main():
    username=input('Admin username: ').strip()
    full_name=input('Full name: ').strip()
    password=getpass.getpass('Password (min 14 chars): ')
    if len(password)<14: raise SystemExit('Password must contain at least 14 characters')
    with SessionLocal() as db:
        if db.scalar(select(User).where(User.username==username)): raise SystemExit('Username already exists')
        role=Role(name='system_admin')
        role.permissions=[Permission(code=k,description=v) for k,v in PERMISSIONS.items()]
        user=User(username=username,full_name=full_name,password_hash=hash_password(password),roles=[role])
        db.add(user); db.commit()
    print('Initial administrator created. Store credentials in your approved password manager.')
if __name__=='__main__': main()
