import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/app_card.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/shimmer_loading.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/patient_auth_provider.dart';
import '../services/mock_patient_repository.dart';

class FamilyAccountsScreen extends StatefulWidget {
  const FamilyAccountsScreen({super.key});

  @override
  State<FamilyAccountsScreen> createState() => _FamilyAccountsScreenState();
}

class _FamilyAccountsScreenState extends State<FamilyAccountsScreen> {
  bool _isLoading = true;
  List<Patient> _members = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadMembers());
  }

  Future<void> _loadMembers() async {
    final repository = context.read<MockPatientRepository>();
    final auth = context.read<PatientAuthProvider>();
    setState(() => _isLoading = true);

    final members = await repository.getFamilyMembers(
      patientId: auth.primaryPatientId ?? auth.currentPatientId,
    );

    if (!mounted) return;
    setState(() {
      _members = members;
      _isLoading = false;
    });
  }

  Future<void> _showAddMemberDialog() async {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    var relationship = 'spouse';

    final added = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Add Family Member'),
          content: StatefulBuilder(
            builder: (context, setDialogState) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: phoneController,
                  decoration: const InputDecoration(labelText: 'Phone number'),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<String>(
                  initialValue: relationship,
                  decoration: const InputDecoration(labelText: 'Relationship'),
                  items: const [
                    DropdownMenuItem(value: 'spouse', child: Text('Spouse')),
                    DropdownMenuItem(value: 'child', child: Text('Child')),
                    DropdownMenuItem(value: 'parent', child: Text('Parent')),
                    DropdownMenuItem(value: 'other', child: Text('Other')),
                  ],
                  onChanged: (value) =>
                      setDialogState(() => relationship = value ?? 'other'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final name = nameController.text.trim();
                final phone = phoneController.text.trim();
                if (name.isEmpty || phone.isEmpty) return;

                final repository = dialogContext.read<MockPatientRepository>();
                final success = await repository.addFamilyMember(
                  name: name,
                  phone: phone,
                  relationshipType: relationship,
                );
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop(success);
                }
              },
              child: const Text('Add'),
            ),
          ],
        );
      },
    );

    if (added == true) {
      await _loadMembers();
    } else if (added == false && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not add family member.')),
      );
    }
  }

  Future<void> _switchToMember(Patient member) async {
    final auth = context.read<PatientAuthProvider>();
    final memberId = member.patientId;
    if (memberId == null || memberId.isEmpty) return;

    await auth.switchActiveProfile(memberId);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Now viewing ${member.name}\'s profile.')),
    );
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<PatientAuthProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Family & Proxy Accounts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddMemberDialog,
        icon: const Icon(Icons.person_add),
        label: const Text('Add Member'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadMembers,
        child: _isLoading
            ? ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: List.generate(
                  3,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ShimmerLoading(height: 72),
                  ),
                ),
              )
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(AppSpacing.md),
                children: [
                  if (auth.isViewingProxyProfile)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                      child: AppCard(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        leading: const Icon(Icons.supervisor_account),
                        trailing: TextButton(
                          onPressed: () async {
                            await auth.switchBackToPrimaryProfile();
                            if (context.mounted) {
                              await _loadMembers();
                            }
                          },
                          child: const Text('Switch back'),
                        ),
                        child: Text(
                          'Viewing ${auth.currentUser?.name ?? 'family member'}\'s profile',
                        ),
                      ),
                    ),
                  if (_members.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 96),
                      child: Column(
                        children: const [
                          Icon(
                            Icons.family_restroom,
                            size: 64,
                            color: AppColors.textTertiary,
                          ),
                          SizedBox(height: AppSpacing.md),
                          Text(
                            'No family accounts linked',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: AppSpacing.sm),
                          Text(
                            'Add family members to manage their appointments and records.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else
                    ..._members.asMap().entries.map(
                      (entry) {
                        final member = entry.value;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: ListItemCard(
                            animate: true,
                            index: entry.key,
                            leading: CircleAvatar(
                              child: Text(
                                member.name.isNotEmpty
                                    ? member.name[0].toUpperCase()
                                    : '?',
                              ),
                            ),
                            title: member.name,
                            subtitle: member.phone.isNotEmpty
                                ? member.phone
                                : 'No phone on record',
                            trailing: member.patientId == auth.currentPatientId
                                ? const Chip(label: Text('Active'))
                                : TextButton(
                                    onPressed: () => _switchToMember(member),
                                    child: const Text('Switch'),
                                  ),
                          ),
                        );
                      },
                    ),
                ],
              ),
      ),
    );
  }
}
