"""Drug interaction checker with a built-in dataset of common interactions.

This module provides composition-based matching using salt/generic names
from the ``medicine_master`` table.  It is a **starter dataset** — for
production clinical use, integrate an external drug interaction API
(DrugBank, OpenFDA, etc.).
"""
from __future__ import annotations

from dataclasses import dataclass, field

# ---------------------------------------------------------------------------
# Data structures
# ---------------------------------------------------------------------------

@dataclass
class InteractionRule:
    """A single known drug-drug or drug-condition interaction."""
    drug_a: str                # salt/composition substring (case-insensitive)
    drug_b: str                # salt/composition substring (case-insensitive)
    severity: str              # "info" | "warning" | "critical"
    description: str           # clinical rationale
    category: str = "drug-drug"  # "drug-drug" | "drug-allergy" | "contraindication"


@dataclass
class InteractionWarning:
    drug_a: str
    drug_b: str
    severity: str
    description: str
    category: str


# ---------------------------------------------------------------------------
# Known interaction dataset (~50 high-priority rules)
# ---------------------------------------------------------------------------

KNOWN_INTERACTIONS: list[InteractionRule] = [
    # --- Anticoagulant interactions ---
    InteractionRule("warfarin", "aspirin", "critical",
                    "Concurrent use significantly increases bleeding risk. Monitor INR closely."),
    InteractionRule("warfarin", "ibuprofen", "critical",
                    "NSAIDs increase bleeding risk with warfarin. Avoid combination or use with extreme caution."),
    InteractionRule("warfarin", "metronidazole", "warning",
                    "Metronidazole inhibits warfarin metabolism, increasing anticoagulant effect."),
    InteractionRule("warfarin", "fluconazole", "critical",
                    "Fluconazole potently inhibits CYP2C9, markedly increasing warfarin levels."),
    InteractionRule("warfarin", "amiodarone", "critical",
                    "Amiodarone inhibits warfarin metabolism. Reduce warfarin dose by 30-50%."),
    InteractionRule("warfarin", "ciprofloxacin", "warning",
                    "Ciprofloxacin may enhance anticoagulant effect of warfarin."),

    # --- ACE inhibitor interactions ---
    InteractionRule("enalapril", "potassium chloride", "warning",
                    "ACE inhibitors + potassium supplements risk hyperkalemia."),
    InteractionRule("ramipril", "potassium chloride", "warning",
                    "ACE inhibitors + potassium supplements risk hyperkalemia."),
    InteractionRule("lisinopril", "potassium chloride", "warning",
                    "ACE inhibitors + potassium supplements risk hyperkalemia."),
    InteractionRule("enalapril", "spironolactone", "warning",
                    "Dual RAAS blockade + potassium-sparing diuretic increases hyperkalemia risk."),
    InteractionRule("ramipril", "spironolactone", "warning",
                    "Dual RAAS blockade + potassium-sparing diuretic increases hyperkalemia risk."),

    # --- Metformin interactions ---
    InteractionRule("metformin", "contrast dye", "critical",
                    "Hold metformin 48h before and after iodinated contrast to prevent lactic acidosis.",
                    category="contraindication"),
    InteractionRule("metformin", "alcohol", "warning",
                    "Alcohol increases risk of lactic acidosis with metformin.",
                    category="contraindication"),

    # --- Statin interactions ---
    InteractionRule("atorvastatin", "clarithromycin", "warning",
                    "Clarithromycin inhibits CYP3A4, increasing statin levels and rhabdomyolysis risk."),
    InteractionRule("simvastatin", "clarithromycin", "critical",
                    "Contraindicated combination. High risk of rhabdomyolysis."),
    InteractionRule("simvastatin", "erythromycin", "critical",
                    "Contraindicated. Erythromycin markedly increases simvastatin levels."),
    InteractionRule("atorvastatin", "itraconazole", "critical",
                    "Azole antifungals markedly increase statin exposure via CYP3A4 inhibition."),
    InteractionRule("simvastatin", "amlodipine", "warning",
                    "Limit simvastatin to 20mg/day when combined with amlodipine."),

    # --- SSRI / Serotonin syndrome ---
    InteractionRule("fluoxetine", "tramadol", "critical",
                    "Risk of serotonin syndrome. Avoid combination."),
    InteractionRule("sertraline", "tramadol", "critical",
                    "Risk of serotonin syndrome. Avoid combination."),
    InteractionRule("fluoxetine", "linezolid", "critical",
                    "Linezolid (MAO inhibitor) + SSRI: high risk of serotonin syndrome."),
    InteractionRule("sertraline", "linezolid", "critical",
                    "Linezolid (MAO inhibitor) + SSRI: high risk of serotonin syndrome."),
    InteractionRule("fluoxetine", "sumatriptan", "warning",
                    "SSRIs + triptans may increase serotonin syndrome risk."),

    # --- Digoxin interactions ---
    InteractionRule("digoxin", "amiodarone", "critical",
                    "Amiodarone increases digoxin levels by 70-100%. Reduce digoxin dose."),
    InteractionRule("digoxin", "verapamil", "warning",
                    "Verapamil increases digoxin levels. Monitor digoxin serum concentration."),
    InteractionRule("digoxin", "clarithromycin", "warning",
                    "Macrolides increase digoxin absorption, risk of toxicity."),

    # --- Lithium interactions ---
    InteractionRule("lithium", "ibuprofen", "critical",
                    "NSAIDs decrease lithium clearance, causing toxicity. Monitor lithium levels."),
    InteractionRule("lithium", "diclofenac", "critical",
                    "NSAIDs decrease lithium clearance, causing toxicity."),
    InteractionRule("lithium", "hydrochlorothiazide", "warning",
                    "Thiazide diuretics reduce lithium excretion. Monitor lithium levels."),

    # --- Aminoglycoside interactions ---
    InteractionRule("gentamicin", "furosemide", "warning",
                    "Loop diuretics increase ototoxicity and nephrotoxicity of aminoglycosides."),
    InteractionRule("amikacin", "furosemide", "warning",
                    "Loop diuretics increase ototoxicity and nephrotoxicity of aminoglycosides."),

    # --- Quinolone interactions ---
    InteractionRule("ciprofloxacin", "theophylline", "warning",
                    "Ciprofloxacin inhibits theophylline metabolism, increasing toxicity risk."),
    InteractionRule("ciprofloxacin", "antacid", "info",
                    "Antacids (Al/Mg) reduce ciprofloxacin absorption. Space by 2 hours.",
                    category="contraindication"),
    InteractionRule("levofloxacin", "antacid", "info",
                    "Antacids reduce fluoroquinolone absorption. Space by 2 hours.",
                    category="contraindication"),

    # --- Methotrexate interactions ---
    InteractionRule("methotrexate", "trimethoprim", "critical",
                    "Both are folate antagonists. Combination increases pancytopenia risk."),
    InteractionRule("methotrexate", "ibuprofen", "warning",
                    "NSAIDs decrease methotrexate clearance, increasing toxicity risk."),
    InteractionRule("methotrexate", "aspirin", "warning",
                    "Aspirin decreases methotrexate renal clearance."),

    # --- Phenytoin interactions ---
    InteractionRule("phenytoin", "fluconazole", "critical",
                    "Fluconazole inhibits phenytoin metabolism, causing toxicity."),
    InteractionRule("phenytoin", "isoniazid", "warning",
                    "Isoniazid inhibits phenytoin metabolism. Monitor phenytoin levels."),

    # --- Cardiovascular ---
    InteractionRule("amlodipine", "atenolol", "info",
                    "Additive hypotensive and bradycardic effect. Monitor blood pressure."),
    InteractionRule("sildenafil", "nitroglycerin", "critical",
                    "Contraindicated. Profound hypotension risk."),
    InteractionRule("sildenafil", "isosorbide", "critical",
                    "PDE5 inhibitors + nitrates: severe hypotension risk. Contraindicated."),

    # --- Antibiotic / oral contraceptive ---
    InteractionRule("rifampicin", "ethinylestradiol", "critical",
                    "Rifampicin induces metabolism of oral contraceptives, reducing efficacy."),
    InteractionRule("rifampicin", "warfarin", "critical",
                    "Rifampicin is a potent CYP inducer, dramatically reducing warfarin effect."),

    # --- GI ---
    InteractionRule("omeprazole", "clopidogrel", "warning",
                    "Omeprazole inhibits CYP2C19, reducing clopidogrel activation. Consider pantoprazole."),

    # --- CNS ---
    InteractionRule("carbamazepine", "erythromycin", "critical",
                    "Erythromycin inhibits carbamazepine metabolism, causing toxicity."),
    InteractionRule("carbamazepine", "valproic acid", "warning",
                    "Complex interaction: carbamazepine levels may increase while valproate decreases."),

    # --- Diabetes ---
    InteractionRule("glibenclamide", "fluconazole", "warning",
                    "Fluconazole inhibits sulfonylurea metabolism, increasing hypoglycemia risk."),
    InteractionRule("insulin", "propranolol", "warning",
                    "Beta-blockers mask hypoglycemia symptoms and prolong insulin-induced hypoglycemia."),
]


