from sqlalchemy import text
from src.database import engine
from src.models import Base

print("Dropping legacy otp_sessions table if it exists...")
with engine.connect() as conn:
    try:
        conn.execute(text("DROP TABLE otp_sessions"))
    except Exception as e:
        print(f"Ignoring error dropping otp_sessions: {e}")

print("Creating new tables...")
Base.metadata.create_all(bind=engine)
print("Database schema synchronized.")
