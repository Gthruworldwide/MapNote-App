# Design System — MapNote v1.0.8

## 1. Color Tokens (`lib/src/core/theme/app_colors.dart`)

All colours resolve to one of the `AppColors` constants so the light and AMOLED dark palettes stay in lock‑step. Every widget must reference these tokens — never raw literals.

### 1.1 Brand Accents
| Token | Value | Usage |
| --- | --- | --- |
| `primaryBlue` | `#145CFF` | Primary actions, focus rings, highlights (light only; dark resolves to `secondaryCyan`) |
| `secondaryCyan` | `#00CFFF` | AMOLED dark palette: borders, highlights, glows |
| `whatsapp` | `#25D366` | Share affordances |

### 1.2 Light Palette
| Token | Value | Usage |
| --- | --- | --- |
| `lightBackground` | `#FFFFFFFF` | Scaffold/ canvas background |
| `lightSurface` | `#FFF9F9FB` | Card / surface background |
| `lightTextPrimary` | `#0A0A0A` | Body / primary text |
| `lightTextMuted` | `#4A4A4A` | Secondary / muted text |
| `minTextContrast` | `4.5` | WCAG AA threshold for body on white |

### 1.3 Dark (AMOLED) Palette
| Token | Value | Usage |
| --- | --- | --- |
| `darkBackground` | `#FF000000` | Pure black — minimises OLED power draw |
| `darkSurface` | `#FF0A0A0A` | One step above background so cards read as raised |
| `darkTextPrimary` | `#FFFFFFFF` | Body / primary text |
| `darkTextMuted` | `#8E8E93` | Secondary / muted text |

### 1.4 Motion Palette (history timeline & route map)
| Token | Value | Usage |
| --- | --- | --- |
| `motionDrive` | `#1E6BFF` | Drive card rail + vehicle polyline |
| `motionWalk` | `#128C46` | Walking accent (never the only cue — icon + label also carry meaning) |
| `motionRun` | `#8E24AA` | Running accent (between walk and stop) |
| `motionStop` | `#B26A00` | Stopover (amber, deliberately not `error`) |
| `lightBorder` | `primaryBlue @ 15%` | 1px card border light mode |
| `lightBorderStrong` | `primaryBlue @ 25%` | Outlines / focus affordances |
| `darkBorder` | `secondaryCyan @ 20%` | 1px card border dark mode |
| `darkBorderStrong` | `secondaryCyan @ 30%` | Stronger outlines |

### 1.5 Semantic Tokens
| Token | Value | Usage |
| --- | --- | --- |
| `error` | `#E5484D` | Error states |
| `minTextContrast` | `4.5` | WCAG AA threshold |

---

## 2. Typography — Manrope + RTL

The app bundles the **Manrope** font family locally (`assets/fonts/Manrope-*.ttf`). All text styles resolve through the `TextTheme` built in `AppTheme._textTheme`, never raw `TextStyle` literals.

### 2.1 Font Family
| Weight | Asset |
| --- | --- |
| ExtraLight | `Manrope-ExtraLight.ttf` |
| Light | `Manrope-Light.ttf` |
| Regular | `Manrope-Regular.ttf` |
| Medium | `Manrope-Medium.ttf` |
| SemiBold | `Manrope-SemiBold.ttf` |
| Bold | `Manrope-Bold.ttf` |
| ExtraBold | `Manrope-ExtraBold.ttf` |

### 2.2 TextTheme (inherited from Material 3, MapNote‑customized)
All headline / title / body / label styles use `fontFamily: 'Manrope'` and the weight/letter‑spacing shown in `AppTheme._textTheme`. The colour for every style is derived from `AppColors` via the `Theme.of(context).colorScheme`.

### 2.3 RTL Support (Arabic — `app_ar.arb`)
| Rule | Detail |
| --- | --- |
| **Direction** | MaterialApp `supportedLocales` includes `ar`; direction flows from the locale (`Directionality.of(context)` is `rtl` for Arabic). |
| **Directional APIs** | Use `EdgeInsetsDirectional` / `paddingDirectional` instead of `EdgeInsets` / `padding`. |
| **Row / Column order** | Mirrors automatically under `Directionality`; never hard‑code `children: [Left, Right]`. |
| **Alignment** | Prefer `AlignmentDirectional` (`start`, `end`) over `Alignment` (`left`, `right`). |
| **Text interpolation** | Use ARB placeholders `{param}`; never concatenate translated fragments (mixes LTR/RTL incorrectly). |
| **Fixed‑width crops** | No fixed‑width constraints that clip long Arabic strings; text scales and wraps. |
| **Directional icons** | Arrow / chevron icons are chosen so they flip automatically; no manual `Transform.flip` hacks. |

