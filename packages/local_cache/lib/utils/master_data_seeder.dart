import 'package:clinic_domain/models/medicine_master.dart';
import 'package:clinic_domain/models/investigation_master.dart';
import 'package:clinic_domain/models/advice_master.dart';
import 'package:clinic_domain/models/diagnosis_template.dart';
import 'package:clinic_domain/models/prescription_template.dart';

class MasterDataSeeder {
  static List<MedicineMaster> get medicines => [
    // Analgesics & NSAIDs
    MedicineMaster(brandName: 'Aceclofenac 100mg', genericName: 'Aceclofenac', strength: '100 mg', form: 'Tablet', commonFrequency: 'BD', commonDuration: '3 days', notes: 'After food. Caution in CV/renal risk.', searchKeywords: 'pain inflammation nsaid joint'),
    MedicineMaster(brandName: 'Aspirin 75mg (Enteric)', genericName: 'Aspirin', strength: '75 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: 'Long-term', notes: 'After food. Bleeding risk.', searchKeywords: 'antiplatelet cardiac mi stroke prevention'),
    MedicineMaster(brandName: 'Diclofenac 50mg', genericName: 'Diclofenac Sodium', strength: '50 mg', form: 'Tablet', commonFrequency: 'TDS', commonDuration: '3 days', notes: 'After food.', searchKeywords: 'pain inflammation dysmenorrhea'),
    MedicineMaster(brandName: 'Diclofenac 1% Gel', genericName: 'Diclofenac Sodium', strength: '1%', form: 'Gel', commonFrequency: 'TDS', commonDuration: 'As needed', notes: 'Apply 2-4g to affected area.', searchKeywords: 'local pain joint soft tissue topical'),
    MedicineMaster(brandName: 'Ibuprofen 400mg', genericName: 'Ibuprofen', strength: '400 mg', form: 'Tablet', commonFrequency: 'TDS', commonDuration: '3 days', notes: 'With or after food. Caution asthma, GI ulcer.', searchKeywords: 'fever mild pain inflammation nsaid'),
    MedicineMaster(brandName: 'Mefenamic Acid 250mg', genericName: 'Mefenamic Acid', strength: '250 mg', form: 'Capsule', commonFrequency: 'TDS', commonDuration: '3 days', notes: 'After food.', searchKeywords: 'pain dysmenorrhea periods'),
    MedicineMaster(brandName: 'Paracetamol 500mg', genericName: 'Paracetamol', strength: '500 mg', form: 'Tablet', commonFrequency: 'SOS', commonDuration: '3 days', notes: 'Max 4g/day. Hepatotoxic in overdose.', searchKeywords: 'fever mild pain headache dolo'),
    MedicineMaster(brandName: 'Tramadol 50mg', genericName: 'Tramadol HCl', strength: '50 mg', form: 'Tablet', commonFrequency: 'TDS', commonDuration: '3 days', notes: 'Risk of dependence, seizures.', searchKeywords: 'severe pain moderate pain opiate'),

    // Antibiotics
    MedicineMaster(brandName: 'Amoxicillin 500mg', genericName: 'Amoxicillin', strength: '500 mg', form: 'Tablet', commonFrequency: 'TDS', commonDuration: '5 days', notes: 'At start of meal.', searchKeywords: 'urti otitis sinusitis rti dent'),
    MedicineMaster(brandName: 'Amoxy-Clav 625mg', genericName: 'Amoxicillin + Clavulanic Acid', strength: '500/125 mg', form: 'Tablet', commonFrequency: 'BD', commonDuration: '5 days', notes: 'At start of meal.', searchKeywords: 'urti rti skin bite dental augmentin'),
    MedicineMaster(brandName: 'Azithromycin 500mg', genericName: 'Azithromycin', strength: '500 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: '3 days', notes: '1 hr before or 2 hr after food.', searchKeywords: 'urti bronchitis atypical pneumonia sti macrolide'),
    MedicineMaster(brandName: 'Cefixime 200mg', genericName: 'Cefixime', strength: '200 mg', form: 'Tablet', commonFrequency: 'BD', commonDuration: '5 days', notes: 'With or without food.', searchKeywords: 'uti otitis gonorrhea typhoid cephalosporin'),
    MedicineMaster(brandName: 'Cefpodoxime 200mg', genericName: 'Cefpodoxime', strength: '200 mg', form: 'Tablet', commonFrequency: 'BD', commonDuration: '5 days', notes: 'With food for better absorption.', searchKeywords: 'urti uti soft tissue'),
    MedicineMaster(brandName: 'Ciprofloxacin 500mg', genericName: 'Ciprofloxacin', strength: '500 mg', form: 'Tablet', commonFrequency: 'BD', commonDuration: '5 days', notes: 'Empty stomach. Tendon risk.', searchKeywords: 'uti gi typhoid fluoroquinolone'),
    MedicineMaster(brandName: 'Doxycycline 100mg', genericName: 'Doxycycline Hyclate', strength: '100 mg', form: 'Tablet', commonFrequency: 'BD', commonDuration: '7 days', notes: 'With food/milk. Swallow upright.', searchKeywords: 'atypical acne malaria scrub typhus tetracycline'),
    MedicineMaster(brandName: 'Metronidazole 400mg', genericName: 'Metronidazole', strength: '400 mg', form: 'Tablet', commonFrequency: 'TDS', commonDuration: '5 days', notes: 'After food. Avoid alcohol.', searchKeywords: 'anaerobic amoebiasis giardiasis dental vaginosis'),
    MedicineMaster(brandName: 'Norfloxacin 400mg', genericName: 'Norfloxacin', strength: '400 mg', form: 'Tablet', commonFrequency: 'BD', commonDuration: '5 days', notes: 'Empty stomach.', searchKeywords: 'uti gastro gi'),
    MedicineMaster(brandName: 'Ofloxacin 200mg', genericName: 'Ofloxacin', strength: '200 mg', form: 'Tablet', commonFrequency: 'BD', commonDuration: '5 days', notes: 'With or without food.', searchKeywords: 'uti gi typhoid sti'),

    // Antifungals / Antivirals
    MedicineMaster(brandName: 'Fluconazole 150mg', genericName: 'Fluconazole', strength: '150 mg', form: 'Tablet', commonFrequency: 'Stat', commonDuration: '1 day', notes: 'Vaginal candidiasis single dose.', searchKeywords: 'thrush candida fungal yeast'),
    MedicineMaster(brandName: 'Clotrimazole 1% Cream', genericName: 'Clotrimazole', strength: '1%', form: 'Cream', commonFrequency: 'BD', commonDuration: '14 days', notes: 'Apply to affected area.', searchKeywords: 'fungal skin tinea candidiasis'),
    MedicineMaster(brandName: 'Aciclovir 400mg', genericName: 'Aciclovir', strength: '400 mg', form: 'Tablet', commonFrequency: '5 times a day', commonDuration: '7 days', notes: 'Adequate fluids.', searchKeywords: 'herpes hsv zoster viral'),

    // GI & Antacids
    MedicineMaster(brandName: 'Pantoprazole 40mg', genericName: 'Pantoprazole', strength: '40 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: '14 days', notes: 'Before breakfast.', searchKeywords: 'gerd acid ulcer ppi gastritis'),
    MedicineMaster(brandName: 'Rabeprazole 20mg', genericName: 'Rabeprazole', strength: '20 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: '14 days', notes: 'Before breakfast.', searchKeywords: 'gerd acid ulcer ppi'),
    MedicineMaster(brandName: 'Domperidone 10mg', genericName: 'Domperidone', strength: '10 mg', form: 'Tablet', commonFrequency: 'TDS', commonDuration: '5 days', notes: '15-30 min before meals.', searchKeywords: 'nausea vomiting bloating motility'),
    MedicineMaster(brandName: 'Antacid Gel (Al+Mg)', genericName: 'Al + Mg Hydroxide', strength: 'Standard', form: 'Syrup', commonFrequency: 'TDS', commonDuration: '5 days', notes: '10 ml after meals.', searchKeywords: 'heartburn dyspepsia acid gel'),
    MedicineMaster(brandName: 'Bisacodyl 5mg', genericName: 'Bisacodyl', strength: '5 mg', form: 'Tablet', commonFrequency: 'HS', commonDuration: '3 days', notes: 'Empty stomach at night.', searchKeywords: 'constipation laxative bowel'),
    MedicineMaster(brandName: 'Lactulose Syrup', genericName: 'Lactulose', strength: '10g/15ml', form: 'Syrup', commonFrequency: 'OD', commonDuration: 'As needed', notes: '15-30 ml at night.', searchKeywords: 'constipation laxative safe'),

    // Cardiovascular / Metabolic
    MedicineMaster(brandName: 'Amlodipine 5mg', genericName: 'Amlodipine', strength: '5 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: '1 month', notes: 'Monitor BP.', searchKeywords: 'hypertension bp amlo ccb'),
    MedicineMaster(brandName: 'Atorvastatin 10mg', genericName: 'Atorvastatin', strength: '10 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: '1 month', notes: 'Evening dose preferred.', searchKeywords: 'cholesterol lipid statin atorva'),
    MedicineMaster(brandName: 'Metformin 500mg', genericName: 'Metformin', strength: '500 mg', form: 'Tablet', commonFrequency: 'BD', commonDuration: '1 month', notes: 'Immediately after food.', searchKeywords: 'diabetes dm sugar type 2'),
    MedicineMaster(brandName: 'Telmisartan 40mg', genericName: 'Telmisartan', strength: '40 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: '1 month', notes: 'Monitor BP.', searchKeywords: 'hypertension bp arb telmi'),

    // Respiratory / Antihistamine
    MedicineMaster(brandName: 'Ambroxol Syrup', genericName: 'Ambroxol', strength: '30mg/5ml', form: 'Syrup', commonFrequency: 'TDS', commonDuration: '5 days', notes: 'After food.', searchKeywords: 'cough wet productive mucus'),
    MedicineMaster(brandName: 'Cetirizine 10mg', genericName: 'Cetirizine', strength: '10 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: '5 days', notes: 'At night due to slight sedation.', searchKeywords: 'allergy rhinitis cold sneeze itch'),
    MedicineMaster(brandName: 'Salbutamol 4mg', genericName: 'Salbutamol', strength: '4 mg', form: 'Tablet', commonFrequency: 'TDS', commonDuration: '5 days', notes: 'Reliever.', searchKeywords: 'asthma wheeze copd breather'),
    MedicineMaster(brandName: 'Montelukast 10mg', genericName: 'Montelukast', strength: '10 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: '1 month', notes: 'Take at night.', searchKeywords: 'asthma allergy prevention'),

    // Vitamins & Minerals
    MedicineMaster(brandName: 'Ascorbic Acid 500mg', genericName: 'Vitamin C', strength: '500 mg', form: 'Tablet', commonFrequency: 'OD', commonDuration: '30 days', notes: 'Immunity/supplement.', searchKeywords: 'vit c scurvy immunity'),
    MedicineMaster(brandName: 'B-Complex / Multivitamin', genericName: 'B-Complex', strength: 'Standard', form: 'Capsule', commonFrequency: 'OD', commonDuration: '30 days', notes: 'With food.', searchKeywords: 'weakness supplement vit b'),
    MedicineMaster(brandName: 'Iron + Folic Acid', genericName: 'Ferrous + Folic', strength: 'Standard', form: 'Tablet', commonFrequency: 'OD', commonDuration: '30 days', notes: 'Avoid with dairy/tea.', searchKeywords: 'anaemia hb hemaglobin blood'),
    MedicineMaster(brandName: 'Vitamin D3 60k IU', genericName: 'Cholecalciferol', strength: '60,000 IU', form: 'Capsule', commonFrequency: 'Once a week', commonDuration: '8 weeks', notes: 'With fatty meal.', searchKeywords: 'bone vit d deficiency'),
  ];

  static List<InvestigationMaster> get investigations => [
    InvestigationMaster(name: 'Complete Blood Count (CBC)', category: 'Haematology'),
    InvestigationMaster(name: 'Lipid Profile', category: 'Biochemistry'),
    InvestigationMaster(name: 'Liver Function Test (LFT)', category: 'Biochemistry'),
    InvestigationMaster(name: 'Kidney Function Test (KFT)', category: 'Biochemistry'),
    InvestigationMaster(name: 'Fasting Blood Sugar (FBS)', category: 'Diabetology'),
    InvestigationMaster(name: 'Post Prandial Blood Sugar (PPBS)', category: 'Diabetology'),
    InvestigationMaster(name: 'HbA1c', category: 'Diabetology'),
    InvestigationMaster(name: 'Thyroid Profile (T3, T4, TSH)', category: 'Endocrinology'),
    InvestigationMaster(name: 'Urine Routine & Microscopic', category: 'Clinical Pathology'),
    InvestigationMaster(name: 'Chest X-Ray (PA View)', category: 'Radiology'),
    InvestigationMaster(name: 'ECG', category: 'Cardiology'),
    InvestigationMaster(name: 'USG Abdomen & Pelvis', category: 'Radiology'),
    InvestigationMaster(name: 'Widal Test', category: 'Serology'),
    InvestigationMaster(name: 'Dengue NS1 Antigen', category: 'Serology'),
  ];

  static List<AdviceMaster> get adviceLines => [
    AdviceMaster(adviceText: 'Drink plenty of warm water and stay hydrated.', category: 'General'),
    AdviceMaster(adviceText: 'Take 7-8 hours of sleep daily.', category: 'General'),
    AdviceMaster(adviceText: 'Avoid spicy, oily, and outside food.', category: 'Gastrointestinal'),
    AdviceMaster(adviceText: 'Avoid smoking and alcohol completely.', category: 'Lifestyle'),
    AdviceMaster(adviceText: 'Do moderate exercise for 30 mins, 5 days a week.', category: 'Lifestyle'),
    AdviceMaster(adviceText: 'Restrict salt intake to less than 5g per day.', category: 'Cardiovascular'),
    AdviceMaster(adviceText: 'Avoid cold beverages, ice creams, and chilled foods.', category: 'Respiratory'),
    AdviceMaster(adviceText: 'Wash hands frequently and use a mask in crowds.', category: 'Infectious'),
    AdviceMaster(adviceText: 'Complete the full course of antibiotics, do not stop in between.', category: 'Infectious'),
    AdviceMaster(adviceText: 'Monitor blood pressure at home regularly.', category: 'Cardiovascular'),
    AdviceMaster(adviceText: 'Monitor blood sugar levels (fasting and PP) regularly.', category: 'Diabetology'),
    AdviceMaster(adviceText: 'Follow up immediately if fever persists beyond 3 days or breathing difficulty occurs.', category: 'Emergency'),
  ];

  static List<DiagnosisTemplate> get diagnosisTemplates => [
    DiagnosisTemplate(diagnosisName: 'Viral Fever', defaultAdvice: 'Take rest, drink plenty of warm water.', defaultInvestigation: 'CBC'),
    DiagnosisTemplate(diagnosisName: 'Acute Gastroenteritis', defaultAdvice: 'Avoid spicy, oily, and outside food.\nORS for rehydration.', defaultInvestigation: 'Stool Routine'),
    DiagnosisTemplate(diagnosisName: 'Upper Respiratory Tract Infection', defaultAdvice: 'Avoid cold beverages, ice creams.\nSteam inhalation twice a day.', defaultInvestigation: ''),
    DiagnosisTemplate(diagnosisName: 'Hypertension', defaultAdvice: 'Restrict salt intake to less than 5g per day.\nMonitor blood pressure at home regularly.', defaultInvestigation: 'Lipid Profile, KFT, ECG'),
  ];

  static List<PrescriptionTemplate> get prescriptionTemplates => [
    // Viral Fever Template
    PrescriptionTemplate(diagnosisTemplateId: '1', medicineMasterId: '7', dosage: '500 mg', frequency: 'SOS', duration: '3 days', instructions: 'After food'),
    PrescriptionTemplate(diagnosisTemplateId: '1', medicineMasterId: '35', dosage: '10 mg', frequency: 'OD', duration: '3 days', instructions: 'At night'),
    // AGE Template
    PrescriptionTemplate(diagnosisTemplateId: '2', medicineMasterId: '16', dosage: '400 mg', frequency: 'BD', duration: '5 days', instructions: 'Empty stomach'),
    PrescriptionTemplate(diagnosisTemplateId: '2', medicineMasterId: '24', dosage: '10 mg', frequency: 'TDS', duration: '3 days', instructions: 'Before food'),
    PrescriptionTemplate(diagnosisTemplateId: '2', medicineMasterId: '21', dosage: '40 mg', frequency: 'OD', duration: '5 days', instructions: 'Before breakfast'),
    // URTI
    PrescriptionTemplate(diagnosisTemplateId: '3', medicineMasterId: '10', dosage: '625 mg', frequency: 'BD', duration: '5 days', instructions: 'After food'),
    PrescriptionTemplate(diagnosisTemplateId: '3', medicineMasterId: '35', dosage: '10 mg', frequency: 'OD', duration: '5 days', instructions: 'At night'),
    PrescriptionTemplate(diagnosisTemplateId: '3', medicineMasterId: '7', dosage: '500 mg', frequency: 'SOS', duration: '3 days', instructions: 'For fever'),
    // Hypertension
    PrescriptionTemplate(diagnosisTemplateId: '4', medicineMasterId: '27', dosage: '5 mg', frequency: 'OD', duration: '1 month', instructions: 'Morning'),
  ];
}

