from datetime import datetime, timedelta, timezone
import jwt
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from sqlalchemy.orm import Session
from app.core.config import settings
from app.core.database import get_db
from app.models.entities import User

_hasher=PasswordHasher(time_cost=3,memory_cost=65536,parallelism=2)
_bearer=HTTPBearer(auto_error=False)
def hash_password(password:str)->str: return _hasher.hash(password)
def verify_password(password:str, hashed:str)->bool:
    try: return _hasher.verify(hashed,password)
    except (VerifyMismatchError,ValueError): return False

def create_token(user:User, token_type='access'):
    duration=timedelta(minutes=settings.access_token_minutes) if token_type=='access' else timedelta(days=settings.refresh_token_days)
    now=datetime.now(timezone.utc)
    return jwt.encode({'sub':user.id,'type':token_type,'iat':now,'exp':now+duration},settings.jwt_secret_key,algorithm=settings.jwt_algorithm)

def current_user(credentials:HTTPAuthorizationCredentials|None=Depends(_bearer),db:Session=Depends(get_db))->User:
    if not credentials: raise HTTPException(status_code=401,detail='Authentication required')
    try:
        payload=jwt.decode(credentials.credentials,settings.jwt_secret_key,algorithms=[settings.jwt_algorithm])
        if payload.get('type')!='access': raise ValueError('wrong token type')
        user=db.get(User,payload.get('sub'))
        if not user or not user.is_active: raise ValueError('inactive user')
        return user
    except Exception: raise HTTPException(status_code=401,detail='Invalid or expired access token')

def require_permission(code:str):
    def guard(user:User=Depends(current_user)):
        codes={p.code for role in user.roles for p in role.permissions}
        if code not in codes: raise HTTPException(status_code=403,detail='Insufficient permission')
        return user
    return guard
