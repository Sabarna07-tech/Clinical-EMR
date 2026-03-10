import 'package:flutter/material.dart';
import '../models/visit.dart';
import '../models/medicine.dart';
import '../services/database_helper.dart';
import '../utils/templates.dart';

class AddVisitScreen extends StatefulWidget {
  final int patientId;

  const AddVisitScreen({Key? key, required this.patientId}) : super(key: key);

  @override
  State<AddVisitScreen> createState() => _AddVisitScreenState();
}

class _AddVisitScreenState extends State<AddVisitScreen> {
  final _formKey = GlobalKey<FormState>();
  final _symptomsController = TextEditingController();
  final _diagnosisController = TextEditingController();
  final _notesController = TextEditingController();
  final _adviceController = TextEditingController();
  final _investigationController = TextEditingController();

  final List<Medicine> _medicines = [];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New Visit & Prescription')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Visit Details',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.teal,
                    ),
                  ),
                  DropdownButton<DiseaseTemplate>(
                    hint: const Text('Load Template'),
                    onChanged: (template) {
                      if (template != null) {
                        setState(() {
                          _symptomsController.text = template.symptoms;
                          _diagnosisController.text = template.diagnosis;
                          _medicines.clear();
                          _medicines.addAll(template.medicines);
                        });
                      }
                    },
                    items: PrescriptionTemplates.templates.map((t) {
                      return DropdownMenuItem(value: t, child: Text(t.name));
                    }).toList(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _symptomsController,
                'Symptoms',
                Icons.sick,
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _diagnosisController,
                'Diagnosis',
                Icons.local_hospital,
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _notesController,
                'Notes (Optional)',
                Icons.notes,
                maxLines: 2,
                required: false,
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _adviceController,
                'Advice (Optional)',
                Icons.lightbulb_outline,
                maxLines: 2,
                required: false,
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _investigationController,
                'Investigations (Optional)',
                Icons.search,
                maxLines: 2,
                required: false,
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Medicines',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.teal,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _showAddMedicineDialog,
                    icon: const Icon(Icons.add),
                    label: const Text('Add Medicine'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_medicines.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16.0),
                    child: Text(
                      'No medicines added yet.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              else
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _medicines.length,
                  itemBuilder: (context, index) {
                    final med = _medicines[index];
                    return Card(
                      child: ListTile(
                        title: Text(
                          med.medicineName,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          '${med.dosage} | ${med.frequency} | ${med.duration}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete, color: Colors.red),
                          onPressed: () {
                            setState(() {
                              _medicines.removeAt(index);
                            });
                          },
                        ),
                      ),
                    );
                  },
                ),
              const SizedBox(height: 32),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _saveVisitAndPrescription,
                child: const Text('Save Visit', style: TextStyle(fontSize: 18)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
    bool required = true,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      validator: required
          ? (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Please enter $label';
              }
              return null;
            }
          : null,
    );
  }

  void _showAddMedicineDialog() {
    final medNameCtrl = TextEditingController();
    final dosageCtrl = TextEditingController();
    final freqCtrl = TextEditingController();
    final durationCtrl = TextEditingController();

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add Medicine'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: medNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Medicine Name (e.g. Paracetamol)',
                  ),
                ),
                TextField(
                  controller: dosageCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Dosage (e.g. 500mg)',
                  ),
                ),
                TextField(
                  controller: freqCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Frequency (e.g. OD, BD, 1-0-1)',
                  ),
                ),
                TextField(
                  controller: durationCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Duration (e.g. 5 days)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                if (medNameCtrl.text.isNotEmpty && dosageCtrl.text.isNotEmpty) {
                  setState(() {
                    _medicines.add(
                      Medicine(
                        visitId: 0, // temporary
                        medicineName: medNameCtrl.text.trim(),
                        dosage: dosageCtrl.text.trim(),
                        frequency: freqCtrl.text.trim(),
                        duration: durationCtrl.text.trim(),
                      ),
                    );
                  });
                  Navigator.pop(context);
                }
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _saveVisitAndPrescription() async {
    if (_formKey.currentState!.validate()) {
      final visit = Visit(
        patientId: widget.patientId,
        date: DateTime.now().toIso8601String(),
        symptoms: _symptomsController.text.trim(),
        diagnosis: _diagnosisController.text.trim(),
        notes: _notesController.text.trim(),
        advice: _adviceController.text.trim(),
        investigation: _investigationController.text.trim(),
      );

      final visitId = await DatabaseHelper.instance.insertVisit(visit);

      for (var med in _medicines) {
        final medicineToSave = Medicine(
          visitId: visitId,
          medicineName: med.medicineName,
          dosage: med.dosage,
          frequency: med.frequency,
          duration: med.duration,
          instructions: med.instructions,
        );
        await DatabaseHelper.instance.insertMedicine(medicineToSave);
      }

      if (mounted) {
        Navigator.pop(context);
      }
    }
  }
}
