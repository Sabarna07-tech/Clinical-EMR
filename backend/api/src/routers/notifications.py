from uuid import UUID
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession

from ..database import get_db
from ..models import NotificationMessage, Patient
from ..schemas import NotificationMessageResponse
from ..security import get_current_user_token
from sqlalchemy import select

router = APIRouter()

def _verify_patient_access(token: dict, requested_patient_id: UUID):
    user_type = token.get("sub_type")
    if user_type != "patient":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only patients can access notifications")
    token_sub = str(token.get("sub"))
    if token_sub != str(requested_patient_id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access other patient's data")

@router.get("/patients/{patient_id}", response_model=list[NotificationMessageResponse])
async def get_patient_notifications(
    patient_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    _verify_patient_access(token, patient_id)
    
    notifications = (
        (await db.execute(select(NotificationMessage)
        .filter(NotificationMessage.patient_id == patient_id)
        .order_by(NotificationMessage.created_at.desc())
        .limit(50))).scalars().all()
    )
    return notifications


@router.patch("/{notification_id}/read", response_model=NotificationMessageResponse)
async def mark_notification_read(
    notification_id: UUID,
    token: dict = Depends(get_current_user_token),
    db: AsyncSession = Depends(get_db),
):
    user_type = token.get("sub_type")
    if user_type != "patient":
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Only patients can access notifications")
        
    notification = (await db.execute(select(NotificationMessage).filter(NotificationMessage.id == notification_id))).scalars().first()
    if not notification:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Notification not found")
        
    if str(notification.patient_id) != str(token.get("sub")):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Cannot access other patient's notification")
        
    notification.is_read = True
    await db.commit()
    await db.refresh(notification)
    return notification
