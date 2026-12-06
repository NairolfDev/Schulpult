# Schulpult brand assets

The Schulpult mark is a **raster monogram**: an "S" built from timetable tiles on a
5×5 grid, on an indigo (`#4F46E5`) → violet (`#7C3AED`) plate. In the app it is
drawn by `UnitsLogo` (`lib/core/widgets/units_logo.dart`); these files are the
sources for launcher and web icons.

| File | Use |
|---|---|
| `units_logo.svg` → `app_icon.png` | Rounded app mark (legacy Android, Windows, macOS, favicon) |
| `units_logo_background.svg` → `app_icon_background.png` | Android adaptive icon background |
| `units_logo_foreground.svg` → `app_icon_foreground.png` | Android adaptive icon foreground (inside the 66 dp safe circle) |
| `units_logo_monochrome.svg` → `app_icon_monochrome.png` | Android 13+ themed icon |
| `units_logo_maskable.svg` | Maskable web icons (`web/icons/Icon-maskable-*.png`) |

## Regenerate

```bash
node tool/brand/render_brand.cjs     # SVG sources + PNGs (needs Playwright)
dart run flutter_launcher_icons      # Android / Windows / macOS launcher icons
```

The geometry in `tool/brand/render_brand.cjs` mirrors the Flutter painter. When
you change one, change the other.
