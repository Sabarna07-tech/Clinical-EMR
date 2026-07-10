import 'package:flutter/material.dart';
import '../../theme/app_radius.dart';
import '../../theme/app_shadows.dart';
import '../../theme/app_spacing.dart';
import '../../theme/app_motion.dart';

/// The foundational card primitive for the PulseDesk design system.
///
/// Every other card in `clinic_ui_widgets` ([DashboardCard], [MetricCard],
/// [ListItemCard], [SectionCard]) is built on top of this: a token-driven
/// container (radius from [AppRadius], shadow from [AppShadows], spacing
/// from [AppSpacing]) with optional [leading]/[trailing]/[header]/[footer]
/// slots and, when [onTap] is set, a ripple plus a subtle press-scale.
///
/// Colors are read from the ambient [Theme] (`colorScheme.surface`,
/// `dividerColor`) rather than hard-coded, so the card is dark-theme ready:
/// pass [color] only to deliberately override the surface for a single card.
class AppCard extends StatefulWidget {
  const AppCard({
    super.key,
    this.child,
    this.header,
    this.leading,
    this.trailing,
    this.footer,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.onTap,
    this.color,
    this.borderColor,
    this.borderRadius,
    this.semanticLabel,
  });

  /// The card's main content. Optional so a card can be composed purely from
  /// [header]/[leading]/[trailing]/[footer].
  final Widget? child;

  /// Rendered above [child], e.g. a title row for a [SectionCard].
  final Widget? header;

  /// Rendered to the left of [child]/[header], e.g. an avatar or icon.
  final Widget? leading;

  /// Rendered to the right of [child]/[header], e.g. a chevron or action.
  final Widget? trailing;

  /// Rendered below [child], e.g. an action row.
  final Widget? footer;

  final EdgeInsetsGeometry padding;

  /// When set, the card becomes tappable: ripple feedback plus a subtle
  /// press-scale, and a minimum 48dp tap target for accessibility.
  final VoidCallback? onTap;

  /// Overrides the theme's surface color for this card only.
  final Color? color;

  /// Overrides the theme's divider color for this card's border only, e.g.
  /// a semantic-colored border on a status-tinted card.
  final Color? borderColor;

  /// Defaults to [AppRadius.lgBorder].
  final BorderRadius? borderRadius;

  /// Accessible label for screen readers when [onTap] is set. Falls back to
  /// Flutter's default (reading the visible text) when omitted.
  final String? semanticLabel;

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = widget.borderRadius ?? AppRadius.lgBorder;

    Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.header != null) widget.header!,
        if (widget.header != null && widget.child != null)
          const SizedBox(height: AppSpacing.sm),
        if (widget.child != null) widget.child!,
        if (widget.footer != null) ...[
          const SizedBox(height: AppSpacing.sm),
          widget.footer!,
        ],
      ],
    );

    if (widget.leading != null || widget.trailing != null) {
      body = Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (widget.leading != null) ...[
            widget.leading!,
            const SizedBox(width: AppSpacing.sm),
          ],
          Expanded(child: body),
          if (widget.trailing != null) ...[
            const SizedBox(width: AppSpacing.sm),
            widget.trailing!,
          ],
        ],
      );
    }

    Widget card = AnimatedScale(
      scale: _isPressed ? 0.98 : 1.0,
      duration: AppMotion.durationFast,
      curve: Curves.easeOutCubic,
      child: Container(
        constraints: widget.onTap != null
            ? const BoxConstraints(minHeight: 48)
            : null,
        decoration: BoxDecoration(
          color: widget.color ?? theme.colorScheme.surface,
          borderRadius: radius,
          border: Border.all(color: widget.borderColor ?? theme.dividerColor),
          boxShadow: theme.brightness == Brightness.dark ? null : AppShadows.sm,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: widget.onTap != null
                ? (isHighlighted) => setState(() => _isPressed = isHighlighted)
                : null,
            borderRadius: radius,
            child: Padding(padding: widget.padding, child: body),
          ),
        ),
      ),
    );

    if (widget.onTap != null) {
      final hasCustomLabel = widget.semanticLabel != null;
      card = Semantics(
        button: true,
        label: widget.semanticLabel,
        // Only take over from the descendants' own semantics (avoiding a
        // "label\nchild text" concatenation) when a label was actually
        // given — and re-declare the tap action ourselves, since excluding
        // descendant semantics also drops the InkWell's own tap action.
        excludeSemantics: hasCustomLabel,
        onTap: hasCustomLabel ? widget.onTap : null,
        child: card,
      );
    }
    return card;
  }
}