# ---------------------------------------------------------------------------
# Checker logic
# ---------------------------------------------------------------------------

def _normalise(name: str) -> str:
    """Lowercase and strip for comparison."""
    return name.strip().lower()


def check_drug_drug_interactions(
    medicine_names: list[str],
    compositions: list[str] | None = None,
) -> list[InteractionWarning]:
    """Check a list of medicines for known drug-drug interactions.

    Parameters
    ----------
    medicine_names:
        Brand or generic names of the medicines being prescribed.
    compositions:
        Salt/composition strings (from medicine_master). If provided,
        matching is also done against compositions for better coverage.

    Returns
    -------
    List of ``InteractionWarning`` objects, sorted by severity (critical first).
    """
    # Build a set of normalised tokens to match against
    tokens: set[str] = set()
    for name in medicine_names:
        tokens.add(_normalise(name))
        # Also add individual words for partial matching
        for word in _normalise(name).split():
            if len(word) > 3:
                tokens.add(word)

    if compositions:
        for comp in compositions:
            if comp and comp.strip().lower() not in ("null", ""):
                tokens.add(_normalise(comp))
                for word in _normalise(comp).split("+"):
                    cleaned = word.strip()
                    if len(cleaned) > 3:
                        tokens.add(cleaned)

    warnings: list[InteractionWarning] = []
    seen: set[tuple[str, str]] = set()

    for rule in KNOWN_INTERACTIONS:
        a_norm = _normalise(rule.drug_a)
        b_norm = _normalise(rule.drug_b)

        a_match = any(a_norm in t or t in a_norm for t in tokens if len(t) > 3)
        b_match = any(b_norm in t or t in b_norm for t in tokens if len(t) > 3)

        if a_match and b_match:
            key = tuple(sorted([a_norm, b_norm]))
            if key not in seen:
                seen.add(key)
                warnings.append(InteractionWarning(
                    drug_a=rule.drug_a,
                    drug_b=rule.drug_b,
                    severity=rule.severity,
                    description=rule.description,
                    category=rule.category,
                ))

    severity_order = {"critical": 0, "warning": 1, "info": 2}
    warnings.sort(key=lambda w: severity_order.get(w.severity, 9))
    return warnings


