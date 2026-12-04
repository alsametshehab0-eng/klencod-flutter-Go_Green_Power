from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from app.core.config import settings
from app.api.routes import router

app=FastAPI(title=settings.app_name,version='0.1.0',description='Go Green Power field operations API')
if settings.environment == 'production' and (settings.jwt_secret_key.startswith('CHANGE_ME') or len(settings.jwt_secret_key)<32):
    raise RuntimeError('JWT_SECRET_KEY must be a strong secret in production')
if settings.cors_origin_list:
    app.add_middleware(CORSMiddleware,allow_origins=settings.cors_origin_list,allow_credentials=True,allow_methods=['GET','POST','PUT','PATCH'],allow_headers=['Authorization','Content-Type','Idempotency-Key'])
app.include_router(router,prefix='/api/v1')
@app.get('/health')
def health(): return {'status':'ok','service':'go-green-power-api'}
