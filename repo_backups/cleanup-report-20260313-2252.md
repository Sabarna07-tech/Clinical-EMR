# Cleanup Report 20260313-2252

- Branch: maintenance/cleanup-20260313-2252
- Backup ZIP: ../clinic_emr_backup_20260313-2252.zip
- Artifacts Dir: repo_backups/audit_20260313-2252
- Manual approval status: Pending

## Validation
- flutter test --coverage: PASS (see flutter_test_before.txt)
- flutter build apk --debug: FAIL exit 1 (see flutter_build_before.txt and flutter_build_before_tail_200.txt)

## Key Artifacts
- repo_backups/audit_20260313-2252/deletions_preview.txt
- repo_backups/audit_20260313-2252/pr_body.md
- repo_backups/audit_20260313-2252/rollback_plan.txt
- repo_backups/audit_20260313-2252/command_ledger.txt

## Commit Diff Index
- Run: git log --name-status --oneline -n 5
