import 'package:flutter/material.dart';
import '../models/patient.dart';
import '../models/visit.dart';
import '../services/database_helper.dart';
import '../services/pdf_service.dart';
import '../services/settings_service.dart';
import '../services/audit_service.dart';
import '../services/ai_assist_service.dart';
import 'add_visit_screen.dart';
import 'reports_screen.dart';
import 'add_appointment_screen.dart';
import 'create_invoice_screen.dart';
import 'edit_patient_screen.dart';
import 'patient_monitoring_screen.dart';
import 'patient_communication_screen.dart';

class PatientDetailsScreen extends StatefulWidget {
  final Patient patient;

  const PatientDetailsScreen({Key? key, required this.patient})
    : super(key: key);

  @override
  State<PatientDetailsScreen> createState() => _PatientDetailsScreenState();
}

class _PatientDetailsScreenState extends State<PatientDetailsScreen> {
  late Patient _patient;
  List<Visit> _visits = [];
  bool _isLoading = true;
  bool _isGeneratingInsights = false;

  @override
  void initState() {
    super.initState();
    _patient = widget.patient;
    _loadVisits();
  }

  Future<void> _refreshPatient() async {
    final patients = await DatabaseHelper.instance.getAllPatients();
    final found = patients.where((p) => p.patientId == _patient.patientId).toList();
    if (found.isNotEmpty && mounted) {
      setState(() => _patient = found.first);
    }
  }

  Future<void> _loadVisits() async {
    final visits = await DatabaseHelper.instance.getVisitsForPatient(
      widget.patient.patientId!,
    );
    setState(() {
      _visits = visits;
      _isLoading = false;
    });
  }

