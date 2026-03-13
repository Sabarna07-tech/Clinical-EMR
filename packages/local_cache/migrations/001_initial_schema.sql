-- migrations/001_initial_schema.sql
-- This file documents the initial schema; actual schema is managed inline by DatabaseHelper.
-- Future schema changes should be added as numbered migrations here
-- and applied in DatabaseHelper._onUpgrade().

-- Example future migration (DO NOT APPLY YET — illustrative):
-- ALTER TABLE patients ADD COLUMN external_id TEXT;
-- ALTER TABLE visits ADD COLUMN synced_at TEXT;
-- CREATE INDEX IF NOT EXISTS idx_patients_external_id ON patients(external_id);

-- v1 tables (managed by DatabaseHelper inline):
--   doctors, patients, visits, appointments, prescriptions, reports,
--   invoices, invoice_items, payments, audit_logs, health_reminders,
--   patient_vitals, blood_glucose_logs, bmi_logs, insulin_logs,
--   medicines, medicine_masters, advice_masters, diagnosis_templates,
--   prescription_templates, investigation_masters, reminder_templates,
--   specialization_masters, appointment_requests, patient_preferences,
--   patient_communications, clinic_settings, inbound_records
