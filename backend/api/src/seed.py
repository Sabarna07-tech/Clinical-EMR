"""Seed script for PostgreSQL + UUID schema.

Run from backend/api:
    python -m src.seed
"""

from datetime import date

from .database import Base, SessionLocal, engine
from .models import Appointment, Clinic, ClinicStaff, Patient, Visit


def seed_db() -> None:
    Base.metadata.create_all(bind=engine)

    db = SessionLocal()
    try:
        clinic = db.query(Clinic).filter(Clinic.name == "Poddar Care Clinic").first()
        if clinic is None:
            clinic = Clinic(name="Poddar Care Clinic", address="Salt Lake, Kolkata")
            db.add(clinic)
            db.flush()
            print("[seed] Created clinic: Poddar Care Clinic")
        else:
            print("[seed] Clinic already exists: Poddar Care Clinic")

        all_permissions = {
            "can_add_patient": True,
            "can_manage_appointments": True,
            "can_manage_billing": True,
            "can_record_vitals": True,
            "can_manage_lab_tests": True,
            "can_manage_branch_admin": True,
        }
        restricted_permissions = {
            "can_add_patient": True,
            "can_manage_appointments": True,
            "can_manage_billing": False,
            "can_record_vitals": False,
            "can_manage_lab_tests": False,
            "can_manage_branch_admin": False,
        }

        doctor = db.query(ClinicStaff).filter(ClinicStaff.phone == "1234567890").first()
        if doctor is None:
            doctor = ClinicStaff(
                clinic_id=clinic.id,
                role="Doctor",
                phone="1234567890",
                name="Dr. Rohit Poddar",
                permissions=all_permissions,
                is_active=True,
            )
            db.add(doctor)
            db.flush()
            print("[seed] Created doctor staff: Dr. Rohit Poddar")
        else:
            doctor.clinic_id = clinic.id
            doctor.role = "Doctor"
            doctor.name = "Dr. Rohit Poddar"
            doctor.permissions = all_permissions
            doctor.is_active = True
            print("[seed] Doctor staff already exists; updated fields")

        frontdesk = db.query(ClinicStaff).filter(ClinicStaff.phone == "0987654321").first()
        if frontdesk is None:
            frontdesk = ClinicStaff(
                clinic_id=clinic.id,
                role="FrontDesk",
                phone="0987654321",
                name="Alice Receptionist",
                permissions=restricted_permissions,
                is_active=True,
            )
            db.add(frontdesk)
            db.flush()
            print("[seed] Created front desk staff: Alice Receptionist")
        else:
            frontdesk.clinic_id = clinic.id
            frontdesk.role = "FrontDesk"
            frontdesk.name = "Alice Receptionist"
            frontdesk.permissions = restricted_permissions
            frontdesk.is_active = True
            print("[seed] Front desk staff already exists; updated fields")

        patient = (
            db.query(Patient)
            .filter(Patient.clinic_id == clinic.id, Patient.phone == "9999999999")
            .first()
        )
        if patient is None:
            patient = Patient(
                clinic_id=clinic.id,
                phone="9999999999",
                name="Test Patient",
                dob=date(1992, 7, 14),
                blood_group="O+",
            )
            db.add(patient)
            db.flush()
            print("[seed] Created patient: Test Patient")
        else:
            print("[seed] Patient already exists: Test Patient")

        appointment = (
            db.query(Appointment)
            .filter(
                Appointment.clinic_id == clinic.id,
                Appointment.patient_id == patient.id,
                Appointment.doctor_id == doctor.id,
                Appointment.appointment_date == date.today(),
                Appointment.appointment_time == "10:30",
            )
            .first()
        )
        if appointment is None:
            appointment = Appointment(
                clinic_id=clinic.id,
                patient_id=patient.id,
                doctor_id=doctor.id,
                appointment_date=date.today(),
                appointment_time="10:30",
                status="booked",
                reason="Routine follow-up",
            )
            db.add(appointment)
            db.flush()
            print("[seed] Created appointment")
        else:
            print("[seed] Appointment already exists for today")

        visit = (
            db.query(Visit)
            .filter(
                Visit.clinic_id == clinic.id,
                Visit.patient_id == patient.id,
                Visit.doctor_id == doctor.id,
                Visit.appointment_id == appointment.id,
                Visit.visit_date == date.today(),
            )
            .first()
        )
        if visit is None:
            visit = Visit(
                clinic_id=clinic.id,
                patient_id=patient.id,
                doctor_id=doctor.id,
                appointment_id=appointment.id,
                visit_date=date.today(),
                chief_complaint="Mild fever and fatigue",
                diagnosis="Viral febrile illness",
                notes="Hydration, rest, and symptomatic treatment advised.",
            )
            db.add(visit)
            print("[seed] Created visit")
        else:
            print("[seed] Visit already exists for today")

        db.commit()
        print("[seed] Seed complete.")
    except Exception:
        db.rollback()
        raise
    finally:
        db.close()


def seed() -> None:
    seed_db()


if __name__ == "__main__":
    seed_db()
