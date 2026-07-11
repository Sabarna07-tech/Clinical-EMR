# WhatsApp Business Notifications — Setup Checklist

PulseDesk can send appointment reminders, invoice/payment messages, and
report-ready alerts over WhatsApp (`src/messaging.py` + `src/notify.py`).
The code is ready; **going live requires human setup in Meta Business
Manager that cannot be automated from this repo.** Do this before setting
`WHATSAPP_ENABLED=true` in production.

## 1. Register a WhatsApp Business Account (WABA)

1. Create (or use an existing) Meta Business Manager account.
2. Add a WhatsApp Business Account and a phone number dedicated to it (a
   number already active on personal/regular WhatsApp cannot be reused).
3. Verify the business and the phone number per Meta's flow.
4. Note the **Phone Number ID** and generate a **permanent access token**
   (a system-user token, not a short-lived one) — these become
   `WHATSAPP_PHONE_ID` and `WHATSAPP_TOKEN`.

## 2. Get message templates approved

WhatsApp (like SMS DLT in India) requires every business-initiated message
to use a **pre-approved template** — free-form text is not allowed outside
a customer-initiated 24-hour session window. Submit one template per event
this feature sends, matching the placeholders `notify()` fills in:

| Event | Suggested template body | Template name (default) |
| --- | --- | --- |
| Appointment confirmed | "Your appointment on {{1}} at {{2}} is confirmed." | `appointment_confirmed` |
| Appointment reminder | "Reminder: {{1}} is due on {{2}}." | `appointment_reminder` |
| Invoice issued | "A new invoice for ₹{{1}} has been issued." | `invoice_issued` |
| Payment received | "We've received your payment of ₹{{1}}. Thank you." | `payment_received` |
| Report ready | "Your {{1}} report \"{{2}}\" is ready to view." | `report_ready` |

Submit each in every language you serve (the template `name` stays the
same across languages in Meta's system — you submit one variant per
language code, and the Cloud API request picks the variant via
`language.code`, taken from the patient's `preferred_language`). Approval
typically takes minutes to a day; test with **utility** category templates
first (faster review) before requesting **marketing** category if needed.

If your approved template name differs from the defaults above, override it
per event via `WHATSAPP_TEMPLATE_<EVENT>` (e.g.
`WHATSAPP_TEMPLATE_APPOINTMENT_CONFIRMED=appt_confirm_v2`).

## 3. Configure the backend

```env
WHATSAPP_ENABLED="true"
WHATSAPP_PROVIDER="cloud"
WHATSAPP_TOKEN="<permanent system-user access token>"
WHATSAPP_PHONE_ID="<phone number id>"
# Optional: WHATSAPP_API_VERSION (default v21.0), WHATSAPP_TIMEOUT_SECONDS (default 10)
```

`validate_production_config` fails fast at startup if `WHATSAPP_ENABLED=true`
in production without `WHATSAPP_PROVIDER=cloud` + both credentials — you
can't accidentally ship the mock sender live.

## 4. Patient opt-in / preference

No extra setup needed — this reuses the existing `privacy_settings` JSON
column on `patients` (already settable via the patient-update endpoint):

- `{"notification_opt_out": true}` — suppress every external channel
  (WhatsApp and SMS); in-app notifications are unaffected.
- `{"preferred_channel": "whatsapp" | "sms" | "both" | "none"}` — pick the
  channel(s). With no explicit preference, WhatsApp is used when enabled,
  otherwise SMS.

## 5. Smoke test before enabling for real patients

1. Add your own phone as a test recipient in Meta's WhatsApp Manager (works
   without full business verification for a handful of test numbers).
2. Trigger each event once against your test number (approve an
   appointment, issue an invoice, record a payment, upload a report, create
   a same-day reminder) and confirm delivery + rendering.
3. Only then flip real patient traffic on.

## Known follow-ups (not built in this pass)

- **SMS templates**: `Msg91SmsSender.send_template` exists and is wired the
  same way as WhatsApp, but India's DLT requires its own per-event
  template registration (a separate approval process from WhatsApp's).
  Until those DLT templates exist, `preferred_channel: "sms"` will log a
  caught-and-swallowed send failure rather than deliver anything.
- **Scheduled reminders**: a reminder is only notified immediately if it's
  created already due (or overdue) today — there's no background scheduler
  in this backend to scan for reminders whose due date arrives later. A
  daily "dispatch due reminders" job is a tracked follow-up.
- **Gupshup/other BSP**: `MessageChannel` is structured so a second
  provider slots in as a new class + a `get_whatsapp_sender()` branch; not
  implemented because Cloud API direct-to-Meta is the primary path.
