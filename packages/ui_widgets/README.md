# clinic_ui_widgets

The shared design system: theme tokens (`theme/` — colors, spacing, radius,
typography), reusable widgets (`widgets/`), and small presentation helpers
(`utils/`). Every app builds its `MaterialApp` from `AppTheme.lightTheme` /
`AppTheme.darkTheme` here, so the three clients look like one product.

Prefer adding a token over a hard-coded value, and prefer promoting a widget here
once a second app needs it — not before. Depends on `clinic_domain` for the
shapes some widgets render. Analyze-only; there is no test suite here yet.

```bash
cd packages/ui_widgets && flutter pub get && flutter analyze
```
