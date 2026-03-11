import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/visit.dart';
import '../models/medicine.dart';
import '../models/medicine_master.dart';
import '../models/diagnosis_template.dart';
import '../services/database_helper.dart';
import '../services/ai_assist_service.dart';
import 'create_invoice_screen.dart';

class AddVisitScreen extends StatefulWidget {
  final int patientId;

  const AddVisitScreen({Key? key, required this.patientId}) : super(key: key);

  @override
  State<AddVisitScreen> createState() => _AddVisitScreenState();
}

class _AddVisitScreenState extends State<AddVisitScreen> {
  final _formKey = GlobalKey<FormState>();
  final _symptomsController = TextEditingController();
  final _symptomsFocus = FocusNode();
  final _diagnosisController = TextEditingController();
  final _diagnosisFocus = FocusNode();
  final _notesController = TextEditingController();
  final _notesFocus = FocusNode();
  final _adviceController = TextEditingController();
  final _adviceFocus = FocusNode();
  final _investigationController = TextEditingController();
  final _investigationFocus = FocusNode();

  final _dictationController = TextEditingController();
  bool _isParsing = false;

  final List<Medicine> _medicines = [];
  List<DiagnosisTemplate> _availableTemplates = [];

  Future<void> _loadTemplates() async {
    final templates = await DatabaseHelper.instance.getAllDiagnosisTemplates();
    if (mounted) {
      setState(() {
        _availableTemplates = templates;
      });
    }
  }

