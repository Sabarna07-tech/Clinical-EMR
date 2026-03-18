import sys

with open(r'lib\screens\add_patient_screen.dart', 'r', encoding='utf-8') as f:
    lines = f.readlines()

new_build_lines = """  @override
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
                            items: ['Male', 'Female', 'Other'].map((String value) {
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
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
                                    _dobController.text = "${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}";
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
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            items: [
                              const DropdownMenuItem<String>(value: null, child: Text('Not set')),
                              ...['A+', 'A-', 'B+', 'B-', 'O+', 'O-', 'AB+', 'AB-'].map((bg) => DropdownMenuItem(value: bg, child: Text(bg))),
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
"""

start_idx = -1
end_idx = -1
for i, line in enumerate(lines):
    if line.startswith('  @override') and lines[i+1].startswith('  Widget build('):
        start_idx = i
        break

if start_idx != -1:
    for i in range(start_idx, len(lines)):
        if lines[i].startswith('  Widget _buildTextField'):
            end_idx = i
            break

if start_idx != -1 and end_idx != -1:
    lines = lines[:start_idx] + [new_build_lines] + ['\n'] + lines[end_idx:]
    with open(r'lib\screens\add_patient_screen.dart', 'w', encoding='utf-8') as f:
        f.writelines(lines)
    print("Replaced successfully")
else:
    print("Failed to find bounds", start_idx, end_idx)
