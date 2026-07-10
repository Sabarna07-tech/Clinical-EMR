# clinic_ui_widgets

The shared design system: theme tokens (`theme/` — colors, spacing, radius,
typography), reusable widgets (`widgets/`), a component gallery
(`gallery/`), and small presentation helpers (`utils/`). Every app builds
its `MaterialApp`/`MaterialApp.router` from `AppTheme.lightTheme` /
`AppTheme.darkTheme` here, so the three clients look like one product.

**See [`docs/DESIGN_SYSTEM.md`](../../docs/DESIGN_SYSTEM.md)** for the full
guide: tokens, the `AppCard`/`MetricCard`/`ListItemCard`/`SectionCard`
component set, motion/effect conventions, the component gallery, and how
golden tests are updated/reviewed.

Prefer adding a token over a hard-coded value, and prefer promoting a widget here
once a second app needs it — not before. Depends on `clinic_domain` for the
shapes some widgets render.

```bash
cd packages/ui_widgets && flutter pub get && flutter analyze && flutter test
```
