import 'package:flutter/material.dart';
import '../theme/app_spacing.dart';
import '../widgets/common/app_card.dart';
import '../widgets/common/cards.dart';
import '../widgets/common/shimmer_loading.dart';

/// A visual catalog of the shared card components, for design review and as
/// living documentation of "when to use which card" (see each section's
/// caption). Not part of any user-facing flow — push it from a debug-only
/// menu (as doctor_app's Settings > Developer Tools does) or pump it
/// directly in a `MaterialApp` to preview the design system:
///
/// ```dart
/// runApp(MaterialApp(theme: AppTheme.lightTheme, home: const ComponentGalleryScreen()));
/// ```
class ComponentGalleryScreen extends StatefulWidget {
  const ComponentGalleryScreen({super.key});

  @override
  State<ComponentGalleryScreen> createState() => _ComponentGalleryScreenState();
}

class _ComponentGalleryScreenState extends State<ComponentGalleryScreen> {
  int _tapCount = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Design System Gallery')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          const _GallerySection(
            title: 'AppCard',
            caption:
                'The base primitive every other card is built on. Use it directly '
                'when a card needs a custom mix of slots that none of the named '
                'cards below cover.',
            children: [
              AppCard(child: Text('A plain AppCard with just a child.')),
              SizedBox(height: AppSpacing.sm),
              AppCard(
                header: Text(
                  'Header slot',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                child: Text('Body content below the header.'),
                footer: Text('Footer slot, e.g. an action row.'),
              ),
            ],
          ),
          _GallerySection(
            title: 'AppCard — tappable',
            caption:
                'onTap adds ripple + a subtle press-scale and a minimum 48dp tap '
                'target. Tapped $_tapCount time(s).',
            children: [
              AppCard(
                semanticLabel: 'Tap to increment the counter',
                onTap: () => setState(() => _tapCount++),
                leading: const Icon(Icons.touch_app),
                child: const Text('Tap this card'),
                trailing: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          const _GallerySection(
            title: 'MetricCard',
            caption: 'Dashboard KPI tile — label, value, optional trend delta.',
            children: [
              Row(
                children: [
                  Expanded(
                    child: MetricCard(
                      title: 'Patients Today',
                      value: '24',
                      icon: Icons.people,
                      iconColor: Colors.blue,
                      iconBackgroundColor: Color(0x1A2196F3),
                    ),
                  ),
                  SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: MetricCard(
                      title: 'Revenue',
                      value: '₹12,400',
                      icon: Icons.payments,
                      iconColor: Colors.green,
                      iconBackgroundColor: Color(0x1A4CAF50),
                      delta: '+8%',
                    ),
                  ),
                ],
              ),
            ],
          ),
          const _GallerySection(
            title: 'ListItemCard',
            caption:
                'The repeated row card for list screens. Defaults to a chevron '
                'when tappable with no custom trailing.',
            children: [
              ListItemCard(
                leading: CircleAvatar(child: Text('R')),
                title: 'Ravi Kumar',
                subtitle: 'Age 40 · Male · Last visit 3 days ago',
              ),
              SizedBox(height: AppSpacing.sm),
              ListItemCard(
                leading: Icon(Icons.notifications_active),
                title: 'Follow-up reminder',
                subtitle: 'Blood pressure recheck due',
                trailing: StatusChipPreview(),
              ),
            ],
          ),
          const _GallerySection(
            title: 'SectionCard',
            caption: 'A titled container for grouping related content.',
            children: [
              SectionCard(
                title: 'Vitals',
                trailing: Text('See all'),
                child: Text('120/80 mmHg · Pulse 72 bpm'),
              ),
            ],
          ),
          const _GallerySection(
            title: 'EmptyStateCard',
            caption: 'Friendly empty/zero-data state, optionally with an action.',
            children: [
              EmptyStateCard(
                icon: Icons.inbox_outlined,
                title: 'No records yet',
                message: 'Upload your first report to begin.',
              ),
            ],
          ),
          const _GallerySection(
            title: 'ShimmerLoading',
            caption: 'The loading skeleton used in place of a bare spinner.',
            children: [
              ShimmerLoading(height: 72),
              SizedBox(height: AppSpacing.sm),
              ShimmerLoading(height: 72),
            ],
          ),
        ],
      ),
    );
  }
}

/// A tiny stand-in status chip so the gallery doesn't need to depend on a
/// specific screen's status vocabulary.
class StatusChipPreview extends StatelessWidget {
  const StatusChipPreview({super.key});

  @override
  Widget build(BuildContext context) {
    return const Chip(label: Text('Due'));
  }
}

class _GallerySection extends StatelessWidget {
  const _GallerySection({
    required this.title,
    required this.caption,
    required this.children,
  });

  final String title;
  final String caption;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.xxs),
          Text(caption, style: theme.textTheme.bodySmall),
          const SizedBox(height: AppSpacing.sm),
          ...children,
        ],
      ),
    );
  }
}
