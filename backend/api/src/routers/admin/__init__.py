"""Hospital Admin APIs."""

from .orgs import router as orgs_router
from .branches import router as branches_router
from .departments import router as departments_router
from .facilities import router as facilities_router
from .staff import router as staff_router
from .master_data import router as master_data_router
from .compliance import router as compliance_router
from .ambulances import router as ambulances_router
