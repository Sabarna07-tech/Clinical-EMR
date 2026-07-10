# PulseDesk Design System

The shared design system lives in `packages/ui_widgets` (`clinic_ui_widgets`)
and is what makes the doctor, patient, and admin apps look and feel like one
product instead of three separately-styled Flutter apps. This doc covers the
tokens, the card components, the motion/effect conventions, and the one rule
that keeps it all from drifting: **no raw literals — use tokens.**

```dart
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
```

## Tokens (`theme/`)

| Token file | What it holds |
| --- | --- |
| `app_colors.dart` | Brand colors, surfaces, text colors, semantic status colors (`success`/`warning`/`error`/`info`, each with a paired `*Bg` tint), borders |
| `app_typography.dart` | The `Inter` (via `google_fonts`) type scale — `displayLarge` … `labelSmall` |
| `app_spacing.dart` | A base-4 spacing scale: `xxs`(4) `xs`(8) `sm`(12) `md`(16) `lg`(24) `xl`(32) `xxl`(40) `xxxl`(48) |
| `app_radius.dart` | Corner radii (`sm`/`md`/`lg`/`xl`/`pill`) plus pre-built `BorderRadius` (`*Border`) for each |
| `app_shadows.dart` | Layered soft shadows (`sm`/`md`/`lg`) — applied automatically in light theme, omitted in dark (flat cards read better on a dark surface than a shadow does) |
| `app_motion.dart` | Durations (`durationFast`/`Medium`/`Slow`), entrance/exit/standard curves, and the app-wide `PageTransitionsTheme` |
| `app_theme.dart` | `AppTheme.lightTheme` / `AppTheme.darkTheme` — composes every token above into a `ThemeData`. All three apps build their `MaterialApp`/`MaterialApp.router` from this; none forks its own `ThemeData` anymore (admin_app's `ColorScheme.fromSeed(deepPurple)` fork was the one holdout, retired when this doc was written) |

**The rule:** if you're about to write `Color(0xFF...)`, `EdgeInsets.all(16)`,
`BorderRadius.circular(8)`, or a bespoke `Duration(milliseconds: 250)` in a
screen, stop and use the matching token instead. A hard-coded value that
happens to match `AppSpacing.md` today silently drifts the day someone
tweaks the token and forgets this one call site.

## Cards (`widgets/common/`)

Every card in the system is built on **`AppCard`**, the base primitive:

```dart
AppCard(
  header: ...,     // optional, e.g. a title row
  leading: ...,    // optional, e.g. an avatar/icon
  child: ...,       // main content
  trailing: ...,    // optional, e.g. a chevron or action
  footer: ...,      // optional, e.g. an action row
  onTap: ...,        // optional — adds ripple + a subtle press-scale + a11y button semantics
  color: ...,         // optional surface override (e.g. a status-tinted card)
  borderColor: ...,    // optional border override (pairs with `color` for tinted cards)
  borderRadius: ...,    // defaults to AppRadius.lgBorder
)
```

It reads `Theme.of(context).colorScheme.surface` and `.dividerColor` rather
than hard-coding a surface color, so it's dark-theme-ready without any extra
work from the caller.

| Component | Use it for | Notes |
| --- | --- | --- |
| **`AppCard`** | Anything that needs a custom mix of slots the named cards below don't cover | The foundation everything else sits on |
| **`DashboardCard`** | Legacy alias — a plain, token-driven card with `child`/`padding`/`onTap`/`color` | Kept for the ~60 existing call sites across the apps; internally just an `AppCard`. Prefer `AppCard` directly in new code |
| **`MetricCard`** | A dashboard KPI tile: label, value, icon, and an optional trend `delta` (`'+12%'` with an up/down arrow, colored by `deltaPositive`) | |
| **`ListItemCard`** | The repeated row card on list screens: `leading`/`title`/`subtitle`/`trailing`, defaulting to a chevron when tappable with no custom `trailing` | Set `animate: true` + `index:` for a staggered fade/slide entrance (skip `animate` on very long lists — the stagger reads as lag past a screenful) |
| **`SectionCard`** | A titled container for grouping related content, with an optional `trailing` action next to the title | |
| **`EmptyStateCard`** | The empty/zero-data state: icon, title, message, optional action button | Pairs with `AsyncStateView`'s `emptyBuilder` |
| **`DoctorPublicCard`** | Patient-facing doctor discovery card (domain-specific, not a generic primitive) | |

### Loading, empty, and error states

Don't hand-roll a bare `CircularProgressIndicator` or a silent empty
`ListView`. Two building blocks cover this:

- **`ShimmerLoading`** — a skeleton box (`width`/`height`/`borderRadius`) that
  pulses instead of a spinner. Stack a few of these to sketch the shape of
  the content that's loading (a metric row, a few list rows).
- **`AsyncStateView<T>`** — wraps a `fetch` call and renders loading /
  empty / error+retry / success automatically. Give it a fresh `key` (e.g.
  `ValueKey(refreshGeneration)`) to force a remount+refetch after a mutation
  elsewhere on the screen. See its doc comment in
  `widgets/common/async_state_view.dart` for the full contract (never
  interpolate a raw exception into `errorMessage` — it's a fixed, friendly
  string).

### Effects and motion

- **`AnimatedEntrance`** — a fade+slide-up wrapper for things entering the
  screen (list items, dashboard cards). `ListItemCard`'s `animate:` flag uses
  it internally; reach for it directly for anything `ListItemCard` doesn't
  cover.
- **Press feedback** — any `onTap`-enabled card gets `InkWell` ripple plus a
  0.98x `AnimatedScale` on press, using `AppMotion.durationFast` /
  `Curves.easeOutCubic`. This is built into `AppCard`; you don't opt into it
  per screen.
- **Durations/curves** always come from `AppMotion`, not a literal
  `Duration(...)`.

## Component gallery

`ComponentGalleryScreen` (`packages/ui_widgets/lib/gallery/`) is a visual
catalog of every card component in its key states, with a one-line caption
under each section on when to use it. It's wired into doctor_app's
**Settings → Developer Tools** menu (debug builds only) as **"Open Design
System Gallery"** — run the doctor app in debug mode and open it there to
browse the system live. It can also be pumped standalone for a quick look:

```dart
runApp(MaterialApp(theme: AppTheme.lightTheme, home: const ComponentGalleryScreen()));
```

## Golden tests — updating and reviewing

`packages/ui_widgets/test/golden/cards_golden_test.dart` locks the visual
appearance of `AppCard` (default + pressed, light + dark), `MetricCard`
(with/without a delta), `ListItemCard` (with/without a trailing widget),
`SectionCard`, and the `ShimmerLoading` skeleton.

```bash
cd packages/ui_widgets
flutter test test/golden               # run just the goldens
flutter test --update-goldens test/golden   # regenerate baselines after an intentional visual change
```

Two things worth knowing before you touch them:

1. **They render with the platform default font, not Inter.** `AppTypography`
   resolves Inter through `google_fonts`, which fetches it over the network
   on first use — not something a test should ever depend on. The golden
   harness reconstructs `AppTheme`'s color tokens and mirrors
   `AppTypography`'s exact sizes/weights so layouts measure identically to
   production, but substitutes the system font for the actual glyphs.
   Bundling the real Inter font as a test asset (so goldens render pixel-true
   to production) is a tracked follow-up, not done here.
2. **They're tagged `'golden'` and excluded from CI** (`flutter test
   --exclude-tags=golden` in `.github/workflows/flutter.yml`). Flutter's
   golden image rendering is known to differ across host OSes (font
   hinting/anti-aliasing), and these baselines were generated on a Windows
   dev machine — not guaranteed to byte-match the Linux CI runner. Treat them
   as a **local, human-reviewed** diff: run `--update-goldens`, eyeball the
   PNG diff before committing, same as you'd review any other visual change.
   If your team later runs Flutter tests inside a container/Linux
   environment, regenerate the baselines there once and they'll be stable
   for that environment going forward.

## Adding a new shared widget

Promote a widget to `ui_widgets` once a **second** app needs it — not
before. When you do:

1. Build it on the existing tokens (no new hard-coded colors/spacing/radii).
2. Export it from `lib/clinic_ui_widgets.dart`.
3. Add it to the gallery (`lib/gallery/component_gallery_screen.dart`) with a
   one-line caption.
4. Add a widget test (and a golden, if it's a new visual primitive rather
   than a composition of existing ones).
