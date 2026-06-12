import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/staff_management_provider.dart';
import '../services/api_staff_repository.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'add_staff_modal.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';

class StaffManagementScreen extends StatelessWidget {
  const StaffManagementScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final currentUser = context.watch<AuthProvider>().currentUser;
    if (currentUser == null ||
        currentUser.id == null ||
        currentUser.id!.trim().isEmpty ||
        currentUser.clinicId.trim().isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Staff Management')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Text('Clinic session is missing. Please log in again.'),
          ),
        ),
      );
    }

    return ChangeNotifierProvider(
      create: (_) => StaffManagementProvider(
        repository: ApiStaffRepository(),
        clinicId: currentUser.clinicId,
      )..loadStaff(),
      child: const _StaffManagementView(),
    );
  }
}

class _StaffManagementView extends StatelessWidget {
  const _StaffManagementView();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StaffManagementProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff Management'),
        actions: [
          if (provider.isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: provider.isSaving
            ? null
            : () => _showAddStaffDialog(context),
        icon: const Icon(Icons.person_add),
        label: Text(provider.isSaving ? 'Saving...' : 'Invite Staff'),
      ),
      body: RefreshIndicator(
        onRefresh: provider.loadStaff,
        child: Container(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          child: const _StaffListPane(),
        ),
      ),
    );
  }

  Future<void> _showAddStaffDialog(BuildContext context) async {
    final created = await showModalBottomSheet<AddStaffDraft>(
      context: context,
      isScrollControlled: true,
      builder: (context) {
        return const AddStaffModal();
      },
    );

    if (created == null || !context.mounted) return;

    final provider = context.read<StaffManagementProvider>();
    final ok = await provider.addStaffMember(
      name: created.name,
      phone: created.phone,
      role: created.role,
      permissions: created.permissions,
    );
    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Staff added successfully'
              : (provider.error ?? 'Failed to add staff'),
        ),
      ),
    );
  }
}

class _StaffListPane extends StatelessWidget {
  const _StaffListPane();

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StaffManagementProvider>();

    if (provider.isLoading && provider.staff.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.error != null && provider.staff.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text(provider.error!),
        ),
      );
    }

    if (provider.staff.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: Text(
            'No staff found. Use Invite Staff to create the first member.',
          ),
        ),
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: provider.staff.length,
      separatorBuilder: (context, index) =>
          const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final staff = provider.staff[index];
        return Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          child: ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            leading: CircleAvatar(
              backgroundColor: AppColors.primary.withValues(alpha: 0.14),
              child: Text(
                staff.name.isNotEmpty ? staff.name[0].toUpperCase() : '?',
              ),
            ),
            title: Text(
              staff.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('${staff.role} • ${staff.phone}'),
            trailing: provider.selected?.id == staff.id
                ? Icon(
                    Icons.check_circle,
                    color: Theme.of(context).colorScheme.primary,
                  )
                : const Icon(Icons.chevron_right),
            onTap: () =>
                context.read<StaffManagementProvider>().selectStaff(staff),
          ),
        );
      },
    );
  }
}
