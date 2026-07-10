@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';

/// Golden coverage for the card components in their key states. See
/// `docs/DESIGN_SYSTEM.md` for how to regenerate/review these baselines —
/// in short: `flutter test --update-goldens test/golden`, then eyeball the
/// diffs before committing.
///
/// [AppTypography] resolves Inter through `google_fonts`, which fetches the
/// font over the network on first use — not something a test should ever
/// depend on (and merely *evaluating* `AppTheme.lightTheme`/`darkTheme`
/// triggers that fetch for every text style, even if the result is
/// discarded via `copyWith` afterward). So this reconstructs `AppTheme`'s
/// color tokens and mirrors [AppTypography]'s exact sizes/weights (so card
/// layouts measure identically to production) using the platform's default
/// font family instead of Inter. The cards' own chrome (radius, shadow,
/// spacing, borders) comes from AppRadius/AppShadows/AppSpacing directly and
/// is identical either way; only glyph shapes differ from production.
/// Swap in the real bundled Inter font here if one is ever vendored as a
/// test asset.
TextTheme _fallbackTextTheme(Color bodyColor, Color subColor, Color tertColor) {
  return TextTheme(
    displayLarge: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: bodyColor, letterSpacing: -0.5),
    displayMedium: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: bodyColor, letterSpacing: -0.5),
    displaySmall: TextStyle(fontSize: 24, fontWeight: FontWeight.w600, color: bodyColor),
    headlineMedium: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: bodyColor),
    titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: bodyColor),
    titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: bodyColor),
    titleSmall: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: subColor),
    bodyLarge: TextStyle(fontSize: 16, color: bodyColor),
    bodyMedium: TextStyle(fontSize: 14, color: subColor),
    bodySmall: TextStyle(fontSize: 12, color: tertColor),
    labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: bodyColor),
    labelMedium: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: bodyColor),
    labelSmall: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: bodyColor, letterSpacing: 0.5),
  );
}

ThemeData _goldenTheme({required Brightness brightness}) {
  if (brightness == Brightness.dark) {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      textTheme: _fallbackTextTheme(
        const Color(0xFFE6E6E6),
        const Color(0xFFB0B0B0),
        const Color(0xFF6B7280),
      ),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF4FC3F7),
        secondary: Color(0xFF26A69A),
        surface: Color(0xFF1E1E1E),
        error: Color(0xFFF87171),
        onPrimary: Color(0xFF0F172A),
        onSecondary: Colors.white,
        onSurface: Color(0xFFE6E6E6),
        onError: Color(0xFF0F172A),
      ),
      scaffoldBackgroundColor: const Color(0xFF121212),
      dividerColor: const Color(0xFF2A2A2A),
    );
  }
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    textTheme: _fallbackTextTheme(
      AppColors.textPrimary,
      AppColors.textSecondary,
      AppColors.textTertiary,
    ),
    colorScheme: const ColorScheme.light(
      primary: AppColors.primary,
      secondary: AppColors.secondary,
      surface: AppColors.surface,
      error: AppColors.error,
      onPrimary: AppColors.surface,
      onSecondary: AppColors.surface,
      onSurface: AppColors.textPrimary,
      onError: AppColors.surface,
    ),
    scaffoldBackgroundColor: AppColors.background,
    dividerColor: AppColors.border,
  );
}

Widget _wrap(Widget child, {Brightness brightness = Brightness.light}) {
  return MaterialApp(
    theme: _goldenTheme(brightness: brightness),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 340,
          child: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    ),
  );
}

Future<void> _pumpAtSize(WidgetTester tester, Widget widget) async {
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.binding.setSurfaceSize(const Size(400, 260));
  await tester.pumpWidget(widget);
}

void main() {
  group('AppCard goldens', () {
    testWidgets('default — light theme', (tester) async {
      await _pumpAtSize(
        tester,
        _wrap(
          const AppCard(
            header: Text('Header'),
            child: Text('Body content'),
            footer: Text('Footer'),
          ),
        ),
      );
      await tester.pump();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/app_card_default_light.png'),
      );
    });

    testWidgets('default — dark theme', (tester) async {
      await _pumpAtSize(
        tester,
        _wrap(
          const AppCard(
            header: Text('Header'),
            child: Text('Body content'),
            footer: Text('Footer'),
          ),
          brightness: Brightness.dark,
        ),
      );
      await tester.pump();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/app_card_default_dark.png'),
      );
    });

    testWidgets('pressed — light theme', (tester) async {
      await _pumpAtSize(
        tester,
        _wrap(AppCard(onTap: () {}, child: const Text('Press me'))),
      );
      await tester.pump();

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Press me')),
      );
      await tester.pump(const Duration(milliseconds: 200));

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/app_card_pressed_light.png'),
      );

      await gesture.up();
    });
  });

  group('MetricCard goldens', () {
    testWidgets('with a positive delta — light theme', (tester) async {
      await _pumpAtSize(
        tester,
        _wrap(
          const MetricCard(
            title: 'Revenue',
            value: '₹12,400',
            icon: Icons.payments,
            iconColor: Colors.green,
            iconBackgroundColor: Color(0x1A4CAF50),
            delta: '+8%',
          ),
        ),
      );
      await tester.pump();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/metric_card_with_delta_light.png'),
      );
    });

    testWidgets('without a delta — light theme', (tester) async {
      await _pumpAtSize(
        tester,
        _wrap(
          const MetricCard(
            title: 'Patients Today',
            value: '24',
            icon: Icons.people,
            iconColor: Colors.blue,
            iconBackgroundColor: Color(0x1A2196F3),
          ),
        ),
      );
      await tester.pump();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/metric_card_no_delta_light.png'),
      );
    });
  });

  group('ListItemCard goldens', () {
    testWidgets('with a default chevron trailing — light theme', (
      tester,
    ) async {
      await _pumpAtSize(
        tester,
        _wrap(
          ListItemCard(
            leading: const CircleAvatar(child: Text('R')),
            title: 'Ravi Kumar',
            subtitle: 'Age 40 · Male',
            onTap: () {},
          ),
        ),
      );
      await tester.pump();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/list_item_card_with_trailing_light.png'),
      );
    });

    testWidgets('without a trailing — light theme', (tester) async {
      await _pumpAtSize(
        tester,
        _wrap(
          const ListItemCard(
            title: 'Read-only row',
            subtitle: 'No chevron, not tappable',
          ),
        ),
      );
      await tester.pump();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/list_item_card_no_trailing_light.png'),
      );
    });
  });

  group('SectionCard goldens', () {
    testWidgets('with a trailing action — light theme', (tester) async {
      await _pumpAtSize(
        tester,
        _wrap(
          const SectionCard(
            title: 'Vitals',
            trailing: Text('See all'),
            child: Text('120/80 mmHg · Pulse 72 bpm'),
          ),
        ),
      );
      await tester.pump();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/section_card_light.png'),
      );
    });
  });

  group('ShimmerLoading golden', () {
    testWidgets('loading skeleton — light theme', (tester) async {
      await _pumpAtSize(
        tester,
        _wrap(const ShimmerLoading(height: 72)),
      );
      // Capture the very first frame so the animation value is deterministic
      // (the Tween's `begin`), rather than whatever time the test happens to
      // reach.
      await tester.pump();

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/shimmer_loading_light.png'),
      );
    });
  });
}