### 2.4 Contrast & Accessibility
| Scenario | Minimum Ratio |
| --- | --- |
| Body text on light surface | `AA: 4.5:1`, `AAA: 7:1` |
| Large text on light surface | `AA: 3:1`, `AAA: 4.5:1` |
| Body text on dark surface | `AA: 3:1` (white on `#0A0A0A`) |
| Focus ring / outline | Must use `primaryBlue` or `secondaryCyan` depending on surface; never `whatsapp` or `error` alone. |

---

## 3. Spacing Tokens (`lib/src/core/theme/app_radii.dart`)

All layouts use the centralised radii; no raw `EdgeInsets` values appear in widget code.

| Token | Value | Typical Use |
| --- | --- | --- |
| `pill` | `999` | Full‑width pill buttons (infinite curvature) |
| `sheet` | `28` | Bottom‑sheet corner radius |
| `card` | `20` | Card corner radius (default surface) |
| `input` | `16` | Text‑field / search‑box corner radius |
| `row` | `14` | List‑tile / row decorative radius |

### 3.1 Vertical Spacing (implied)
- `EdgeInsets.symmetric(vertical: AppRadii.row)` = 14px gutters between list rows.
- `EdgeInsets.symmetric(vertical: AppRadii.sheet)` = 28px for bottom‑sheet padding.

### 3.2 Horizontal Spacing
- `EdgeInsets.symmetric(AppRadii.input)` = 16px side padding on inputs.
- `EdgeInsets.symmetric(horizontal: 18)` inside `InputDecorationTheme.contentPadding` (hard‑coded in the theme, acceptable because it’s a single source).

---

## 4. Card Elevation & Shape

The app uses **Material 3** `CardThemeData` built in `AppTheme._build`. All cards share the same contract:

| Property | Value | Source |
| --- | --- | --- |
| `color` | `surface` (from colour scheme) | `AppTheme._build` |
| `elevation` | `0` | Cards are **flat** — elevation is handled by the shadow of the enclosing container or the `BoxShadow` of specific UI (e.g., list tiles). |
| `surfaceTintColor` | `Colors.transparent` | No tint bleed. |
| `clipBehavior` | `Clip.antiAlias` | Clips children to the rounded rectangle. |
| `margin` | `EdgeInsets.zero` | No default margin; margins are added by the parent `SizedBox` / `GridView.count`. |
| `shape` | `RoundedRectangleBorder(borderRadius: AppRadii.card, side: BorderSide(color: border))` | `border` resolves to `lightBorder` / `darkBorder` based on brightness. |

> **Note:** Cards that need a focus outline (e.g., list tiles in search results) carry an explicit `BorderSide` in their own decoration, not through the global `CardTheme`.

---

## 5. Map / Telemetry HUD Components

### 5.1 AutoMotion Card (dashboard)
- **Background**: `surface` (light `#FFF9F9FB`, dark `#0A0A0A`).
- **Accent stripe**: `motionDrive` (`#1E6BFF`) on the left rail; `motionWalk`, `motionRun`, `motionStop` for the three‑category breakdown.
- **Text**: `textPrimary` / `textMuted` from the colour scheme.
- **Corner radius**: `AppRadii.card` (20px).
- **Elevation**: `0` (flat); shadow is provided by the underlying `BoxDecoration` only if a specific screen demands it.
- **Metrics**: Distance (km), max speed (km/h), steps — all derived from the shared `DailyGpsSummary` / `AutoMotionState` and displayed using the `Manrope` text theme.

### 5.2 Drive Polyline (map)
- **Colour**: `motionDrive` (`#1E6BFF`) in both light and dark modes.
- **Width**: Standard Material 3 default (1.5px) — overridden only in the custom painter if a thicker route is desired.

### 5.3 Trip Card / Route History
- **Background**: `surface` with `AppRadii.sheet` (28px) corners.
- **Leading icon**: Uses `AppColors.primaryBlue` for drive, `motionWalk` green for walk, `motionRun` violet for run, `motionStop` amber for stop — **never** rely on colour alone; the localized label and icon carry the semantic meaning.
- **Distance / speed labels**: `bodyMedium` / `bodySmall` from the `TextTheme`, coloured `onSurface`.

