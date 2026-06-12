import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:clinic_domain/models/patient.dart';
import '../services/clinic_provider.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';

class AddPatientScreen extends StatefulWidget {
  const AddPatientScreen({super.key});

  @override
  State<AddPatientScreen> createState() => _AddPatientScreenState();
}

class _AddPatientScreenState extends State<AddPatientScreen> {
  static const Uuid _uuid = Uuid();
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  String _selectedSex = 'Male';
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();
  final _allergiesController = TextEditingController();
  final _alternateMobileController = TextEditingController();
  final _dobController = TextEditingController();
  final _cityController = TextEditingController();
  final _pincodeController = TextEditingController();
  String? _bloodGroup;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Patient')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionHeader(title: 'Basic Details'),
              DashboardCard(
                child: Column(
                  children: [
                    _buildTextField(
                      _nameController,
                      'Full Name',
                      Icons.person,
                      TextInputType.name,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: _buildTextField(
                            _ageController,
                            'Age',
                            Icons.cake,
                            TextInputType.number,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _selectedSex,
                            decoration: InputDecoration(
                              labelText: 'Sex',
                              prefixIcon: const Icon(Icons.wc),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: ['Male', 'Female', 'Other'].map((
                              String value,
                            ) {
                              return DropdownMenuItem<String>(
                                value: value,
                                child: Text(value),
                              );
                            }).toList(),
                            onChanged: (newValue) {
                              setState(() {
                                _selectedSex = newValue!;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              const SectionHeader(title: 'Contact Information'),
              DashboardCard(
                child: Column(
                  children: [
                    _buildTextField(
                      _phoneController,
                      'Phone Number',
                      Icons.phone,
                      TextInputType.phone,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _buildTextField(
                      _alternateMobileController,
                      'Alternate Mobile',
                      Icons.phone_android,
                      TextInputType.phone,
                      isRequired: false,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _buildTextField(
                      _addressController,
                      'Address',
                      Icons.home,
                      TextInputType.streetAddress,
                      maxLines: 3,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: _buildTextField(
                            _cityController,
                            'City',
                            Icons.location_city,
                            TextInputType.text,
                            isRequired: false,
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: _buildTextField(
                            _pincodeController,
                            'Pincode',
                            Icons.pin_drop,
                            TextInputType.number,
                            isRequired: false,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              const SectionHeader(title: 'Medical & Optional Details'),
              DashboardCard(
                child: Column(
                  children: [
                    _buildTextField(
                      _allergiesController,
                      'Allergies (Leave blank if none)',
                      Icons.warning_amber_rounded,
                      TextInputType.text,
                      maxLines: 2,
                      isRequired: false,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _dobController,
                            decoration: InputDecoration(
                              labelText: 'Date of Birth',
                              prefixIcon: const Icon(Icons.cake),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              suffixIcon: IconButton(
                                icon: const Icon(Icons.calendar_today),
                                onPressed: () async {
                                  final picked = await showDatePicker(
                                    context: context,
                                    initialDate: DateTime(1990),
                                    firstDate: DateTime(1900),
                                    lastDate: DateTime.now(),
                                  );
                                  if (picked != null) {
                                    _dobController.text =
                                        "${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}";
                                  }
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _bloodGroup,
                            decoration: InputDecoration(
                              labelText: 'Blood Group',
                              prefixIcon: const Icon(Icons.bloodtype),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            items: [
                              const DropdownMenuItem<String>(
                                value: null,
                                child: Text('Not set'),
                              ),
                              ...[
                                'A+',
                                'A-',
                                'B+',
                                'B-',
                                'O+',
                                'O-',
                                'AB+',
                                'AB-',
                              ].map(
                                (bg) => DropdownMenuItem(
                                  value: bg,
                                  child: Text(bg),
                                ),
                              ),
                            ],
                            onChanged: (v) => setState(() => _bloodGroup = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),

              PrimaryButton(
                onPressed: _savePatient,
                text: 'Save Patient',
                icon: Icons.check,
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
    IconData icon,
    TextInputType type, {
    int maxLines = 1,
    bool isRequired = true,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: type,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      validator: isRequired
          ? (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Please enter $label';
              }
              return null;
            }
          : null,
    );
  }

  void _savePatient() {
    if (_formKey.currentState!.validate()) {
      final patient = Patient(
        patientId: _uuid.v4(),
        name: _nameController.text.trim(),
        age: int.tryParse(_ageController.text.trim()) ?? 0,
        sex: _selectedSex,
        phone: _phoneController.text.trim(),
        address: _addressController.text.trim(),
        allergies: _allergiesController.text.trim(),
        createdAt: DateTime.now().toIso8601String(),
        alternateMobile: _alternateMobileController.text.trim().isEmpty
            ? null
            : _alternateMobileController.text.trim(),
        dateOfBirth: _dobController.text.trim().isEmpty
            ? null
            : _dobController.text.trim(),
        bloodGroup: _bloodGroup,
        city: _cityController.text.trim().isEmpty
            ? null
            : _cityController.text.trim(),
        pincode: _pincodeController.text.trim().isEmpty
            ? null
            : _pincodeController.text.trim(),
      );

      context.read<ClinicProvider>().addPatient(patient);
      Navigator.pop(context);
    }
  }
}
