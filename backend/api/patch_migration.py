import os

migration_dir = "e:/clinic_emr/backend/api/alembic/versions"
for f in os.listdir(migration_dir):
    if f.endswith("_add_otpsession_and_tokenblacklist.py"):
        filepath = os.path.join(migration_dir, f)
        with open(filepath, "r") as file:
            content = file.readlines()
        
        new_content = []
        for line in content:
            if "op.alter_column" in line or "type_=sa.UUID()" in line or "existing_type=sa.NUMERIC()" in line or "existing_nullable=" in line:
                pass # skip altering existing columns
            else:
                new_content.append(line)
        
        # Write back
        with open(filepath, "w") as file:
            file.writelines(new_content)
        print("Patched " + f)
