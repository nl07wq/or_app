# FOOD BASE CAMP MENU V1.2 local verification

Baseline `20d4cf8dfe85431673e72e4fda7f3cd0deabc641`. The prior cross-module WIP remains at `dacec527d76aae30a656c435eb280cc209389fee`.

The embedded menu and AppBar SVGs are retained here. The decorative facility paths are extracted from `../food_training_v1_1/food_base_menu.svg` (source artwork rectangle x17–303, y64–192). The nameplate is native text because flutter_svg does not reliably render SVG text. Runtime nutrition uses the existing FoodSummary notifier.

| Verification | Evidence |
| --- | --- |
| Local release build | Flutter JavaScript production build succeeded |
| Widget and regression tests | 79 passed across the menu, Food Entry and Report Sync suites |
| Chromium 390×844 | `build/menu-evidence/menu-390x844.png`, full reference-width layout |
| Chromium 320×568 | `build/menu-evidence/menu-320x568.png` and `menu-320x568-bottom.png`, covering all five rows |
| Visual check against embedded SVG | Facility crop and shell, title hierarchy, PFC bands, water and ordered rows inspected |
| Supplied JPEG comparison | 写真1 and 写真2 confirm nutrition hierarchy, palette, icon set and menu layout. SVG sizes govern fullscreen placement. Chromium values reflect the empty fixture rather than the photographed sample. |
| INV | Normal and inverted 390×844 PNGs are byte-identical |
| Functional navigation | Chromium captures under `build/menu-evidence/route-*.png` confirm FOOD ENTRY, FOOD RECORD, FOOD DATABASE, FOOD REPORT SYNC and COFFEE LAB |
| Matched performance | At 320×568, five warm document navigations per build. Document to first Flutter frame, median/p90/max ms, baseline 190.6/291.0/291.0, candidate 188.7/312.9/312.9. Per-run maximum animation callback gap during the scripted scroll, median/p90/max ms, baseline 39.3/40.5/40.5, candidate 35.1/35.1/35.1. Nearest-rank p90. This is a first-frame proxy and callback metric under headless Chromium. |

Photo SHA-256 values are A5F5546358AD9D9FFD287CEDF9F4D703CEDCCB12217E318F4E3324DC447D1A7A and 766A2E3AB1393AFAB72F737ECF6AD960663C04DE04BD1823E7B853195FE98273 respectively.

The Chromium profile contains isolated preferences and no user records. It initializes the BASE CAMP presentation and illustration preference before navigating to the production Food route. Run the local capture with `node tool/food_menu_v12_local_probe.mjs` after a release build with base href `/or_app/`.
