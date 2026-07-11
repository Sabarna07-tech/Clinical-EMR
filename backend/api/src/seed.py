"""Seed script for PostgreSQL + UUID schema.

Run from backend/api:
    python -m src.seed
"""

import asyncio
from datetime import date

from .database import Base, SessionLocal, engine
from sqlalchemy import select, func
from . import hospital_models  # noqa: F401  (registers branches et al. on Base.metadata)
from .ambulance_models import Ambulance, AmbulanceRequest
from .models import (
    Appointment,
    Clinic,
    ClinicStaff,
    DoctorSlot,
    Patient,
    PatientAllergy,
    Visit,
)


async def seed_db() -> None:
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)

    db = SessionLocal()
    try:
        clinic = (await db.execute(select(Clinic).filter(Clinic.name == "Poddar Care Clinic"))).scalars().first()
        if clinic is None:
            clinic = Clinic(name="Poddar Care Clinic", address="Salt Lake, Kolkata")
            db.add(clinic)
            await db.flush()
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
            "can_manage_prescriptions": True,
            "can_manage_ambulance": True,
            "can_manage_pharmacy": True,
        }
        restricted_permissions = {
            "can_add_patient": True,
            "can_manage_appointments": True,
            "can_manage_billing": False,
            "can_record_vitals": False,
            "can_manage_lab_tests": False,
            "can_manage_branch_admin": False,
            "can_manage_prescriptions": False,
            "can_manage_pharmacy": False,
        }

        doctor = (await db.execute(select(ClinicStaff).filter(ClinicStaff.phone == "1234567890"))).scalars().first()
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
            await db.flush()
            print("[seed] Created doctor staff: Dr. Rohit Poddar")
        else:
            doctor.clinic_id = clinic.id
            doctor.role = "Doctor"
            doctor.name = "Dr. Rohit Poddar"
            doctor.permissions = all_permissions
            doctor.is_active = True
            print("[seed] Doctor staff already exists; updated fields")

        frontdesk = (await db.execute(select(ClinicStaff).filter(ClinicStaff.phone == "0987654321"))).scalars().first()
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
            await db.flush()
            print("[seed] Created front desk staff: Alice Receptionist")
        else:
            frontdesk.clinic_id = clinic.id
            frontdesk.role = "FrontDesk"
            frontdesk.name = "Alice Receptionist"
            frontdesk.permissions = restricted_permissions
            frontdesk.is_active = True
            print("[seed] Front desk staff already exists; updated fields")

        patient = (
            (await db.execute(select(Patient)
            .filter(Patient.clinic_id == clinic.id, Patient.phone == "9999999999"))).scalars().first()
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
            await db.flush()
            print("[seed] Created patient: Test Patient")
        else:
            print("[seed] Patient already exists: Test Patient")

        appointment = (
            (await db.execute(select(Appointment)
            .filter(
                Appointment.clinic_id == clinic.id,
                Appointment.patient_id == patient.id,
                Appointment.doctor_id == doctor.id,
                Appointment.appointment_date == date.today(),
                Appointment.appointment_time == "10:30",
            ))).scalars().first()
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
            await db.flush()
            print("[seed] Created appointment")
        else:
            print("[seed] Appointment already exists for today")

        visit = (
            (await db.execute(select(Visit)
            .filter(
                Visit.clinic_id == clinic.id,
                Visit.patient_id == patient.id,
                Visit.doctor_id == doctor.id,
                Visit.appointment_id == appointment.id,
                Visit.visit_date == date.today(),
            ))).scalars().first()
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

        # --- Seed doctor slots (weekly template) ---
        existing_slots = (
            (await db.execute(select(func.count()).select_from((select(DoctorSlot)
            .filter(DoctorSlot.doctor_id == doctor.id, DoctorSlot.clinic_id == clinic.id)).subquery()))).scalar()
        )
        if existing_slots == 0:
            slot_times = [
                ("09:00", "09:30"),
                ("09:30", "10:00"),
                ("10:00", "10:30"),
                ("10:30", "11:00"),
                ("11:00", "11:30"),
                ("11:30", "12:00"),
                ("14:00", "14:30"),
                ("14:30", "15:00"),
                ("15:00", "15:30"),
                ("15:30", "16:00"),
                ("16:00", "16:30"),
            ]
            # Monday through Saturday (0-5)
            for day in range(6):
                for start, end in slot_times:
                    db.add(DoctorSlot(
                        doctor_id=doctor.id,
                        clinic_id=clinic.id,
                        day_of_week=day,
                        start_time=start,
                        end_time=end,
                        is_active=True,
                    ))
            print(f"[seed] Created {6 * len(slot_times)} doctor slots (Mon-Sat)")
        else:
            print(f"[seed] Doctor slots already exist ({existing_slots} slots)")

        # --- Seed patient allergies ---
        existing_allergies = (
            (await db.execute(select(func.count()).select_from((select(PatientAllergy)
            .filter(PatientAllergy.patient_id == patient.id)).subquery()))).scalar()
        )
        if existing_allergies == 0:
            allergies = [
                PatientAllergy(
                    patient_id=patient.id,
                    clinic_id=clinic.id,
                    allergen="Aspirin",
                    reaction="Urticaria and bronchospasm",
                    severity="severe",
                    recorded_by=doctor.id,
                ),
                PatientAllergy(
                    patient_id=patient.id,
                    clinic_id=clinic.id,
                    allergen="Penicillin",
                    reaction="Skin rash",
                    severity="moderate",
                    recorded_by=doctor.id,
                ),
            ]
            db.add_all(allergies)
            print("[seed] Created 2 patient allergies (Aspirin, Penicillin)")
        else:
            print(f"[seed] Patient allergies already exist ({existing_allergies})")

        # --- Seed ambulance fleet + driver + sample request ---
        driver = (await db.execute(select(ClinicStaff).filter(ClinicStaff.phone == "8888888888"))).scalars().first()
        if driver is None:
            driver = ClinicStaff(
                clinic_id=clinic.id,
                role="Driver",
                phone="8888888888",
                name="Ravi Kumar",
                permissions={"can_manage_ambulance": True},
                is_active=True,
            )
            db.add(driver)
            await db.flush()
            print("[seed] Created ambulance driver: Ravi Kumar")
        else:
            print("[seed] Ambulance driver already exists")

        fleet = [
            # (registration, type, base_fare, per_km_rate, lat, lng)
            ("WB01AB1234", "BLS", 500, 15, 22.5850, 88.4100),
            ("WB01CD5678", "ALS", 1500, 30, 22.5760, 88.4200),
            ("WB01EF9012", "ICU", 2500, 45, 22.5900, 88.4150),
            ("WB01GH3456", "PTV", 300, 10, 22.5800, 88.4050),
        ]
        created_ambulances = 0
        first_ambulance = None
        for reg, vtype, base, rate, lat, lng in fleet:
            amb = (
                (await db.execute(select(Ambulance)
                .filter(Ambulance.clinic_id == clinic.id, Ambulance.registration_number == reg))).scalars().first()
            )
            if amb is None:
                amb = Ambulance(
                    clinic_id=clinic.id,
                    registration_number=reg,
                    vehicle_type=vtype,
                    status="available",
                    driver_id=driver.id,
                    driver_name=driver.name,
                    driver_phone=driver.phone,
                    current_lat=lat,
                    current_lng=lng,
                    base_fare=base,
                    per_km_rate=rate,
                    equipment={"oxygen": True, "stretcher": True, "ventilator": vtype in ("ALS", "ICU")},
                    is_active=True,
                )
                db.add(amb)
                await db.flush()
                created_ambulances += 1
            if first_ambulance is None:
                first_ambulance = amb
        print(f"[seed] Ambulance fleet ready ({created_ambulances} created)")

        existing_request = (
            (await db.execute(select(AmbulanceRequest)
            .filter(AmbulanceRequest.clinic_id == clinic.id, AmbulanceRequest.status == "requested"))).scalars().first()
        )
        if existing_request is None:
            db.add(AmbulanceRequest(
                clinic_id=clinic.id,
                patient_id=patient.id,
                requested_by_type="patient",
                requested_by_id=patient.id,
                vehicle_type="BLS",
                request_type="emergency",
                priority="high",
                status="requested",
                pickup_address="AB Block, Salt Lake, Kolkata",
                pickup_lat=22.5867,
                pickup_lng=88.4172,
                destination_address="Poddar Care Clinic, Salt Lake",
                destination_lat=22.5800,
                destination_lng=88.4100,
                contact_phone=patient.phone,
                chief_complaint="Chest pain, needs urgent transport",
                estimated_fare=600,
                distance_km=6.5,
            ))
            print("[seed] Created sample ambulance request (requested)")
        else:
            print("[seed] Sample ambulance request already exists")

        await db.commit()
        print("[seed] Seed complete.")
    except Exception:
        await db.rollback()
        raise
    finally:
        await db.close()


def seed() -> None:
    asyncio.run(seed_db())


if __name__ == "__main__":
    seed()