  Future<void> _handlePrint(Visit visit) async {
    try {
      final profile = await SettingsService.getClinicProfile();
      if (profile['clinic_name']!.isEmpty || profile['doctor_name']!.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please configure your Clinic Name and Doctor Name in settings first.'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }

      final defaultLang = await SettingsService.getDefaultPrintLanguage();
      String? selectedLang = defaultLang;

      if (!mounted) return;
      selectedLang = await showDialog<String>(
        context: context,
        builder: (ctx) {
          String tempLang = defaultLang;
          return StatefulBuilder(
            builder: (context, setState) {
              return AlertDialog(
                title: const Text('Print Prescription'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Select output language:'),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      value: tempLang,
                      decoration: const InputDecoration(border: OutlineInputBorder()),
                      items: const [
                        DropdownMenuItem(value: 'en', child: Text('English')),
                        DropdownMenuItem(value: 'hi', child: Text('Hindi (हिन्दी)')),
                        DropdownMenuItem(value: 'bn', child: Text('Bengali (বাংলা)')),
                      ],
                      onChanged: (val) => setState(() => tempLang = val!),
                    ),
                  ],
                ),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, tempLang), 
                    child: const Text('Print')
                  ),
                ],
              );
            }
          );
        }
      );

      if (selectedLang == null) return; // cancelled

      if (selectedLang != 'en') {
        final isAvailable = await PdfService.isTranslationAvailable();
        if (!isAvailable && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Translation unavailable. Printing in English.')),
          );
        }
      }

      final meds = await DatabaseHelper.instance.getMedicinesForVisit(visit.visitId!);
      await PdfService.printPrescription(widget.patient, visit, meds, targetLanguage: selectedLang);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to generate PDF: $e')),
        );
      }
    }
  }

  Future<void> _archivePatient() async {
    final hasActive = await DatabaseHelper.instance.hasActiveRecords(widget.patient.patientId!);
    if (hasActive) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Cannot Delete'),
            content: const Text(
              'This patient has active visits, invoices, or appointments. '
              'You can archive this patient instead, which will hide them from the main list. '
              'Archived patients can be restored from the Recycle Bin.',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () async {
                  Navigator.pop(ctx);
                  await DatabaseHelper.instance.softDelete('patients', 'patient_id', widget.patient.patientId!);
                  await AuditService.logDelete('patient', widget.patient.patientId!, 'Archived ${widget.patient.name}');
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Patient archived')),
                    );
                    Navigator.pop(context);
                  }
                },
                child: const Text('Archive'),
              ),
            ],
          ),
        );
      }
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Archive Patient?'),
          content: Text('Archive "${widget.patient.name}"? They will be moved to the Recycle Bin.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
              child: const Text('Archive'),
            ),
          ],
        ),
      ) ?? false;

      if (confirmed) {
        await DatabaseHelper.instance.softDelete('patients', 'patient_id', widget.patient.patientId!);
        await AuditService.logDelete('patient', widget.patient.patientId!, 'Archived ${widget.patient.name}');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Patient archived')));
          Navigator.pop(context);
        }
      }
    }
  }

  Future<void> _openInsightsDialog() async {
    final aiService = AiAssistService();
    if (!await aiService.isAiAvailable()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please configure a valid Gemini API Key in Settings to use Patient Insights.')),
      );
      return;
    }

    setState(() => _isGeneratingInsights = true);

    try {
      final insights = await aiService.getPatientInsights(widget.patient.patientId!);
      setState(() => _isGeneratingInsights = false);

      if (!mounted) return;
      if (insights == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to generate insights. Please try again.')));
        return;
      }

      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.auto_awesome, color: Colors.purple),
              SizedBox(width: 8),
              Text('AI Patient Insights'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (insights.activeProblems.isNotEmpty) ...[
                  const Text('Active Problems', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.purple)),
                  ...insights.activeProblems.map((p) => Text('• $p')),
                  const SizedBox(height: 12),
                ],
                if (insights.recentMedications.isNotEmpty) ...[
                  const Text('Recent Medications', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.teal)),
                  ...insights.recentMedications.map((m) => Text('• $m')),
                  const SizedBox(height: 12),
                ],
                if (insights.recentInvestigations.isNotEmpty) ...[
                  const Text('Recent Investigations', style: TextStyle(fontWeight: FontWeight.bold)),
                  ...insights.recentInvestigations.map((i) => Text('• $i')),
                  const SizedBox(height: 12),
                ],
                if (insights.followUpContext.isNotEmpty) ...[
                  const Text('Follow-up Context', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange)),
                  Text(insights.followUpContext),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      );
    } catch (e) {
      setState(() => _isGeneratingInsights = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.patient.name),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => EditPatientScreen(patient: _patient)),
              ).then((result) {
                if (result == true) _refreshPatient();
              });
            },
          ),
          if (_isGeneratingInsights)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 12.0),
              child: SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else
            IconButton(
              tooltip: 'AI Patient Insights',
              icon: const Icon(Icons.auto_awesome, color: Colors.purple),
              onPressed: _openInsightsDialog,
            ),
          IconButton(
            icon: const Icon(Icons.archive_outlined),
            tooltip: 'Archive Patient',
            onPressed: () => _archivePatient(),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildPatientInfoCard(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: GridView.count(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 2.6,
              children: [
                _actionCard(Icons.medical_services, 'Add Visit', Colors.teal, () {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => AddVisitScreen(patientId: widget.patient.patientId!),
                  )).then((_) => _loadVisits());
                }),
                _actionCard(Icons.calendar_month, 'Book Appt', Colors.blue, () {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => AddAppointmentScreen(patientId: widget.patient.patientId!, patientName: widget.patient.name),
                  ));
                }),
                _actionCard(Icons.attach_file, 'Records', Colors.cyan, () {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => ReportsScreen(patientId: widget.patient.patientId!),
                  ));
                }),
                _actionCard(Icons.monitor_heart, 'Monitoring', Colors.purple, () {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => PatientMonitoringScreen(patientId: widget.patient.patientId!, patientName: widget.patient.name),
                  ));
                }),
                _actionCard(Icons.message, 'Comms', Colors.indigo, () {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => PatientCommunicationScreen(patientId: widget.patient.patientId!, patientName: widget.patient.name, patientLanguage: _patient.preferredLanguage),
                  ));
                }),
                _actionCard(Icons.receipt_long, 'Invoice', Colors.orange, () {
                  Navigator.push(context, MaterialPageRoute(
                    builder: (_) => CreateInvoiceScreen(patientId: widget.patient.patientId!, patientName: widget.patient.name),
                  ));
                }),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Visit History',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.teal,
                ),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _visits.isEmpty
                ? const Center(child: Text('No previous visits.'))
                : ListView.builder(
                    itemCount: _visits.length,
                    itemBuilder: (context, index) {
                      final visit = _visits[index];
                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16.0,
                          vertical: 8.0,
                        ),
                        child: ListTile(
                          title: Text(
                            'Date: ${visit.date.split('T').first}',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Text(
                            'Diagnosis: ${visit.diagnosis}\nSymptoms: ${visit.symptoms}',
                          ),
                          isThreeLine: true,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(
                                  Icons.attach_file,
                                  color: Colors.teal,
                                ),
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ReportsScreen(
                                        patientId: widget.patient.patientId!,
                                        visitId: visit.visitId!,
                                      ),
                                    ),
                                  );
                                },
                              ),
                              IconButton(
                                icon: const Icon(
                                  Icons.print,
                                  color: Colors.teal,
                                ),
                                onPressed: () => _handlePrint(visit),
                              ),
                            ],
                          ),
                          onTap: () => _handlePrint(visit),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPatientInfoCard() {
    final p = _patient;
    const langLabels = {'en': 'English', 'hi': 'Hindi', 'bn': 'Bengali', 'ta': 'Tamil', 'te': 'Telugu', 'mr': 'Marathi', 'gu': 'Gujarati', 'kn': 'Kannada'};
    return Card(
      margin: const EdgeInsets.all(16.0),
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Basic row
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Colors.teal.shade100,
                  foregroundColor: Colors.teal.shade900,
                  child: Text(p.name.isNotEmpty ? p.name[0].toUpperCase() : '?', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${p.age} yrs • ${p.sex}', style: const TextStyle(fontSize: 16)),
                      Text(p.phone, style: TextStyle(fontSize: 14, color: Colors.grey.shade700)),
                    ],
                  ),
                ),
                // Badges
                if (p.bloodGroup != null && p.bloodGroup!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.red.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.red.shade300),
                    ),
                    child: Text(p.bloodGroup!, style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red.shade700, fontSize: 13)),
                  ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(langLabels[p.preferredLanguage] ?? p.preferredLanguage, style: TextStyle(fontSize: 11, color: Colors.blue.shade800)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // DOB & City row
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                if (p.dateOfBirth != null && p.dateOfBirth!.isNotEmpty)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.cake, size: 14, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Text('DOB: ${p.dateOfBirth}', style: const TextStyle(fontSize: 13)),
                  ]),
                if (p.city != null && p.city!.isNotEmpty)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.location_city, size: 14, color: Colors.grey.shade600),
                    const SizedBox(width: 4),
                    Text([p.city, p.state, p.pincode].where((s) => s != null && s.isNotEmpty).join(', '), style: const TextStyle(fontSize: 13)),
                  ]),
              ],
            ),
            // Address
            if (p.address.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.home, color: Colors.teal, size: 16),
                  const SizedBox(width: 6),
                  Expanded(child: Text(p.address, style: const TextStyle(fontSize: 14))),
                ],
              ),
            ],
            // Emergency contact
            if (p.emergencyContact != null && p.emergencyContact!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.emergency, size: 14, color: Colors.orange.shade700),
                  const SizedBox(width: 4),
                  Text('Emergency: ${p.emergencyContact}', style: TextStyle(fontSize: 13, color: Colors.orange.shade800)),
                  if (p.emergencyPhone != null && p.emergencyPhone!.isNotEmpty)
                    Text(' (${p.emergencyPhone})', style: TextStyle(fontSize: 13, color: Colors.orange.shade600)),
                ],
              ),
            ],
            // Allergies
            if (p.allergies.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text('ALLERGIES: ${p.allergies}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.red)),
                    ),
                  ],
                ),
              ),
            ],
            // Source badge
            if (p.profileSource != 'entered_by_doctor') ...[
              const SizedBox(height: 8),
              Chip(
                label: Text(p.profileSource.replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontSize: 10)),
                backgroundColor: Colors.grey.shade200,
                padding: EdgeInsets.zero,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actionCard(IconData icon, String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(label, style: TextStyle(fontWeight: FontWeight.w600, color: color, fontSize: 13), overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }
}