### 5.4 Bottom Sheet (AutoMotion dashboard, settings)
- **Elevation**: `0`.
- **Corner radius**: Top corners use `AppRadii.sheet` (28px), bottom is open.
- **Drag handle**: `borderStrong` (`primaryBlue @ 30%` light, `secondaryCyan @ 30%` dark), height `AppRadii.row` (14px), width ~40px.
- **Background**: `surface`; `modalBackgroundColor` same value.
- **Animation**: `AppMotion.standard` (250ms) with `Curves.easeOut`; skips entirely when `AppMotion.reduceMotion(context)` is true.

### 5.5 Notifications & Foreground Service
- **Notification colour**: `secondaryCyan` (`#00CFFF`) accent on the status bar; the notification body text uses `textPrimary` / `textMuted`.
- **Foreground service badge**: Uses the same `primaryBlue` / `secondaryCyan` tokens so the ongoing notification matches the app’s visual language.

---

## 6. How to Add a New Token

1. **Colour** — Add a `static const Color` to `AppColors` with a descriptive name and comment. If it belongs to the motion palette, prefix with `motion`.
2. **Radius** — Add a `static const double` to `AppRadii` with a descriptive name.
3. **Typography** — If a new weight/style is needed, add the `.ttf` to `pubspec.yaml assets` and reference `fontFamily: 'Manrope'` in `AppTheme._textTheme`; never bypass the theme.
4. **Update the doc** — Extend this `DESIGN.md` file with the new token, its value, and its permitted usage.

---

## 7. Prohibited Patterns (to keep the system consistent)

| Anti‑pattern | Reason | Fix |
| --- | --- | --- |
| Raw `Colors.white` / `Colors.black` in widget `Text`, `labelText`, `decoration` | Breaks light/dark cohesion; breaks OLED black. | Use `AppColors.lightTextPrimary` / `AppColors.darkTextPrimary`. |
| `EdgeInsets.only(left: …)` / `.only(right: …)` in `lib/` | Fails RTL Arabic layout. | Use `EdgeInsetsDirectional.start / end` or `paddingDirectional`. |
| Hard‑coded `fontSize` / `fontWeight` outside `TextTheme` | Font‑size drift; inconsistent across screens. | Declare in `AppTheme._textTheme` or extend it. |
| Concatenating translated strings (`$l10n.a + $l10n.b`) | Mixes LTR/RTL incorrectly. | Use ARB placeholders `{param}`. |
| Skipping `AppRadii` for a custom radius | Spacing drift; future redesign becomes a scavenger hunt. | Add the radius to `AppRadii` and reference it. |

---

## 8. Quick Reference Cheat‑Sheet

| Category | Token | Light | Dark |
| --- | --- | --- | --- |
| **Primary** | `primaryBlue` | `#145CFF` | `#00CFFF` (secondaryCyan) |
| **Surface** | `lightBackground` | `#FFFFFFFF` | `#FF000000` (darkBackground) |
| | `lightSurface` | `#FFF9F9FB` | `#FF0A0A0A` (darkSurface) |
| **Text** | `lightTextPrimary` | `#0A0A0A` | `#FFFFFFFF` (darkTextPrimary) |
| | `lightTextMuted` | `#4A4A4A` | `#8E8E93` (darkTextMuted) |
| **Borders** | `lightBorder` | `primaryBlue @ 15%` | `secondaryCyan @ 20%` (darkBorder) |
| | `lightBorderStrong` | `primaryBlue @ 25%` | `secondaryCyan @ 30%` (darkBorderStrong) |
| **Motion** | `motionDrive` | `#1E6BFF` | `#1E6BFF` (same) |
| | `motionWalk` | `#128C46` | `#128C46` (same) |
| | `motionRun` | `#8E24AA` | `#8E24AA` (same) |
| | `motionStop` | `#B26A00` | `#B26A00` (same) |
| **Radii** | `card` | `20` | `20` |
| | `sheet` | `28` | `28` |
| | `input` | `16` | `16` |
| | `row` | `14` | `14` |
| **Motion durations** | `quick` | `150ms` | `150ms` |
| | `standard` | `250ms` | `250ms` |
| | `slow` | `400ms` | `400ms` |

---

*Last updated: 2026‑12‑14 (v1.0.8 release)* 
