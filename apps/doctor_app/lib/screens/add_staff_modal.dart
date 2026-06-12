import 'package:flutter/material.dart';

import 'package:clinic_ui_widgets/theme/app_spacing.dart';

class AddStaffDraft {
  const AddStaffDraft({
    required this.name,
    required this.phone,
    required this.role,
    required this.permissions,
  });

  final String name;
  final String phone;
  final String role;
  final Map<String, dynamic> permissions;
}

class AddStaffModal extends StatefulWidget {
  const AddStaffModal({super.key});

  @override
  State<AddStaffModal> createState() => _AddStaffModalState();
}

class _AddStaffModalState extends State<AddStaffModal> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();

  String _role = 'FrontDesk';
  bool _canManageAppointments = false;
  bool _canAddVitals = false;
  bool _canViewBilling = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.of(context).viewInsets;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg + viewInsets.bottom,
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Invite Staff',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Add a front desk or nurse account within your clinic.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.lg),
                TextFormField(
                  controller: _nameController,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: 'Name'),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) {
                      return 'Name is required.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                TextFormField(
                  controller: _phoneController,
                  textInputAction: TextInputAction.done,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone Number'),
                  validator: (value) {
                    final trimmed = (value ?? '').trim();
                    if (trimmed.isEmpty) {
                      return 'Phone number is required.';
                    }
                    if (trimmed.length < 10) {
                      return 'Enter a valid phone number.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(labelText: 'Role'),
                  items: const [
                    DropdownMenuItem(
                      value: 'FrontDesk',
                      child: Text('Front Desk'),
                    ),
                    DropdownMenuItem(value: 'Nurse', child: Text('Nurse')),
                  ],
                  onChanged: (value) {
                    setState(() {
                      _role = value ?? 'FrontDesk';
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Permissions',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Can Manage Appointments'),
                  value: _canManageAppointments,
                  onChanged: (value) {
                    setState(() {
                      _canManageAppointments = value;
                    });
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Can Add Vitals'),
                  value: _canAddVitals,
                  onChanged: (value) {
                    setState(() {
                      _canAddVitals = value;
                    });
                  },
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Can View Billing'),
                  value: _canViewBilling,
                  onChanged: (value) {
                    setState(() {
                      _canViewBilling = value;
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.lg),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    const Spacer(),
                    FilledButton(onPressed: _submit, child: const Text('Save')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    Navigator.of(context).pop(
      AddStaffDraft(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        role: _role,
        permissions: {
          'can_manage_appointments': _canManageAppointments,
          'can_add_vitals': _canAddVitals,
          'can_view_billing': _canViewBilling,
        },
      ),
    );
  }
}