  Future<void> _loadDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final draftJson = prefs.getString('visit_draft_${widget.patientId}');
    if (draftJson != null && mounted) {
      final data = jsonDecode(draftJson) as Map<String, dynamic>;
      setState(() {
        _symptomsController.text = data['symptoms'] ?? '';
        _diagnosisController.text = data['diagnosis'] ?? '';
        _notesController.text = data['notes'] ?? '';
        _adviceController.text = data['advice'] ?? '';
        _investigationController.text = data['investigation'] ?? '';
        
        if (data['medicines'] != null) {
          _medicines.clear();
          for (var m in (data['medicines'] as List)) {
            _medicines.add(Medicine.fromMap(m));
          }
        }
      });
    }
  }

  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final data = {
      'symptoms': _symptomsController.text,
      'diagnosis': _diagnosisController.text,
      'notes': _notesController.text,
      'advice': _adviceController.text,
      'investigation': _investigationController.text,
      'medicines': _medicines.map((m) => m.toMap()).toList(),
    };
    await prefs.setString('visit_draft_${widget.patientId}', jsonEncode(data));
  }

  void _onFieldChanged() {
    _saveDraft();
  }

  @override
  void initState() {
    super.initState();
    _loadTemplates();
    _loadDraft();
    
    _symptomsController.addListener(_onFieldChanged);
    _diagnosisController.addListener(_onFieldChanged);
    _notesController.addListener(_onFieldChanged);
    _adviceController.addListener(_onFieldChanged);
    _investigationController.addListener(_onFieldChanged);
  }

  @override
  void dispose() {
    _symptomsController.removeListener(_onFieldChanged);
    _diagnosisController.removeListener(_onFieldChanged);
    _notesController.removeListener(_onFieldChanged);
    _adviceController.removeListener(_onFieldChanged);
    _investigationController.removeListener(_onFieldChanged);

    _symptomsFocus.dispose();
    _diagnosisFocus.dispose();
    _notesFocus.dispose();
    _adviceFocus.dispose();
    _investigationFocus.dispose();
    _dictationController.dispose();
    super.dispose();
  }

  Future<void> _handleSmartParse() async {
    final text = _dictationController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter dictation text')));
      return;
    }

    final aiService = AiAssistService();
    if (!await aiService.isAiAvailable()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please configure Gemini API Key in Settings to use Smart Parse.')),
      );
      return;
    }

    setState(() => _isParsing = true);

    try {
      final draft = await aiService.smartParseVisit(text);
      setState(() => _isParsing = false);

      if (draft == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to parse text. Please try again.')));
        }
        return;
      }

      setState(() {
        if (draft.symptoms.isNotEmpty) _symptomsController.text = draft.symptoms;
        if (draft.diagnosisSummary.isNotEmpty) _diagnosisController.text = draft.diagnosisSummary;
        
        if (draft.adviceLines.isNotEmpty) {
          final existingAdvice = _adviceController.text;
          _adviceController.text = existingAdvice.isEmpty ? draft.adviceLines.join('\n') : '$existingAdvice\n${draft.adviceLines.join('\n')}';
        }
        
        if (draft.investigationCandidates.isNotEmpty) {
          final existingInv = _investigationController.text;
          _investigationController.text = existingInv.isEmpty ? draft.investigationCandidates.join(', ') : '$existingInv, ${draft.investigationCandidates.join(', ')}';
        }

        if (draft.followUpNote.isNotEmpty) {
          final existingNotes = _notesController.text;
          _notesController.text = existingNotes.isEmpty ? 'Follow Up: ${draft.followUpNote}' : '$existingNotes\nFollow Up: ${draft.followUpNote}';
        }

        for (var med in draft.medicines) {
          _medicines.add(Medicine(
            visitId: 0,
            medicineName: med.medicineName,
            dosage: med.dosage,
            frequency: med.frequency,
            duration: med.duration,
            instructions: med.instructions,
          ));
        }
      });

      _saveDraft();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Form populated from dictation. Please review.')));
      }

    } catch (e) {
      setState(() => _isParsing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New Visit & Prescription'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Repeat Last Medicines',
            onPressed: () async {
              final visits = await DatabaseHelper.instance.getVisitsForPatient(widget.patientId);
              if (visits.isNotEmpty) {
                final lastVisit = visits.first; // Assuming ordered DESC by date
                final previousMedicines = await DatabaseHelper.instance.getMedicinesForVisit(lastVisit.visitId!);
                
                if (previousMedicines.isNotEmpty) {
                  setState(() {
                    for (var pm in previousMedicines) {
                      _medicines.add(Medicine(
                        visitId: 0,
                        medicineName: pm.medicineName,
                        dosage: pm.dosage,
                        frequency: pm.frequency,
                        duration: pm.duration,
                        instructions: pm.instructions,
                      ));
                    }
                  });
                  _saveDraft();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Medicines copied from last visit')),
                    );
                  }
                } else if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('No medicines found in last visit')),
                  );
                }
              } else if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('No previous visits found')),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.save_as),
            tooltip: 'Save as Template',
            onPressed: () async {
              if (_diagnosisController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a Diagnosis to save as template')),
                );
                return;
              }
              
              final templateName = _diagnosisController.text.trim();
              
              // Simplistic save logic: create the template and dummy medicines if there are no relations setup yet
              final newTemplate = DiagnosisTemplate(
                diagnosisName: templateName,
                defaultAdvice: _adviceController.text.trim(),
                defaultInvestigation: _investigationController.text.trim(),
              );
              
              // In a real scenario, we'd save this to `diagnosis_template` and then map `prescription_template`
              // Note: The data model requires medicine_master_id for prescription templates, which we don't 
              // strictly map back from free-text medicines. We will skip full deep saving of medicines to template for now,
              // or just save the diagnosis template metadata.
              
              await DatabaseHelper.instance.insertDiagnosisTemplate(newTemplate);
              await _loadTemplates();
              
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text("Template '$templateName' saved successfully")),
                );
              }
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // --- AI DICTATION ---
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.purple.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.purple.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.auto_awesome, color: Colors.purple),
                        SizedBox(width: 8),
                        Text('AI Smart Parse (Optional)', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.purple)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _dictationController,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        hintText: 'Type or dictate rough clinical notes here (e.g. "Fever 3 days, rx paracetamol 500mg tid 3 days, lab cbc, advice drink water").',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _isParsing 
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                        : ElevatedButton.icon(
                            onPressed: _handleSmartParse,
                            style: ElevatedButton.styleFrom(backgroundColor: Colors.purple, foregroundColor: Colors.white),
                            icon: const Icon(Icons.flash_on, size: 18),
                            label: const Text('Parse into Form'),
                          ),
                    )
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // --- MANUAL VISIT DETAILS ---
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
                  if (_availableTemplates.isNotEmpty)
                    DropdownButton<DiagnosisTemplate>(
                      hint: const Text('Load Template'),
                      onChanged: (template) async {
                        if (template != null) {
                          // Fetch medicines for this template dynamically from DB
                          final presTemplates = await DatabaseHelper.instance.getPrescriptionTemplates(template.id!);
                          final List<Medicine> newMedicines = [];
                          
                          for (var pt in presTemplates) {
                            final masterMed = await DatabaseHelper.instance.getMedicineMasterById(pt.medicineMasterId);
                            if (masterMed != null) {
                              newMedicines.add(Medicine(
                                visitId: 0,
                                medicineName: masterMed.brandName,
                                dosage: pt.dosage,
                                frequency: pt.frequency,
                                duration: pt.duration,
                                instructions: pt.instructions,
                              ));
                            }
                          }

                          setState(() {
                            // Pre-fill fields from template
                            _diagnosisController.text = template.diagnosisName;
                            _adviceController.text = template.defaultAdvice;
                            _investigationController.text = template.defaultInvestigation;
                            // Pre-fill medicines
                            _medicines.clear();
                            _medicines.addAll(newMedicines);
                          });
                        }
                      },
                      items: _availableTemplates.map((t) {
                        return DropdownMenuItem(value: t, child: Text(t.diagnosisName));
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
                focusNode: _symptomsFocus,
                nextFocus: _diagnosisFocus,
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _diagnosisController,
                'Diagnosis',
                Icons.local_hospital,
                focusNode: _diagnosisFocus,
                nextFocus: _notesFocus,
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _notesController,
                'Notes (Optional)',
                Icons.notes,
                maxLines: 2,
                required: false,
                focusNode: _notesFocus,
                nextFocus: _adviceFocus,
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _adviceController,
                'Advice (Optional)',
                Icons.lightbulb_outline,
                maxLines: 2,
                required: false,
                focusNode: _adviceFocus,
                nextFocus: _investigationFocus,
                trailing: IconButton(
                  icon: const Icon(Icons.list),
                  tooltip: 'Pick Advice',
                  onPressed: _showAdvicePicker,
                ),
              ),
              const SizedBox(height: 12),
              _buildTextField(
                _investigationController,
                'Investigations (Optional)',
                Icons.search,
                maxLines: 2,
                required: false,
                focusNode: _investigationFocus,
                trailing: IconButton(
                  icon: const Icon(Icons.list),
                  tooltip: 'Pick Investigation',
                  onPressed: _showInvestigationPicker,
                ),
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
    Widget? trailing,
    FocusNode? focusNode,
    FocusNode? nextFocus,
  }) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      maxLines: maxLines,
      textInputAction: nextFocus != null ? TextInputAction.next : TextInputAction.done,
      onFieldSubmitted: (_) {
        if (nextFocus != null) {
          FocusScope.of(context).requestFocus(nextFocus);
        }
      },
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        suffixIcon: trailing,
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

  Future<void> _showAdvicePicker() async {
    final adviceList = await DatabaseHelper.instance.getAllAdvice();
    if (adviceList.isEmpty) return;

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Pick Advice'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: adviceList.length,
              itemBuilder: (context, index) {
                final advice = adviceList[index];
                return ListTile(
                  title: Text(advice.adviceText),
                  subtitle: Text(advice.category),
                  onTap: () {
                    setState(() {
                      final currentText = _adviceController.text;
                      if (currentText.isEmpty) {
                        _adviceController.text = advice.adviceText;
                      } else {
                        _adviceController.text = '$currentText\n${advice.adviceText}';
                      }
                    });
                    Navigator.pop(context);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showInvestigationPicker() async {
    final invList = await DatabaseHelper.instance.getAllInvestigations();
    if (invList.isEmpty) return;

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Pick Investigation'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: invList.length,
              itemBuilder: (context, index) {
                final inv = invList[index];
                return ListTile(
                  title: Text(inv.name),
                  subtitle: Text(inv.category),
                  onTap: () {
                    setState(() {
                      final currentText = _investigationController.text;
                      if (currentText.isEmpty) {
                        _investigationController.text = inv.name;
                      } else {
                        _investigationController.text = '$currentText\n${inv.name}';
                      }
                    });
                    Navigator.pop(context);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  void _showAddMedicineDialog() {
    final dosageCtrl = TextEditingController();
    final freqCtrl = TextEditingController();
    final durationCtrl = TextEditingController();
    final routeCtrl = TextEditingController();
    String currentMedName = '';

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Medicine'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Autocomplete<MedicineMaster>(
                      optionsBuilder: (TextEditingValue textEditingValue) async {
                        if (textEditingValue.text.length < 2) {
                          return const Iterable<MedicineMaster>.empty();
                        }
                        return await DatabaseHelper.instance.searchMedicineMaster(textEditingValue.text);
                      },
                      displayStringForOption: (MedicineMaster option) => option.brandName,
                      onSelected: (MedicineMaster selection) {
                        setDialogState(() {
                          currentMedName = selection.brandName;
                          dosageCtrl.text = selection.strength;
                          freqCtrl.text = selection.commonFrequency;
                          durationCtrl.text = selection.commonDuration;
                        });
                      },
                      fieldViewBuilder: (context, controller, focusNode, onEditingComplete) {
                        controller.addListener(() {
                          currentMedName = controller.text;
                        });
                        return TextField(
                          controller: controller,
                          focusNode: focusNode,
                          onEditingComplete: onEditingComplete,
                          decoration: const InputDecoration(
                            labelText: 'Medicine Name (Search or type)',
                          ),
                        );
                      },
                      optionsViewBuilder: (context, onSelected, options) {
                        return Align(
                          alignment: Alignment.topLeft,
                          child: Material(
                            elevation: 4,
                            child: SizedBox(
                              width: 300,
                              height: 200,
                              child: ListView.builder(
                                padding: EdgeInsets.zero,
                                itemCount: options.length,
                                itemBuilder: (context, index) {
                                  final option = options.elementAt(index);
                                  return ListTile(
                                    title: Text(option.brandName),
                                    subtitle: Text('${option.genericName} - ${option.strength}'),
                                    onTap: () => onSelected(option),
                                  );
                                },
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    const SizedBox(height: 8),
                    TextField(
                      controller: dosageCtrl,
                      decoration: const InputDecoration(labelText: 'Dosage (e.g. 500mg)'),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 4,
                      children: ['Oral', 'Topical', 'Eye drop', 'Ear drop', 'IV', 'IM', 'SC'].map((r) => ActionChip(
                        label: Text(r, style: const TextStyle(fontSize: 12)),
                        onPressed: () => setDialogState(() => routeCtrl.text = r),
                      )).toList(),
                    ),
                    TextField(
                      controller: routeCtrl,
                      decoration: const InputDecoration(labelText: 'Route (e.g. Oral, IV)'),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 4,
                      children: ['OD', 'BD', 'TDS', 'QID', 'SOS', 'HS', 'Stat'].map((f) => ActionChip(
                        label: Text(f, style: const TextStyle(fontSize: 12)),
                        onPressed: () => setDialogState(() => freqCtrl.text = f),
                      )).toList(),
                    ),
                    TextField(
                      controller: freqCtrl,
                      decoration: const InputDecoration(labelText: 'Frequency (e.g. OD, BD)'),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 4,
                      children: ['3 days', '5 days', '7 days', '10 days', '14 days', '1 month'].map((d) => ActionChip(
                        label: Text(d, style: const TextStyle(fontSize: 12)),
                        onPressed: () => setDialogState(() => durationCtrl.text = d),
                      )).toList(),
                    ),
                    TextField(
                      controller: durationCtrl,
                      decoration: const InputDecoration(labelText: 'Duration (e.g. 5 days)'),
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
                    final String name = currentMedName.trim();
                    if (name.isNotEmpty && dosageCtrl.text.isNotEmpty) {
                      setState(() {
                        _medicines.add(
                          Medicine(
                            visitId: 0,
                            medicineName: name,
                            dosage: dosageCtrl.text.trim(),
                            frequency: freqCtrl.text.trim(),
                            duration: durationCtrl.text.trim(),
                            instructions: routeCtrl.text.trim(),
                          ),
                        );
                      });
                      _saveDraft();
                      Navigator.pop(context);
                    }
                  },
                  child: const Text('Add'),
                ),
              ],
            );
          },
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
        // Ask to create invoice
        final createInvoice = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Visit Saved'),
            content: const Text('Create an invoice for this visit?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Skip'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Create Invoice'),
              ),
            ],
          ),
        );

        if (createInvoice == true && mounted) {
          // Fetch patient name
          final patients = await DatabaseHelper.instance.getAllPatients();
          final match = patients.where((p) => p.patientId == widget.patientId);
          final patientName = match.isNotEmpty ? match.first.name : 'Patient';

          if (mounted) {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CreateInvoiceScreen(
                  patientId: widget.patientId,
                  patientName: patientName,
                  visitId: visitId,
                ),
              ),
            );
          }
        }

        if (mounted) Navigator.pop(context);
      }
    }
  }
}
