from uuid import UUID
from pydantic import BaseModel, Field

class AbhaOtpRequest(BaseModel): patient_id: UUID; channel: str = Field(pattern="^(mobile|aadhaar)$")
class AbhaOtpVerify(BaseModel): patient_id: UUID; transaction_id: str; otp: str = Field(min_length=4, max_length=10)
class CareContextRequest(BaseModel): patient_id: UUID; reference: str = Field(min_length=1, max_length=200)
class HipRecordRequest(BaseModel): patient_id: UUID; consent_artifact_ref: str = Field(min_length=1, max_length=200)
