from pydantic import BaseModel, ConfigDict, Field
from typing import Optional
from decimal import Decimal
class LoginIn(BaseModel): username:str=Field(min_length=2,max_length=80); password:str=Field(min_length=8,max_length=256)
class TokenOut(BaseModel): access_token:str; refresh_token:str; token_type:str='bearer'
class RefreshIn(BaseModel): refresh_token:str
class SubscriberOut(BaseModel):
    id:str; subscriber_no:str; full_name:str; phone:Optional[str]; neighborhood:Optional[str]
    model_config=ConfigDict(from_attributes=True)
class MeterOut(BaseModel):
    id:str; meter_no:str; transformer:Optional[str]; meter_type:Optional[str]; subscribed_at:Optional[str]; latitude:Optional[float]; longitude:Optional[float]
    model_config=ConfigDict(from_attributes=True)
class ViolationCreate(BaseModel): meter_id:str; description:str=Field(min_length=5,max_length=5000)
class ReviewIn(BaseModel): decision:str=Field(pattern='^(approved|rejected|returned)$'); note:str=Field(default='',max_length=2000)
class PaymentIn(BaseModel): amount:Decimal=Field(gt=Decimal("0"),max_digits=14,decimal_places=2); reference:str=Field(min_length=4,max_length=120)
class TaskStatusIn(BaseModel): status:str=Field(pattern='^(in_progress|completed|blocked)$'); note:str=Field(default='',max_length=2000)

class ViolationAssessmentIn(BaseModel):
    assessed_amount: Decimal = Field(gt=Decimal("0"), max_digits=14, decimal_places=2)
    basis_note: str = Field(min_length=5, max_length=2000)

class ViolationAttendanceIn(BaseModel):
    attendance_status: str = Field(pattern='^(present|absent|refused|unknown)$')
    note: str = Field(default='', max_length=2000)

class RoleCreateIn(BaseModel):
    name: str = Field(min_length=2, max_length=80, pattern=r'^[a-zA-Z0-9_.-]+$')

class RolePermissionsIn(BaseModel):
    permission_codes: list[str] = Field(max_length=200)

class UserRolesIn(BaseModel):
    role_ids: list[str] = Field(max_length=50)


class AdminUserCreateIn(BaseModel):
    username: str = Field(min_length=3, max_length=80, pattern=r'^[a-zA-Z0-9_.-]+$')
    full_name: str = Field(min_length=2, max_length=180)
    password: str = Field(min_length=14, max_length=256)

class AdminUserActiveIn(BaseModel):
    is_active: bool


class ViolationAssessmentCorrectionIn(BaseModel):
    corrected_amount: Decimal = Field(gt=Decimal("0"), max_digits=14, decimal_places=2)
    reason: str = Field(min_length=10, max_length=2000)


class TaskCorrectionIn(BaseModel):
    status: str = Field(pattern='^(assigned|in_progress|blocked)$')
    reason: str = Field(min_length=10, max_length=2000)

class SubscriberCreateIn(BaseModel):
    subscriber_no: str = Field(min_length=1, max_length=80)
    full_name: str = Field(min_length=2, max_length=180)
    phone: Optional[str] = Field(default=None, max_length=40)
    neighborhood: Optional[str] = Field(default=None, max_length=120)

class SubscriberUpdateIn(BaseModel):
    full_name: str = Field(min_length=2, max_length=180)
    phone: Optional[str] = Field(default=None, max_length=40)
    neighborhood: Optional[str] = Field(default=None, max_length=120)

class MeterCreateIn(BaseModel):
    meter_no: str = Field(min_length=1, max_length=80)
    subscriber_id: str = Field(min_length=1, max_length=36)
    transformer: Optional[str] = Field(default=None, max_length=100)
    meter_type: Optional[str] = Field(default=None, max_length=80)
    subscribed_at: Optional[str] = Field(default=None, max_length=20)
    latitude: Optional[float] = Field(default=None, ge=-90, le=90)
    longitude: Optional[float] = Field(default=None, ge=-180, le=180)

class MeterUpdateIn(BaseModel):
    transformer: Optional[str] = Field(default=None, max_length=100)
    meter_type: Optional[str] = Field(default=None, max_length=80)
    subscribed_at: Optional[str] = Field(default=None, max_length=20)
    latitude: Optional[float] = Field(default=None, ge=-90, le=90)
    longitude: Optional[float] = Field(default=None, ge=-180, le=180)
