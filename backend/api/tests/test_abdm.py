import asyncio
import sys
from pathlib import Path

import pytest

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.abdm import AbdmError, MockAbdmClient
from src.main import validate_production_config

# Async code is driven via asyncio.run (no pytest-asyncio in this project).

def test_mock_abha_verification_persists_only_after_valid_otp():
    async def _do():
        client = MockAbdmClient(); txn = await client.request_otp(patient_reference="9999", channel="mobile")
        profile = await client.verify_otp(transaction_id=txn, otp="000000")
        assert profile.abha_id and profile.abha_address
        with pytest.raises(AbdmError): await client.verify_otp(transaction_id=txn, otp="wrong")
    asyncio.run(_do())

def test_production_abdm_requires_gateway_and_registry_credentials():
    with pytest.raises(RuntimeError, match="ABDM_CLIENT_ID"):
        validate_production_config({"ENV": "production", "DATABASE_URL": "postgresql://db", "CORS_ORIGINS": "https://x", "SMS_PROVIDER": "msg91", "MSG91_AUTH_KEY": "x", "MSG91_SENDER_ID": "x", "MSG91_TEMPLATE_ID": "x", "ABDM_ENABLED": "true", "ABDM_ENV": "sandbox"})
