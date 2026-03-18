# Clinic EMR Pilot QA Checklist

This checklist is provided for the pilot tester (the doctor) to verify all core workflows after installation.

## 1. Initial Setup & Security
- [ ] Launch the app for the first time.
- [ ] Create a 4-digit PIN lock.
- [ ] Close the app completely and reopen it; verify PIN prompt appears.
- [ ] Set up Doctor & Clinic profiles in Settings.
- [ ] Add an optional Gemini API Key in Settings to enable AI drafts.

## 2. Patient Management
- [ ] Create a new Patient (Demo Patient A).
- [ ] Edit the Patient details (add an email or phone number).
- [ ] Search for the patient in the "Patients" tab.

## 3. Core Clinical Workflow (Visit & Prescription)
- [ ] Open Demo Patient A and click "Add Visit / Prescription".
- [ ] Add Vitals (BP, Weight, Temperature).
- [ ] Add a Chief Complaint and Diagnosis.
- [ ] Prescribe a medication from the Medicine Master (search, select duration/frequency).
- [ ] Save the Visit.
- [ ] Click "Generate PDF" on the saved visit and verify the layout, logo (if added), and translation if AI is enabled.

## 4. Record Intake & Attachments
- [ ] Go to the Workflow Hub > Record Intake Center.
- [ ] (If in debug mode) Click the inject icon to simulate a record, or upload a real test PDF from the device.
- [ ] Review the uploaded record, trigger the "AI Triage Hint" (requires Gemini key).
- [ ] Accept and link the record to Demo Patient A.
- [ ] Open Demo Patient A > Reports Tab and verify the record appears.

## 5. Billing & Invoicing
- [ ] Open Demo Patient A and click "Create Invoice".
- [ ] Add the default Consultation Fee.
- [ ] Add an extra custom charge (e.g., "ECG").
- [ ] Save the invoice.
- [ ] Generate the Invoice PDF and verify totals.

## 6. Appointment Management
- [ ] Go to the Dashboard / Appointments screen.
- [ ] Create a manual walk-in appointment for today.
- [ ] Go to Workflow Hub > Appointment Requests.
- [ ] (If in debug mode) Simulate an incoming request.
- [ ] Approve the incoming request and assign a time slot.
- [ ] Verify both appointments show up on today's dashboard.

## 7. Patient Monitoring
- [ ] Open Demo Patient A > Monitoring Tab.
- [ ] Add a Blood Glucose reading (e.g., Fasting 120 mg/dL).
- [ ] Add a Vital reading (e.g., BP 140/90).
- [ ] Click the "Generate AI Trend Summary" button (requires Gemini key) and read the insights.

## 8. Communication & Follow-ups
- [ ] Open Demo Patient A > Communication Tab.
- [ ] Set "Preferred Language" in Patient Details to Spanish or Hindi.
- [ ] Open the Composer, select "Follow-up Reminder", and click "Draft with AI".
- [ ] Verify the draft is professional and in the correct language.

## 9. Data Safety (Backup & Restore)
- [ ] Go to Settings > Backup & Restore.
- [ ] Click "Create Full ZIP Backup".
- [ ] Look at the warning badge; it should say "Last Backup: [Today's Date]".
- [ ] (Optional/Advanced) Send the exported ZIP to yourself via email or save to Files.
- [ ] **Warning:** Do not test Restore unless you want to erase current sandbox data.

## 10. Analytics & Audit
- [ ] Go to the Insights / Analytics tab.
- [ ] Verify the patient count, visit count, and revenue numbers match your test data.
- [ ] (Optional) In Settings > Audit Logs, verify that actions (Create Visit, Backup, etc.) were logged locally.