def check_allergy_conflicts(
    medicine_names: list[str],
    compositions: list[str] | None,
    patient_allergies: list[str],
) -> list[InteractionWarning]:
    """Check if any proposed medicines conflict with known patient allergies.

    Matching is substring-based on both brand name and composition.
    """
    if not patient_allergies:
        return []

    tokens: set[str] = set()
    for name in medicine_names:
        tokens.add(_normalise(name))
        for word in _normalise(name).split():
            if len(word) > 3:
                tokens.add(word)
    if compositions:
        for comp in compositions:
            if comp and comp.strip().lower() not in ("null", ""):
                for word in _normalise(comp).split("+"):
                    cleaned = word.strip()
                    if len(cleaned) > 3:
                        tokens.add(cleaned)

    warnings: list[InteractionWarning] = []
    for allergy in patient_allergies:
        allergy_norm = _normalise(allergy)
        for token in tokens:
            if allergy_norm in token or token in allergy_norm:
                warnings.append(InteractionWarning(
                    drug_a=allergy,
                    drug_b=token,
                    severity="critical",
                    description=f"Patient has a known allergy to '{allergy}'. "
                                f"The prescribed medicine contains or is related to '{token}'.",
                    category="drug-allergy",
                ))
                break  # one warning per allergy is enough

    return warnings
