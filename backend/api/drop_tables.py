import sqlite3

conn = sqlite3.connect('clinic_emr.db')
cursor = conn.cursor()
try:
    cursor.execute("DROP TABLE otp_sessions")
except Exception:
    pass
try:
    cursor.execute("DROP TABLE token_blacklist")
except Exception:
    pass
conn.commit()
conn.close()
print("Dropped tables")
