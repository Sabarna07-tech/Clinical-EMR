import os
import re

migration_dir = "e:/clinic_emr/backend/api/alembic/versions"
for f in os.listdir(migration_dir):
    if f.endswith("_add_otpsession_and_tokenblacklist.py"):
        filepath = os.path.join(migration_dir, f)
        
        with open(filepath, "r") as file:
            content = file.read()
        
        # We just extract the create_table statements
        upgrade_tables = []
        for match in re.finditer(r"op\.create_table\([\s\S]*?\n    \)", content):
            upgrade_tables.append(match.group(0))
            
        new_upgrade = "def upgrade() -> None:\n    " + "\n    ".join(upgrade_tables) + "\n"
        
        downgrade_tables = []
        for match in re.finditer(r"op\.drop_table\([\s\S]*?\)", content):
            downgrade_tables.append(match.group(0))
            
        new_downgrade = "def downgrade() -> None:\n    " + "\n    ".join(downgrade_tables) + "\n"
        
        # Replace the functions
        content = re.sub(r"def upgrade\(\) -> None:[\s\S]*?def downgrade\(\) -> None:", new_upgrade + "\n" + "def downgrade() -> None:", content)
        content = re.sub(r"def downgrade\(\) -> None:[\s\S]*", new_downgrade, content)
        
        with open(filepath, "w") as file:
            file.write(content)
        print("Fixed " + f)
