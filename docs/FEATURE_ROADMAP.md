# PulseDesk — Feature Roadmap (India market gaps)

Derived from a competitive scan of Indian EMR/HMS (MediXcel, Halemind, DocEngage, Practo Ray, DocPulse, Smart Clinic, Medoc, ShylCare). PulseDesk's **clinical core is ahead** (AI scribe, CDSS, e-Rx signing, telehealth, ambulance); these prompts close the **India operational + compliance gaps**. Run them one at a time, in this order, each gated on a green suite.

| # | Feature | Why | Effort | Prompt |
|---|---------|-----|--------|--------|
| 1 | WhatsApp notifications | No-show reduction; near-universal in IN clinics; reuses the sender abstraction | Low | `prompts/PROMPT_feature_whatsapp.md` |
| 2 | Queue / token management | First operational ask for OPD clinics | Medium | `prompts/PROMPT_feature_queue_token.md` |
| 3 | Pharmacy inventory + GST billing | Stock/batch/expiry + GST/HSN compliance | Medium | `prompts/PROMPT_feature_pharmacy_gst.md` |
| 4 | Lab / diagnostics workflow | Order-from-consult → result → alert | Medium | `prompts/PROMPT_feature_lab_orders.md` |
| 5 | ABDM / ABHA real integration | Compliance moat, increasingly mandated | High (external-gated) | `prompts/PROMPT_feature_abdm_abha.md` |

**Sequencing note:** 1–4 are self-contained and buildable/testable locally. #5 (ABDM) is heaviest and gated on NHA sandbox + HFR/HPR registration — start that paperwork in parallel (human task) even before the code run.

**PM reminder:** none of these outranks launching what exists (rotate the leaked key, deploy — see `PRE_LAUNCH_CHECKLIST.md`). Build these to widen the product while ops runs in parallel, not instead of it.
