with open('e:/clinic_emr/backend/api/src/models.py', 'r') as f:
    content = f.read()

new_models = """

# ---------------------------------------------------------------------------
# Auth / Sessions Security
# ---------------------------------------------------------------------------

class OtpSession(Base):
    \"\"\"Tracks OTP requests, retries, and lockouts.\"\"\"
    __tablename__ = "otp_sessions"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    phone: Mapped[str] = mapped_column(String(20), nullable=False, unique=True, index=True)
    otp_hash: Mapped[str] = mapped_column(String(128), nullable=False)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    retry_count: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    locked_until: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)


class TokenBlacklist(Base):
    \"\"\"Tracks revoked JWT tokens (JTIs).\"\"\"
    __tablename__ = "token_blacklist"

    id: Mapped[uuid.UUID] = mapped_column(PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    jti: Mapped[str] = mapped_column(String(64), nullable=False, unique=True, index=True)
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    revoked_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=lambda: datetime.utcnow(), server_default=func.now(), nullable=False)
"""

if "OtpSession" not in content:
    with open('e:/clinic_emr/backend/api/src/models.py', 'a') as f:
        f.write(new_models)
    print("models.py patched")
else:
    print("models.py already patched")
