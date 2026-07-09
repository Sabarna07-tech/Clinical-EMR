# Claude Code prompt — Fix: authorize the telehealth signaling WebSocket

> Paste everything below the line into Claude Code with the `clinic_emr` repo open. Self-contained. Keep the suite green, commit focused, **stop at the STOP marker**. Security fix only — no unrelated changes.

---

You are working in **PulseDesk** (FastAPI backend). This run closes a **high-severity PHI security gap** in the telehealth WebRTC signaling WebSocket.

## The problem
`backend/api/src/routers/telehealth.py` → `@router.websocket("/{session_id}/signal")` authenticates only that the `?token=` JWT is *valid*. It never checks that the caller is a **participant** in that teleconsult session. So any authenticated user (any clinic, any patient) can join **any** session's signaling room by ID and exchange/observe WebRTC SDP/ICE — enabling interception or hijack of a medical video consult. (This is the same class of bug already fixed for the ambulance tracking WS in `routers/ambulance.py` — mirror that approach.)

Note: unlike the ambulance tracking socket (which is receive-only), telehealth signaling is **legitimately bidirectional** — the two peers must relay SDP/ICE to each other. So the fix is to **authorize who may join** and cap the room to the two real participants, not to make it receive-only.

## Ground rules
- Keep the suite green (baseline backend `pytest` 144). Add tests. No unrelated refactors.
- Mirror the existing hardened ambulance WS: load the entity, enforce clinic isolation + participant identity, close with clear codes (`4401` unauthenticated, `4403` forbidden, `4404` not found/wrong tenant) before `accept()`.
- Preserve WebRTC relay semantics for authorized peers.

## Implement
1. In the `signaling` WebSocket handler, after decoding the token (pass `db` so blacklisted tokens are rejected, consistent with the ambulance fix):
   - Load the `TeleconsultSession` by `session_id`. If missing → close `4404`.
   - Enforce **clinic isolation**: the token's `clinic_id` must equal the session's `clinic_id`; else close `4404`.
   - Enforce **participant identity**:
     - a `patient` token's `sub` must equal `session.patient_id`;
     - a `staff` token's `sub` must equal `session.doctor_id` (the assigned doctor). If your model allows other clinic staff to observe, restrict to that explicitly — default to doctor-only. Anyone else → close `4403`.
   - Only after these checks: `accept()` and join the room.
2. **Cap the room to the two legitimate peers.** Peer id should derive from the authenticated identity (doctor vs patient), not be spoofable. Reject/replace a third joiner so a session can't be flooded. Keep relaying `message` between the two authorized peers (bidirectional) but stamp `from` from the authenticated identity, never from client-supplied fields.
3. Do not weaken the existing REST teleconsult authorization; reuse the same session-fetch/ownership helper if one exists.

## Tests (add to the telehealth test module)
- The session's patient can connect; the session's doctor can connect.
- A **different patient** (same clinic) is rejected before accept.
- A **staff/patient from another clinic** is rejected.
- Missing/invalid token is rejected (`4401`).
- Two authorized peers can exchange a signaling message (relay still works); a spoofed `from` field in a client message is overwritten with the authenticated identity.
- Model the assertions on the existing `test_track_ws_*` ambulance tests (use `pytest.raises` around `websocket_connect` for the rejection cases).

## Acceptance criteria
- Only the session's doctor and patient (within the same clinic) can join; everyone else is closed before `accept()`.
- WebRTC relay between the two authorized peers still works; `from` is authenticated, not client-controlled.
- All 144 existing tests pass plus the new ones; no unrelated changes.
- One focused commit: `fix(security): authorize telehealth signaling WebSocket by session participant + clinic`.

## STOP
After it's green, **stop and summarize**: the checks added, close codes, how relay is preserved, and test counts. Do not start other findings (OTP lockout, appointment double-booking, webhook idempotency) — those are separate reviewed runs.
