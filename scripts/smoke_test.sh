#!/bin/sh
# Post-deploy smoke test for the PulseDesk API.
#
# Usage:
#   scripts/smoke_test.sh <BASE_URL> [--full]
#
#   scripts/smoke_test.sh https://pulsedesk-staging.fly.dev --full
#   scripts/smoke_test.sh https://pulsedesk-prod.fly.dev
#
# Always checks: GET /health = ok, GET /ready = ready (DB reachable).
#
# OTP path:
#   default  : side-effect-free reachability of the auth+DB path (no SMS sent,
#              no data created) — safe to run against PRODUCTION.
#   --full   : STAGING ONLY. Registers a throwaway doctor and completes an OTP
#              login using the `dev_otp` returned when DEBUG_OTP_MODE=True.
#              *** DEBUG_OTP_MODE must be UNSET in production. ***
set -eu

BASE="${1:-}"
MODE="${2:-}"
if [ -z "$BASE" ]; then
  echo "usage: $0 <BASE_URL> [--full]" >&2
  exit 2
fi
BASE="${BASE%/}"  # strip trailing slash

pass() { printf '  [PASS] %s\n' "$1"; }
fail() { printf '  [FAIL] %s\n' "$1" >&2; exit 1; }

echo "Smoke test -> $BASE"

# 1) Liveness -------------------------------------------------------------------
hbody="$(curl -fsS "$BASE/health")" || fail "/health unreachable"
printf '%s' "$hbody" | grep -q '"status"[[:space:]]*:[[:space:]]*"ok"' \
  || fail "/health not ok: $hbody"
pass "/health ok"

# 2) Readiness (DB ping) — 200 only when the DB is reachable --------------------
tmp="$(mktemp)"
code="$(curl -s -o "$tmp" -w '%{http_code}' "$BASE/ready" || true)"
rbody="$(cat "$tmp" 2>/dev/null || true)"; rm -f "$tmp"
[ "$code" = "200" ] || fail "/ready HTTP $code (DB not reachable?): $rbody"
printf '%s' "$rbody" | grep -q '"status"[[:space:]]*:[[:space:]]*"ready"' \
  || fail "/ready not ready: $rbody"
pass "/ready ready"

# 3) OTP path -------------------------------------------------------------------
if [ "$MODE" = "--full" ]; then
  # STAGING full login via dev_otp (server must have DEBUG_OTP_MODE=True).
  phone="99$(( $(date +%s) % 100000000 ))"
  curl -fsS -X POST "$BASE/v1/auth/doctor/register" \
    -H 'Content-Type: application/json' \
    -d "{\"name\":\"Smoke Doctor\",\"phone\":\"$phone\",\"clinic_name\":\"Smoke Clinic\"}" \
    >/dev/null || fail "doctor/register failed"
  pass "doctor registered ($phone)"

  otp_resp="$(curl -fsS -X POST "$BASE/v1/auth/request-otp" \
    -H 'Content-Type: application/json' -d "{\"phone\":\"$phone\"}")" \
    || fail "request-otp failed"
  dev_otp="$(printf '%s' "$otp_resp" \
    | sed -n 's/.*"dev_otp"[[:space:]]*:[[:space:]]*"\([0-9]*\)".*/\1/p')"
  [ -n "$dev_otp" ] \
    || fail "no dev_otp in response — is DEBUG_OTP_MODE=True? (it MUST be unset in prod): $otp_resp"
  pass "request-otp returned dev_otp"

  verify="$(curl -fsS -X POST "$BASE/v1/auth/verify-otp" \
    -H 'Content-Type: application/json' -d "{\"phone\":\"$phone\",\"otp\":\"$dev_otp\"}")" \
    || fail "verify-otp failed"
  printf '%s' "$verify" | grep -q '"access_token"' \
    || fail "no access_token from verify-otp: $verify"
  pass "OTP login end-to-end (access_token issued)"
else
  # PROD / default: reachability only — an unregistered patient phone returns
  # registration_required, so no OTP is generated and no SMS is sent.
  presp="$(curl -fsS -X POST "$BASE/v1/auth/patient/request-otp" \
    -H 'Content-Type: application/json' -d '{"phone":"0000000000"}')" \
    || fail "patient/request-otp unreachable"
  printf '%s' "$presp" | grep -q 'registration_required' \
    || fail "unexpected patient/request-otp response: $presp"
  pass "auth+DB path reachable (no OTP sent, no data created)"
  echo "  note: prod smoke skips OTP login; DEBUG_OTP_MODE must remain UNSET in production."
fi

echo "SMOKE PASSED"
