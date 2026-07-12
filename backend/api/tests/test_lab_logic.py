import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[1]
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from src.routers.lab import TRANSITIONS, result_flag


def test_result_flag_uses_reference_range_and_critical_thresholds():
    assert result_flag("90", "70-100") == "normal"
    assert result_flag("60", "70-100") == "low"
    assert result_flag("120", "70-100") == "high"
    assert result_flag("160", "70-100") == "critical"


def test_lab_status_lifecycle_rejects_skipping_collection_and_progress():
    assert "sample_collected" in TRANSITIONS["ordered"]
    assert "resulted" not in TRANSITIONS["ordered"]
    assert "verified" in TRANSITIONS["resulted"]
    assert not TRANSITIONS["verified"]
